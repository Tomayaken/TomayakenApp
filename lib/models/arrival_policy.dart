import 'package:geolocator/geolocator.dart';

import '../services/current_location_service.dart';
import 'shelter.dart';

enum ArrivalStatus { waiting, stale, lowAccuracy, invalid, outside, inside }

class ArrivalAssessment {
  const ArrivalAssessment(this.status, {this.distanceMeters});
  final ArrivalStatus status;
  final double? distanceMeters;
  bool get canCheckIn => status == ArrivalStatus.inside;
}

class ArrivalPolicy {
  const ArrivalPolicy({this.thresholdMeters = 100});

  final double thresholdMeters;
  static const maxPositionAge = Duration(seconds: 30);
  static const maxAccuracyMeters = 50.0;

  ArrivalAssessment assess(
    Coordinates? position,
    Shelter shelter,
    DateTime now,
  ) {
    if (position == null) return const ArrivalAssessment(ArrivalStatus.waiting);
    if (!position.latitude.isFinite ||
        position.latitude.abs() > 90 ||
        !position.longitude.isFinite ||
        position.longitude.abs() > 180 ||
        !shelter.latitude.isFinite ||
        shelter.latitude.abs() > 90 ||
        !shelter.longitude.isFinite ||
        shelter.longitude.abs() > 180) {
      return const ArrivalAssessment(ArrivalStatus.invalid);
    }
    final time = position.timestamp;
    if (time == null ||
        now.difference(time) > maxPositionAge ||
        time.difference(now) > const Duration(seconds: 5)) {
      return const ArrivalAssessment(ArrivalStatus.stale);
    }
    final accuracy = position.accuracyMeters;
    if (accuracy == null ||
        !accuracy.isFinite ||
        accuracy <= 0 ||
        accuracy > maxAccuracyMeters) {
      return const ArrivalAssessment(ArrivalStatus.lowAccuracy);
    }
    final distance = Geolocator.distanceBetween(
      position.latitude,
      position.longitude,
      shelter.latitude,
      shelter.longitude,
    );
    return ArrivalAssessment(
      // 球面距離の浮動小数点誤差だけを吸収する（許容差は1マイクロメートル）。
      distance <= thresholdMeters + 0.000001
          ? ArrivalStatus.inside
          : ArrivalStatus.outside,
      distanceMeters: distance,
    );
  }
}
