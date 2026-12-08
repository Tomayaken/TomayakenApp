import 'package:flutter_test/flutter_test.dart';
import 'package:tomayaken_app/models/shelter.dart';

void main() {
  const coordinates = {
    'id': 'shelter-1',
    'name': '中央避難所',
    'latitude': 35.0,
    'longitude': 139.0,
  };

  test('地図の応答では距離・人数を捏造せず、近隣検索では欠落を拒否する', () {
    final shelter = Shelter.fromJson(coordinates);
    expect(shelter.distanceMeters, isNull);
    expect(shelter.capacity, isNull);
    expect(() => Shelter.fromNearbyJson(coordinates), throwsFormatException);
  });

  test('APIの避難所座標と人数を地図と近隣一覧で共有する', () {
    final shelter = Shelter.fromNearbyJson({
      ...coordinates,
      'distanceMeters': 50,
      'capacity': 100,
      'currentOccupancy': 100,
      'isOverCapacity': false,
      'address': 'テスト住所',
    });
    expect(shelter.id, 'shelter-1');
    expect(shelter.latitude, 35);
    expect(shelter.longitude, 139);
    expect(shelter.address, 'テスト住所');
    expect(shelter.distanceMeters, 50);
    expect(shelter.isFull, isTrue);
  });

  test('不正な座標・距離・人数を拒否する', () {
    for (final invalid in [
      {'latitude': 91},
      {'longitude': double.nan},
      {'distanceMeters': -1},
      {'distanceMeters': double.infinity},
      {'capacity': -1},
      {'currentOccupancy': 'unknown'},
      {'isOverCapacity': 'true'},
    ]) {
      expect(
        () => Shelter.fromJson({...coordinates, ...invalid}),
        throwsFormatException,
      );
    }
  });
}
