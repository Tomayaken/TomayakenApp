import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../models/arrival_policy.dart';
import '../../models/shelter.dart';
import '../../services/current_location_service.dart';

class ShelterArrivalPage extends StatefulWidget {
  const ShelterArrivalPage({
    super.key,
    required this.shelter,
    this.locationService,
    this.policy = const ArrivalPolicy(),
    this.onCheckIn,
    this.now,
  });

  final Shelter shelter;
  final ArrivalLocationService? locationService;
  final ArrivalPolicy policy;
  final DateTime Function()? now;
  // TODO(checkin-api): 登録APIの呼び出しをここに接続する。
  final Future<void> Function(Shelter shelter)? onCheckIn;

  @override
  State<ShelterArrivalPage> createState() => _ShelterArrivalPageState();
}

class _ShelterArrivalPageState extends State<ShelterArrivalPage>
    with WidgetsBindingObserver {
  late final ArrivalLocationService _location;
  StreamSubscription<Coordinates>? _subscription;
  Timer? _freshnessTimer;
  Timer? _refreshTimer;
  bool _refreshing = false;
  Coordinates? _position;
  ArrivalAssessment _assessment = const ArrivalAssessment(
    ArrivalStatus.waiting,
  );
  LocationProblem? _problem;
  bool _foreground = true;
  bool _interactive = true;
  bool _loading = false;
  bool _checking = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _location = widget.locationService ?? DeviceLocationService();
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground = state == null || state == AppLifecycleState.resumed;
    _interactive = _foreground;
    WidgetsBinding.instance.addObserver(this);
    _freshnessTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !_foreground || _position == null) return;
      final assessment = _assess();
      if (assessment.status != _assessment.status) {
        setState(() => _assessment = assessment);
      }
    });
    // 静止中は位置監視から通知が来ない場合があるため、測位を取り直す。
    _refreshTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      unawaited(_refreshPosition());
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _foreground) _restart();
    });
  }

  ArrivalAssessment _assess() => widget.policy.assess(
    _position,
    widget.shelter,
    widget.now?.call() ?? DateTime.now(),
  );

  bool get _canCheckIn =>
      _foreground &&
      _interactive &&
      !_checking &&
      !_loading &&
      _problem == null &&
      _assess().canCheckIn;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final wasBackground = !_foreground;
      setState(() {
        _foreground = true;
        _interactive = true;
      });
      if (wasBackground) _restart();
    } else if (state == AppLifecycleState.inactive) {
      // OSの権限ダイアログ中は押下を禁止するが、許可要求を重複させない。
      setState(() => _interactive = false);
    } else {
      _generation++;
      unawaited(_subscription?.cancel());
      _subscription = null;
      setState(() {
        _foreground = false;
        _interactive = false;
        _position = null;
        _assessment = const ArrivalAssessment(ArrivalStatus.waiting);
        _checking = false;
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    _generation++;
    _freshnessTimer?.cancel();
    _refreshTimer?.cancel();
    unawaited(_subscription?.cancel());
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _update(Coordinates position) {
    // 遅れて届いた古い測位結果で、新しい位置を上書きしない。
    final previousTime = _position?.timestamp;
    if (previousTime != null &&
        position.timestamp != null &&
        position.timestamp!.isBefore(previousTime)) {
      return;
    }
    setState(() {
      _position = position;
      _assessment = _assess();
    });
  }

  void _failed(Object error) {
    if (!mounted) return;
    _generation++;
    unawaited(_subscription?.cancel());
    _subscription = null;
    setState(() {
      _position = null;
      _assessment = const ArrivalAssessment(ArrivalStatus.waiting);
      _problem = error is LocationFailure
          ? error.problem
          : LocationProblem.unavailable;
      _loading = false;
      _checking = false;
    });
  }

  Future<void> _restart() async {
    if (!mounted || !_foreground || _loading || _checking) return;
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _problem = null;
      _position = null;
      _assessment = const ArrivalAssessment(ArrivalStatus.waiting);
    });
    await _subscription?.cancel();
    _subscription = null;
    if (!mounted || generation != _generation) return;
    try {
      final position = await _location.locate();
      if (!mounted || !_foreground || generation != _generation) return;
      _update(position);
      setState(() => _loading = false);
      _subscription = _location.watch().listen(
        (position) {
          if (mounted && _foreground && generation == _generation) {
            _update(position);
          }
        },
        onError: (Object error) {
          if (mounted && generation == _generation) _failed(error);
        },
        onDone: () {
          if (mounted && generation == _generation) {
            _failed(const LocationFailure(LocationProblem.unavailable));
          }
        },
        cancelOnError: true,
      );
    } catch (error) {
      if (mounted && generation == _generation) _failed(error);
    }
  }

  Future<void> _refreshPosition() async {
    if (!mounted ||
        !_foreground ||
        !_interactive ||
        _loading ||
        _checking ||
        _refreshing ||
        _problem != null ||
        _position == null) {
      return;
    }
    final generation = _generation;
    _refreshing = true;
    try {
      final position = await _location.locate();
      if (mounted && _foreground && generation == _generation) {
        // 取得時刻は書き換えず、古い結果なら引き続きチェックインを禁止する。
        _update(position);
      }
    } catch (error) {
      if (mounted && generation == _generation) _failed(error);
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _checkIn() async {
    if (!_canCheckIn) return;
    final generation = _generation;
    setState(() => _checking = true);
    try {
      final position = await _location.locate();
      if (!mounted ||
          !_foreground ||
          !_interactive ||
          generation != _generation) {
        return;
      }
      _update(position);
      if (_problem != null || !_assess().canCheckIn) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('現在地では到着を確認できません。表示を確認してください。')),
        );
        return;
      }
      if (widget.onCheckIn != null) {
        await widget.onCheckIn!(widget.shelter);
      } else {
        // このIssueは到着判定まで。未登録なのに成功した表示をしない。
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('到着を確認しました'),
            content: const Text('チェックイン可能な範囲内です。\nチェックイン登録はまだ行われていません。'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('閉じる'),
              ),
            ],
          ),
        );
      }
    } on LocationFailure catch (error) {
      if (mounted && generation == _generation) _failed(error);
    } catch (_) {
      if (mounted && generation == _generation) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('処理に失敗しました。もう一度お試しください。')));
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _checking = false);
      }
    }
  }

  String get _message {
    if (!_foreground) return 'アプリに戻ると現在地を再確認します。';
    if (_problem != null) {
      return switch (_problem!) {
        LocationProblem.denied || LocationProblem.deniedForever =>
          kIsWeb
              ? 'ブラウザーのサイト設定で位置情報を許可し、再取得してください。'
              : '端末の設定で位置情報を許可し、再取得してください。',
        LocationProblem.disabled => '端末の位置情報サービスを有効にしてください。',
        LocationProblem.timeout => '現在地の取得に時間がかかっています。再取得してください。',
        LocationProblem.unavailable => '位置情報の監視が停止しました。再取得してください。',
      };
    }
    return switch (_assessment.status) {
      ArrivalStatus.waiting => '現在地を取得しています…',
      ArrivalStatus.stale => '位置情報が古くなりました。再取得してください。',
      ArrivalStatus.lowAccuracy => '位置情報の精度が不十分です。電波の届く場所で再取得してください。',
      ArrivalStatus.invalid => '現在地を正しく確認できません。再取得してください。',
      ArrivalStatus.outside =>
        'チェックイン可能範囲まであと${math.max(1, (_assessment.distanceMeters! - widget.policy.thresholdMeters).ceil())}m',
      ArrivalStatus.inside => '到着しました。チェックイン可能な範囲内です。',
    };
  }

  @override
  Widget build(BuildContext context) {
    final distance = _assessment.distanceMeters;
    return Scaffold(
      appBar: AppBar(title: const Text('到着確認')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.location_on_outlined, size: 56),
              const SizedBox(height: 16),
              Text(
                widget.shelter.name,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 24),
              Text('到着判定：${widget.policy.thresholdMeters.round()}m以内（直線距離）'),
              if (distance != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    '避難所まで ${distance.ceil()}m',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              const SizedBox(height: 16),
              Semantics(liveRegion: true, child: Text(_message)),
              const SizedBox(height: 24),
              FilledButton(
                key: const ValueKey('check-in-button'),
                onPressed: _canCheckIn ? _checkIn : null,
                child: Text(_checking ? '現在地を再確認中…' : 'チェックイン'),
              ),
              TextButton.icon(
                onPressed: _foreground && !_checking && !_loading
                    ? _restart
                    : null,
                icon: const Icon(Icons.refresh),
                label: const Text('現在地を再取得'),
              ),
              if (!kIsWeb &&
                  _problem != null &&
                  (_problem == LocationProblem.denied ||
                      _problem == LocationProblem.deniedForever ||
                      _problem == LocationProblem.disabled))
                TextButton(
                  onPressed: () async {
                    final opened = await _location.openSettings(_problem!);
                    if (!context.mounted || opened) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('端末の設定から位置情報を許可してください。')),
                    );
                  },
                  child: const Text('位置情報の設定を開く'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
