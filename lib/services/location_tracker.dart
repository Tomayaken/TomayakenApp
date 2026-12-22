import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_exception.dart';
import 'background_execution.dart';
import 'current_location_service.dart';
import 'location_report_api.dart';

/// 到着予測のために、現在地を定期的にサーバーへ送る。
///
/// 次の条件をすべて満たす間だけ測位・送信する。
/// - 利用者が送信に同意している（[setConsent]）
/// - 対応中の災害がある（[updateDisaster]）
/// - アプリを表示している（[setForeground]）、または表示中に [BackgroundExecution] を
///   始められた（Android のみ）
/// - 本人がチェックインしていない（サーバーに確認する）
///
/// 送れなかった点はメモリにだけ持ち、次の送信でまとめて送り直す。
class LocationTracker extends ChangeNotifier {
  LocationTracker({
    required LocationReportApi api,
    required String Function() userId,
    TrackingLocationService? location,
    BackgroundExecution background = const DeviceBackgroundExecution(),
    this.interval = const Duration(minutes: 2),
    DateTime Function()? now,
  }) : _api = api,
       _userId = userId,
       _location = location ?? DeviceLocationService(),
       _background = background,
       _now = now ?? DateTime.now;

  /// 同意した利用者のID。登録し直して別の利用者になったら、同意も取り直す。
  static const _consentKey = 'location_sharing_consent_user_id';

  /// これより古い点はサーバーが捨てるので、送らない。
  static const _maxAge = Duration(minutes: 60);

  final LocationReportApi _api;
  final String Function() _userId;
  final TrackingLocationService _location;
  final BackgroundExecution _background;
  final DateTime Function() _now;
  final Duration interval;

  final List<Coordinates> _queue = [];
  Timer? _timer;
  String? _disasterId;
  bool _foreground = true;
  bool _backgroundRunning = false;
  bool _consented = false;
  bool _consentChanged = false;
  bool _halted = false;
  bool _confirmedNotCheckedIn = false;
  bool _sendFailed = false;
  bool _disposed = false;
  DateTime? _lastSentAt;
  LocationProblem? _problem;

  /// 実行中の処理の番号。条件が変わったら進めて、古い処理の続きを止める。
  int _generation = 0;

  bool get consented => _consented;
  bool get hasDisaster => _disasterId != null;

  /// チェックイン済み、またはサーバーの指示で送信を止めているか。
  bool get halted => _halted;
  bool get sendFailed => _sendFailed;
  DateTime? get lastSentAt => _lastSentAt;
  LocationProblem? get problem => _problem;

  /// 画面を閉じている間も送れる端末か。
  bool get supportsBackground => _background.isSupported;

  bool get _wanted => !_disposed && _consented && _disasterId != null;
  bool get _active => _wanted && (_foreground || _backgroundRunning);

  /// 保存してある同意を読む。
  Future<void> load() async {
    final preferences = await SharedPreferences.getInstance();
    // 読み込み中に利用者が切り替えていたら、その操作を優先する。
    if (_disposed || _consentChanged) return;
    _consented = preferences.getString(_consentKey) == _userId();
    _restart();
  }

  /// 送信への同意を切り替える。OFF はすぐに反映する。
  Future<void> setConsent(bool value) async {
    _consentChanged = true;
    _consented = value;
    _queue.clear();
    _lastSentAt = null;
    _problem = null;
    _sendFailed = false;
    if (value) {
      // 許可を求める前に、定期処理が測位を始めないようにする。
      _stop();
      notifyListeners();
    } else {
      _restart();
    }
    final userId = _userId();
    final preferences = await SharedPreferences.getInstance();
    // 保存を待つ間に切り替わっていたら、古い値で上書きしない。
    if (_disposed || _consented != value) return;
    if (value) {
      await preferences.setString(_consentKey, userId);
      await requestPermission();
    } else {
      await preferences.remove(_consentKey);
    }
  }

  /// 位置情報の許可を求めてから、送信を始め直す。
  /// 定期処理では許可を求めない（2分おきにダイアログを出さないため）。
  Future<void> requestPermission() async {
    if (_disposed || !_consented) return;
    try {
      await _location.requestPermission();
      _problem = null;
      if (_disposed || !_consented) return;
      await _background.requestNotificationPermission();
    } on LocationFailure catch (error) {
      _problem = error.problem;
    }
    _restart();
  }

  Future<bool> openSettings(LocationProblem problem) =>
      _location.openSettings(problem);

  /// 災害の確認結果を受け取る。対応中の災害がなければ null。
  void updateDisaster(String? disasterId) {
    if (_disposed || _disasterId == disasterId) return;
    _disasterId = disasterId;
    _queue.clear();
    _lastSentAt = null;
    _sendFailed = false;
    _restart();
  }

  void setForeground(bool value) {
    if (_disposed || _foreground == value) return;
    _foreground = value;
    // 画面を閉じても続けられるなら、測位や送信の途中で止めない。
    if (!value && _backgroundRunning) return;
    _restart();
  }

  /// チェックイン・チェックアウトの操作後に呼び、滞在状態を確認し直す。
  void recheck() {
    if (!_disposed) _restart();
  }

  /// 端末トークンが使えなくなり、別の利用者に切り替わったときに呼ぶ。
  void reset() {
    if (_disposed) return;
    _consentChanged = true;
    _consented = false;
    _disasterId = null;
    _queue.clear();
    _lastSentAt = null;
    _problem = null;
    _sendFailed = false;
    _restart();
  }

  @override
  void dispose() {
    _disposed = true;
    _stop();
    _endBackground();
    _queue.clear();
    _api.close();
    super.dispose();
  }

  void _stop() {
    _generation++;
    _timer?.cancel();
    _timer = null;
  }

  void _restart() {
    if (_disposed) return;
    _stop();
    _halted = false;
    _confirmedNotCheckedIn = false;
    if (!_wanted) _endBackground();
    notifyListeners();
    if (_active) unawaited(_run());
  }

  /// 画面を閉じた後も続けられるようにする。
  ///
  /// OS は背景から始めることを許さないので、アプリの表示中に始めておく。
  Future<void> _beginBackground() async {
    if (_backgroundRunning || !_foreground || !_background.isSupported) return;
    _backgroundRunning = true;
    if (await _background.start()) return;
    _backgroundRunning = false;
    // 始められないまま画面を閉じていたら、送信も止める。
    if (!_disposed && !_foreground) _restart();
  }

  void _endBackground() {
    if (!_backgroundRunning) return;
    _backgroundRunning = false;
    unawaited(_background.stop());
  }

  void _halt() {
    _stop();
    _endBackground();
    _halted = true;
    _queue.clear();
    _sendFailed = false;
    notifyListeners();
  }

  Future<void> _run() async {
    final generation = ++_generation;
    bool isStale() => generation != _generation;

    if (!_confirmedNotCheckedIn) {
      try {
        final checkedIn = await _api.isCheckedIn(_userId());
        if (isStale()) return;
        if (checkedIn) {
          _halt();
          return;
        }
        _confirmedNotCheckedIn = true;
      } on Exception {
        // 滞在状態を確認できるまでは送らず、測位した点を端末に残す。
        if (isStale()) return;
        _sendFailed = true;
      }
    }

    try {
      final position = await _location.locateForTracking();
      if (isStale()) return;
      _problem = null;
      // 位置情報の許可がないと始められないので、測位できてから始める。
      unawaited(_beginBackground());
      if (LocationReportApi.canSend(position)) _queue.add(position);
    } on LocationFailure catch (error) {
      if (isStale()) return;
      _problem = error.problem;
    }

    if (_confirmedNotCheckedIn) {
      final tracking = await _sendQueue(isStale);
      if (isStale()) return;
      if (!tracking) {
        _halt();
        return;
      }
    } else {
      _pruneQueue();
    }
    notifyListeners();
    // 前の処理が終わってから次を予約し、測位と通信を重複させない。
    _timer = Timer(interval, () => unawaited(_run()));
  }

  void _pruneQueue() {
    final oldest = _now().subtract(_maxAge);
    _queue.removeWhere((point) => point.timestamp!.isBefore(oldest));
    if (_queue.length > LocationReportApi.maxPoints) {
      _queue.removeRange(0, _queue.length - LocationReportApi.maxPoints);
    }
  }

  /// たまっている点を送る。サーバーが停止を求めたら false を返す。
  Future<bool> _sendQueue(bool Function() isStale) async {
    _pruneQueue();
    if (_queue.isEmpty) return true;
    final sending = List.of(_queue);
    try {
      final tracking = await _api.send(sending);
      // 途中で背景に移っていても、送れた点は送り直さない。
      _queue.removeWhere(sending.contains);
      if (isStale()) return true;
      _sendFailed = false;
      if (tracking) _lastSentAt = _now();
      return tracking;
    } on ApiException catch (error) {
      // 内容が不正なら、送り直しても通らないので捨てる。
      if (error.statusCode == 400) _queue.removeWhere(sending.contains);
      if (!isStale()) _sendFailed = true;
    } on Exception {
      if (!isStale()) _sendFailed = true;
    }
    return true;
  }
}
