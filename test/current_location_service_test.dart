import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:tomayaken_app/services/current_location_service.dart';

class _LocationPlatform extends GeolocatorPlatform {
  bool enabled = true;
  LocationPermission permission = LocationPermission.denied;
  LocationPermission requestedPermission = LocationPermission.whileInUse;
  int requests = 0;
  int positionRequests = 0;
  bool timeout = false;
  final updates = StreamController<Position>.broadcast();
  int watchRequests = 0;
  final settings = <LocationSettings?>[];

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    watchRequests++;
    settings.add(locationSettings);
    expect(locationSettings?.accuracy, LocationAccuracy.high);
    expect(locationSettings?.distanceFilter, 0);
    return updates.stream;
  }

  @override
  Future<bool> isLocationServiceEnabled() async => enabled;
  @override
  Future<LocationPermission> checkPermission() async => permission;
  @override
  Future<LocationPermission> requestPermission() async {
    requests++;
    return requestedPermission;
  }

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async {
    positionRequests++;
    settings.add(locationSettings);
    expect(locationSettings?.timeLimit, const Duration(seconds: 20));
    if (timeout) throw TimeoutException('GPS timeout');
    return position(firstAccuracy);
  }

  double firstAccuracy = 10;

  Position position(double accuracy) => Position(
    longitude: 139,
    latitude: 35,
    timestamp: DateTime(2026),
    accuracy: accuracy,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
  );
}

void main() {
  late GeolocatorPlatform original;
  late _LocationPlatform platform;
  setUp(() {
    original = GeolocatorPlatform.instance;
    platform = _LocationPlatform();
    GeolocatorPlatform.instance = platform;
  });
  tearDown(() async {
    await platform.updates.close();
    GeolocatorPlatform.instance = original;
  });

  test('位置情報ストリームを座標・精度・日時付きで受け取り、購読解除できる', () async {
    final positions = <Coordinates>[];
    final subscription = DeviceLocationService().watch().listen(positions.add);
    await Future<void>.delayed(Duration.zero);
    platform.updates.add(
      await platform.getCurrentPosition(
        locationSettings: const LocationSettings(
          timeLimit: Duration(seconds: 20),
        ),
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(platform.watchRequests, 1);
    expect(positions.single.latitude, 35);
    expect(positions.single.accuracyMeters, 10);
    expect(positions.single.timestamp, DateTime(2026));
    await subscription.cancel();
    expect(platform.updates.hasListener, isFalse);
  });

  test('監視開始時に権限が拒否されたら位置ストリームを開始しない', () async {
    platform.requestedPermission = LocationPermission.denied;
    await expectLater(
      DeviceLocationService().watch(),
      emitsError(isA<LocationFailure>()),
    );
    expect(platform.watchRequests, 0);
  });

  test('位置サービス停止のストリームエラーを案内用に変換する', () async {
    final result = expectLater(
      DeviceLocationService().watch(),
      emitsError(
        isA<LocationFailure>().having(
          (f) => f.problem,
          'problem',
          LocationProblem.disabled,
        ),
      ),
    );
    await Future<void>.delayed(Duration.zero);
    platform.updates.addError(LocationServiceDisabledException());
    await result;
  });

  test('未許可なら権限を要求し、許可後だけ座標を取得する', () async {
    final result = await DeviceLocationService().locate();
    expect(platform.requests, 1);
    expect(result.latitude, 35);
    expect(result.longitude, 139);
  });

  test('定期送信の測位では、未許可でも権限を要求しない', () async {
    await expectLater(
      DeviceLocationService().locateForTracking(),
      throwsA(
        isA<LocationFailure>().having(
          (f) => f.problem,
          'problem',
          LocationProblem.denied,
        ),
      ),
    );
    expect(platform.requests, 0);
    expect(platform.positionRequests, 0);
  });

  test('定期送信の測位だけ、設定のダイアログを出さないLocationManagerを使う', () async {
    bool forced(LocationSettings? settings) =>
        settings is AndroidSettings && settings.forceLocationManager;

    platform.permission = LocationPermission.whileInUse;
    platform.firstAccuracy = 500;
    final tracking = DeviceLocationService().locateForTracking();
    await pumpEventQueue();
    platform.updates.add(platform.position(20));
    expect((await tracking).accuracyMeters, 20);
    expect(platform.settings.map(forced), [true, true]);

    platform.settings.clear();
    final normal = DeviceLocationService().locate();
    await pumpEventQueue();
    platform.updates.add(platform.position(20));
    await normal;
    expect(platform.settings.map(forced), [false, false]);
  });

  test('速さと向きは、OSが値を返したときだけ持つ', () async {
    platform.permission = LocationPermission.whileInUse;
    final result = await DeviceLocationService().locateForTracking();
    expect(result.speed, isNull);
    expect(result.heading, isNull);
    expect(result.isMocked, isFalse);
  });

  test('許可済みなら再要求しない', () async {
    platform.permission = LocationPermission.whileInUse;
    await DeviceLocationService().locate();
    expect(platform.requests, 0);
    expect(platform.positionRequests, 1);
    expect(platform.watchRequests, 0);
  });

  test('最初の位置が粗ければ、使える精度になるまで測位を続ける', () async {
    platform.permission = LocationPermission.whileInUse;
    platform.firstAccuracy = 500;
    final result = DeviceLocationService().locate();
    await pumpEventQueue();
    platform.updates.add(platform.position(120));
    await pumpEventQueue();
    platform.updates.add(platform.position(20));
    expect((await result).accuracyMeters, 20);
    expect(platform.updates.hasListener, isFalse);
  });

  test('改善しなければ、時間切れまでで最も良い位置を返す', () async {
    platform.permission = LocationPermission.whileInUse;
    platform.firstAccuracy = 500;
    final result = DeviceLocationService(
      refineDuration: const Duration(milliseconds: 100),
    ).locate();
    await pumpEventQueue();
    platform.updates.add(platform.position(120));
    platform.updates.add(platform.position(300));
    expect((await result).accuracyMeters, 120);
    expect(platform.updates.hasListener, isFalse);
  });

  test('追加の測位が失敗しても、最初の位置を返す', () async {
    platform.permission = LocationPermission.whileInUse;
    platform.firstAccuracy = 500;
    final result = DeviceLocationService().locate();
    await pumpEventQueue();
    platform.updates.addError(LocationServiceDisabledException());
    expect((await result).accuracyMeters, 500);
  });

  test('ブラウザーで権限状態を判別できない場合も許可を要求する', () async {
    platform.permission = LocationPermission.unableToDetermine;
    await DeviceLocationService().locate();
    expect(platform.requests, 1);
    expect(platform.positionRequests, 1);
  });

  for (final permission in [
    LocationPermission.denied,
    LocationPermission.deniedForever,
  ]) {
    test('拒否時はGPSへ進まない: $permission', () async {
      platform.permission = permission;
      platform.requestedPermission = permission;
      final expectedProblem = permission == LocationPermission.denied
          ? LocationProblem.denied
          : LocationProblem.deniedForever;
      await expectLater(
        DeviceLocationService().locate(),
        throwsA(
          isA<LocationFailure>().having(
            (f) => f.problem,
            'problem',
            expectedProblem,
          ),
        ),
      );
      expect(platform.positionRequests, 0);
      expect(
        platform.requests,
        permission == LocationPermission.denied ? 1 : 0,
      );
    });
  }

  test('位置情報サービスが無効なら権限要求・GPS取得をしない', () async {
    platform.enabled = false;
    await expectLater(
      DeviceLocationService().locate(),
      throwsA(
        isA<LocationFailure>().having(
          (f) => f.problem,
          'problem',
          LocationProblem.disabled,
        ),
      ),
    );
    expect(platform.requests, 0);
    expect(platform.positionRequests, 0);
  });

  test('GPSタイムアウトを案内用の状態へ変換する', () async {
    platform.timeout = true;
    await expectLater(
      DeviceLocationService().locate(),
      throwsA(
        isA<LocationFailure>().having(
          (f) => f.problem,
          'problem',
          LocationProblem.timeout,
        ),
      ),
    );
  });
}
