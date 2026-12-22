import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'api_exception.dart';
import 'current_location_service.dart';

/// 到着予測のために、現在地をサーバーへ送る API。
///
/// 端末トークンが必要なので、[http.Client] には `UserSession.client()` を渡す。
class LocationReportApi {
  LocationReportApi({required http.Client client, ApiConfig? apiConfig})
    : _client = client,
      _apiConfig = apiConfig ?? const ApiConfig();

  /// 1回に送れる点の上限（OpenAPI の `maxItems`）。
  static const maxPoints = 100;

  static const _timeout = Duration(seconds: 15);

  final http.Client _client;
  final ApiConfig _apiConfig;

  /// [userId] の本人が、いずれかの避難所に滞在中か。
  Future<bool> isCheckedIn(String userId) async {
    final body = _decode(
      await _client
          .get(
            _apiConfig.endpoint('/me/checkins'),
            headers: {'Accept': 'application/json'},
          )
          .timeout(_timeout),
    );
    final items = body['items'];
    if (items is List) {
      for (final item in items) {
        if (item case {
          'user': {'id': final String id},
          'checkin': final Object? checkIn,
        } when id == userId) {
          return checkIn != null;
        }
      }
    }
    throw const FormatException('Invalid check-in list');
  }

  /// 位置を送る。サーバーが定期送信の停止を求めたら false を返す。
  Future<bool> send(List<Coordinates> points) async {
    final body = _decode(
      await _client
          .post(
            _apiConfig.endpoint('/me/locations'),
            headers: {
              'Accept': 'application/json',
              'Content-Type': 'application/json; charset=utf-8',
            },
            body: jsonEncode({'points': points.map(_point).toList()}),
          )
          .timeout(_timeout),
    );
    final tracking = body['tracking'];
    if (tracking is! bool) throw const FormatException('Invalid tracking');
    return tracking;
  }

  void close() => _client.close();

  Map<String, dynamic> _decode(http.Response response) {
    if (response.statusCode != 200) throw ApiException.fromResponse(response);
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    if (body is! Map<String, dynamic>) {
      throw const FormatException('Invalid response');
    }
    return body;
  }

  /// 必須項目がそろい、サーバーが受け取れる形の点か。
  static bool canSend(Coordinates point) =>
      point.timestamp != null &&
      (point.accuracyMeters?.isFinite ?? false) &&
      point.latitude.isFinite &&
      point.latitude.abs() <= 90 &&
      point.longitude.isFinite &&
      point.longitude.abs() <= 180;

  static Map<String, Object> _point(Coordinates point) {
    final speed = point.speed;
    final heading = point.heading;
    final isMocked = point.isMocked;
    return {
      'latitude': point.latitude,
      'longitude': point.longitude,
      'accuracy': point.accuracyMeters!,
      // 無効値（-1 など）は送らない。
      if (speed != null && speed.isFinite && speed >= 0) 'speed': speed,
      if (heading != null && heading >= 0 && heading < 360) 'heading': heading,
      'isMocked': ?isMocked,
      // 送信時刻ではなく測位した時刻。UTC なのでオフセットは Z になる。
      'recordedAt': point.timestamp!.toUtc().toIso8601String(),
    };
  }
}
