class Shelter {
  const Shelter({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    this.crowding,
    this.distanceMeters,
    this.address,
    this.capacity,
    this.currentOccupancy,
    this.isOverCapacity,
  });

  final String id;
  final String name;
  final double latitude;
  final double longitude;
  final String? crowding;
  final double? distanceMeters;
  final String? address;
  final int? capacity;
  final int? currentOccupancy;
  final bool? isOverCapacity;

  bool get isFull =>
      isOverCapacity == true ||
      (capacity != null &&
          currentOccupancy != null &&
          currentOccupancy! >= capacity!);

  // 近隣検索では距離と人数が必須。地図の一覧・詳細では距離がない場合もある。
  factory Shelter.fromNearbyJson(Map<String, dynamic> json) {
    final shelter = Shelter.fromJson(json);
    if (shelter.distanceMeters == null ||
        shelter.capacity == null ||
        shelter.currentOccupancy == null ||
        shelter.isOverCapacity == null) {
      throw const FormatException('近隣避難所の距離・人数がありません。');
    }
    return shelter;
  }

  factory Shelter.fromJson(Map<String, dynamic> json) {
    final id = json['id'] ?? json['shelterId'];
    final name = json['name'] ?? json['shelterName'];
    final latitude = json['latitude'] ?? json['lat'];
    final longitude = json['longitude'] ?? json['lng'] ?? json['lon'];
    if (id == null || name == null || latitude == null || longitude == null) {
      throw const FormatException('避難所データに必須項目がありません。');
    }

    final lat = _asDouble(latitude);
    final lon = _asDouble(longitude);
    if (id.toString().trim().isEmpty ||
        name.toString().trim().isEmpty ||
        lat.abs() > 90 ||
        lon.abs() > 180) {
      throw const FormatException('避難所の名前・座標が不正です。');
    }
    final capacity = json['capacity'];
    final occupancy = json['currentOccupancy'];
    final overCapacity = json['isOverCapacity'];
    if ((capacity != null && (capacity is! int || capacity < 0)) ||
        (occupancy != null && (occupancy is! int || occupancy < 0)) ||
        (overCapacity != null && overCapacity is! bool)) {
      throw const FormatException('避難所の人数が不正です。');
    }
    return Shelter(
      id: id.toString(),
      name: name.toString(),
      latitude: lat,
      longitude: lon,
      capacity: capacity as int?,
      currentOccupancy: occupancy as int?,
      isOverCapacity: overCapacity as bool?,
      crowding: (json['crowding'] ?? json['congestion'] ?? json['status'])
          ?.toString(),
      distanceMeters: _asNullableDouble(
        json['distanceMeters'] ?? json['distance'],
      ),
      address: (json['address'] ?? json['location'])?.toString(),
    );
  }

  static double _asDouble(Object value) {
    final result = double.tryParse(value.toString());
    if (result == null || !result.isFinite) {
      throw const FormatException('緯度・経度が不正です。');
    }
    return result;
  }

  static double? _asNullableDouble(Object? value) {
    if (value == null) return null;
    final result = double.tryParse(value.toString());
    if (result == null || !result.isFinite || result < 0) {
      throw const FormatException('避難所までの距離が不正です。');
    }
    return result;
  }
}
