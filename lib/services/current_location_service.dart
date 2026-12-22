import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

class Coordinates {
  const Coordinates(
    this.latitude,
    this.longitude, {
    this.accuracyMeters,
    this.timestamp,
    this.speed,
    this.heading,
    this.isMocked,
  });

  final double latitude;
  final double longitude;
  final double? accuracyMeters;
  final DateTime? timestamp;

  /// 移動の速さ（m/s）。OS から取れなければ null。
  final double? speed;

  /// 移動の向き（真北から時計回りの度）。OS から取れなければ null。
  final double? heading;

  /// 偽装された位置か。
  final bool? isMocked;

  /// 到着判定に使える誤差の上限。
  static const maxUsableAccuracyMeters = 50.0;

  bool get _hasAccuracy {
    final accuracy = accuracyMeters;
    return accuracy != null && accuracy.isFinite && accuracy > 0;
  }

  bool get hasUsableAccuracy =>
      _hasAccuracy && accuracyMeters! <= maxUsableAccuracyMeters;

  bool isMoreAccurateThan(Coordinates other) =>
      _hasAccuracy &&
      (!other._hasAccuracy || accuracyMeters! < other.accuracyMeters!);
}

enum LocationProblem { denied, deniedForever, disabled, timeout, unavailable }

class LocationFailure implements Exception {
  const LocationFailure(this.problem);
  final LocationProblem problem;
}

abstract interface class CurrentLocationService {
  Future<Coordinates> locate();
  Future<bool> openSettings(LocationProblem problem);
}

abstract interface class ArrivalLocationService
    implements CurrentLocationService {
  Stream<Coordinates> watch();
}

/// 定期送信のための測位。許可を求めるのは [requestPermission] だけにして、
/// 定期処理の途中で許可のダイアログを出さない。
abstract interface class TrackingLocationService {
  Future<void> requestPermission();
  Future<Coordinates> locateForTracking();
  Future<bool> openSettings(LocationProblem problem);
}

class DeviceLocationService
    implements ArrivalLocationService, TrackingLocationService {
  DeviceLocationService({this.refineDuration = const Duration(seconds: 8)});

  /// 最初の位置の精度が足りないときに、測位を続ける最長の時間。
  final Duration refineDuration;

  Future<void> _ensurePermission({bool request = true}) async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const LocationFailure(LocationProblem.disabled);
    }
    var permission = await Geolocator.checkPermission();
    if (request &&
        (permission == LocationPermission.denied ||
            permission == LocationPermission.unableToDetermine)) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      throw const LocationFailure(LocationProblem.deniedForever);
    }
    if (permission != LocationPermission.whileInUse &&
        permission != LocationPermission.always) {
      throw const LocationFailure(LocationProblem.denied);
    }
  }

  Coordinates _coordinates(Position position) => Coordinates(
    position.latitude,
    position.longitude,
    accuracyMeters: position.accuracy,
    timestamp: position.timestamp,
    speed: position.hasSpeed ? position.speed : null,
    heading: position.hasHeading ? position.heading : null,
    isMocked: position.isMocked,
  );

  /// 定期送信では、Android の LocationManager を使う。既定の測位は、端末の
  /// 「位置情報の精度」が OFF だと、測位のたびに設定のダイアログを出すため。
  static LocationSettings _settings({
    required bool tracking,
    Duration? timeLimit,
  }) => tracking && !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? AndroidSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 0,
          timeLimit: timeLimit,
          forceLocationManager: true,
        )
      : LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 0,
          timeLimit: timeLimit,
        );

  @override
  Stream<Coordinates> watch() => _watch(tracking: false);

  Stream<Coordinates> _watch({required bool tracking}) async* {
    try {
      await _ensurePermission(request: !tracking);
      yield* Geolocator.getPositionStream(
        locationSettings: _settings(tracking: tracking),
      ).transform(
        StreamTransformer<Position, Coordinates>.fromHandlers(
          handleData: (position, sink) => sink.add(_coordinates(position)),
          handleError: (error, stack, sink) {
            final problem = error is LocationServiceDisabledException
                ? LocationProblem.disabled
                : error is PermissionDeniedException
                ? LocationProblem.denied
                : LocationProblem.unavailable;
            sink.addError(LocationFailure(problem), stack);
          },
        ),
      );
    } on LocationFailure {
      rethrow;
    } on LocationServiceDisabledException {
      throw const LocationFailure(LocationProblem.disabled);
    } on PermissionDeniedException {
      throw const LocationFailure(LocationProblem.denied);
    } catch (_) {
      throw const LocationFailure(LocationProblem.unavailable);
    }
  }

  /// 測位の初回は誤差が大きいことがあるため、精度が足りなければ少しだけ測位を続け、
  /// 最も精度の良い位置を返す。改善しない・途中で失敗した場合も、得られた位置を返す。
  Future<Coordinates> _refine(
    Coordinates first, {
    required bool tracking,
  }) async {
    if (first.hasUsableAccuracy) return first;
    var best = first;
    final done = Completer<void>();
    void finish() {
      if (!done.isCompleted) done.complete();
    }

    final timer = Timer(refineDuration, finish);
    final subscription = _watch(tracking: tracking).listen(
      (position) {
        if (position.isMoreAccurateThan(best)) best = position;
        if (best.hasUsableAccuracy) finish();
      },
      onError: (Object _) => finish(),
      onDone: finish,
      cancelOnError: true,
    );
    await done.future;
    timer.cancel();
    await subscription.cancel();
    return best;
  }

  @override
  Future<Coordinates> locate() => _locate(tracking: false);

  @override
  Future<Coordinates> locateForTracking() => _locate(tracking: true);

  @override
  Future<void> requestPermission() async {
    try {
      await _ensurePermission();
    } on LocationFailure {
      rethrow;
    } catch (_) {
      throw const LocationFailure(LocationProblem.unavailable);
    }
  }

  Future<Coordinates> _locate({required bool tracking}) async {
    try {
      await _ensurePermission(request: !tracking);
      final position = await Geolocator.getCurrentPosition(
        locationSettings: _settings(
          tracking: tracking,
          timeLimit: const Duration(seconds: 20),
        ),
      );
      return await _refine(_coordinates(position), tracking: tracking);
    } on TimeoutException {
      throw const LocationFailure(LocationProblem.timeout);
    } on LocationServiceDisabledException {
      throw const LocationFailure(LocationProblem.disabled);
    } on PermissionDeniedException {
      throw const LocationFailure(LocationProblem.denied);
    } on LocationFailure {
      rethrow;
    } catch (_) {
      throw const LocationFailure(LocationProblem.unavailable);
    }
  }

  @override
  Future<bool> openSettings(LocationProblem problem) async {
    if (kIsWeb) return false;
    try {
      return problem == LocationProblem.disabled
          ? await Geolocator.openLocationSettings()
          : await Geolocator.openAppSettings();
    } catch (_) {
      return false;
    }
  }
}
