class Shelter {
  const Shelter({
    required this.id,
    required this.latitude,
    required this.longitude,
    required this.name,
    required this.distanceMeters,
    required this.capacity,
    required this.currentOccupancy,
    required this.isOverCapacity,
  });

  final String id;
  final double latitude;
  final double longitude;
  final String name;
  final double distanceMeters;
  final int capacity;
  final int currentOccupancy;
  final bool isOverCapacity;

  bool get isFull => isOverCapacity || currentOccupancy >= capacity;

  // OpenAPIのNearbyShelterから一覧表示に必要なフィールドを読み込む。
  factory Shelter.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final latitude = json['latitude'];
    final longitude = json['longitude'];
    final name = json['name'];
    final distance = json['distanceMeters'];
    final capacity = json['capacity'];
    final occupancy = json['currentOccupancy'];
    final overCapacity = json['isOverCapacity'];
    if (id is! String ||
        id.trim().isEmpty ||
        latitude is! num ||
        !latitude.isFinite ||
        latitude.abs() > 90 ||
        longitude is! num ||
        !longitude.isFinite ||
        longitude.abs() > 180 ||
        name is! String ||
        name.trim().isEmpty ||
        distance is! num ||
        !distance.isFinite ||
        distance < 0 ||
        capacity is! int ||
        capacity < 0 ||
        occupancy is! int ||
        occupancy < 0 ||
        overCapacity is! bool) {
      throw const FormatException('Invalid shelter data');
    }
    return Shelter(
      id: id,
      latitude: latitude.toDouble(),
      longitude: longitude.toDouble(),
      name: name,
      distanceMeters: distance.toDouble(),
      capacity: capacity,
      currentOccupancy: occupancy,
      isOverCapacity: overCapacity,
    );
  }
}
