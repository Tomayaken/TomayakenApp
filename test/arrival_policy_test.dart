import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:tomayaken_app/models/arrival_policy.dart';
import 'package:tomayaken_app/models/shelter.dart';
import 'package:tomayaken_app/services/current_location_service.dart';

const target = Shelter(
  id: 'target',
  latitude: 0,
  longitude: 0,
  name: '対象避難所',
  distanceMeters: 0,
  capacity: 100,
  currentOccupancy: 0,
  isOverCapacity: false,
);

void main() {
  final now = DateTime(2026, 11, 24);
  final metersPerDegree = Geolocator.distanceBetween(0, 0, 1, 0);
  Coordinates fix(double meters, {double accuracy = 10, DateTime? time}) =>
      Coordinates(
        meters / metersPerDegree,
        0,
        accuracyMeters: accuracy,
        timestamp: time ?? now,
      );
  const policy = ArrivalPolicy();

  test('100m境界の内外で到着判定を切り替える', () {
    expect(policy.assess(fix(99.99), target, now).canCheckIn, isTrue);
    final boundary = policy.assess(fix(100), target, now);
    expect(boundary.distanceMeters, closeTo(100, 0.000001));
    expect(boundary.canCheckIn, isTrue);
    expect(policy.assess(fix(100.01), target, now).canCheckIn, isFalse);
  });

  test('同じ座標は0mで、しきい値は50mなどへ変更できる', () {
    expect(policy.assess(fix(0), target, now).distanceMeters, 0);
    expect(
      const ArrivalPolicy(
        thresholdMeters: 50,
      ).assess(fix(51), target, now).canCheckIn,
      isFalse,
    );
  });

  test('未取得・古い位置・精度不足・不正座標は範囲内でも無効', () {
    expect(policy.assess(null, target, now).canCheckIn, isFalse);
    expect(
      policy
          .assess(
            fix(0, time: now.subtract(const Duration(seconds: 31))),
            target,
            now,
          )
          .status,
      ArrivalStatus.stale,
    );
    expect(
      policy.assess(fix(0, accuracy: 51), target, now).status,
      ArrivalStatus.lowAccuracy,
    );
    // 粗い位置は時間が経っても、原因である精度不足のまま案内する。
    expect(
      policy
          .assess(
            fix(
              0,
              accuracy: 51,
              time: now.subtract(const Duration(seconds: 31)),
            ),
            target,
            now,
          )
          .status,
      ArrivalStatus.lowAccuracy,
    );
    expect(
      policy.assess(fix(0, accuracy: double.nan), target, now).canCheckIn,
      isFalse,
    );
    expect(
      policy.assess(const Coordinates(0, 0), target, now).canCheckIn,
      isFalse,
    );
    expect(
      policy
          .assess(
            Coordinates(91, 0, timestamp: now, accuracyMeters: 10),
            target,
            now,
          )
          .canCheckIn,
      isFalse,
    );
    expect(
      policy
          .assess(
            fix(0, time: now.add(const Duration(minutes: 1))),
            target,
            now,
          )
          .canCheckIn,
      isFalse,
    );
  });
}
