import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

class Coordinates {
  const Coordinates(
    this.latitude,
    this.longitude, {
    this.accuracyMeters,
    this.timestamp,
  });

  final double latitude;
  final double longitude;
  final double? accuracyMeters;
  final DateTime? timestamp;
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

class DeviceLocationService implements ArrivalLocationService {
  Future<void> _ensurePermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const LocationFailure(LocationProblem.disabled);
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.unableToDetermine) {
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
  );

  @override
  Stream<Coordinates> watch() async* {
    try {
      await _ensurePermission();
      yield* Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 0,
        ),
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

  @override
  Future<Coordinates> locate() async {
    try {
      await _ensurePermission();
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );
      return _coordinates(position);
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
