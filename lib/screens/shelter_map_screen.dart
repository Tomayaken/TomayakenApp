import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../models/shelter.dart';
import '../services/api_exception.dart';
import '../services/shelter_service.dart';

class ShelterMapScreen extends StatefulWidget {
  const ShelterMapScreen({
    super.key,
    this.shelterService,
    this.locationService,
    this.openHousehold,
  });

  final ShelterService? shelterService;
  final LocationService? locationService;
  final VoidCallback? openHousehold;

  @override
  State<ShelterMapScreen> createState() => _ShelterMapScreenState();
}

class _ShelterMapScreenState extends State<ShelterMapScreen> {
  static const _fallbackCenter = LatLng(35.681236, 139.767125);
  static const _shelterIdsWithoutMapPins = {
    '01a19fe0-339a-77ad-8adf-2fd52c8110fa',
    '01a19fe0-339d-7651-b398-8ae97d2d07cb',
  };

  late final ShelterService _shelterService;
  late final LocationService _locationService;
  final MapController _mapController = MapController();
  bool _useGsiMap = false;
  List<Shelter> _shelters = [];
  Position? _currentPosition;
  Shelter? _selectedShelter;
  String? _errorMessage;
  bool _isLoading = true;
  bool _isLoadingDetails = false;

  @override
  void initState() {
    super.initState();
    _shelterService = widget.shelterService ?? ShelterService();
    _locationService = widget.locationService ?? LocationService();
    _loadMapData();
  }

  Future<void> _loadMapData() async {
    Position? position;
    String? locationError;
    try {
      position = await _locationService.getCurrentPosition();
    } on Exception catch (error) {
      locationError = error.toString();
    }

    try {
      final shelters = await _shelterService.fetchShelters();
      if (!mounted) return;
      setState(() {
        _currentPosition = position;
        _shelters = shelters;
        _isLoading = false;
        _errorMessage = locationError;
      });
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        final message = error is ApiException
            ? error.userMessage
            : error.toString();
        _errorMessage = locationError == null
            ? message
            : '$locationError\n$message';
      });
    }
  }

  Future<void> _selectShelter(Shelter shelter) async {
    setState(() {
      _selectedShelter = shelter;
      _isLoadingDetails = true;
    });
    try {
      final details = await _shelterService.fetchShelter(shelter.id);
      if (!mounted) return;
      setState(() {
        _selectedShelter = details;
        _isLoadingDetails = false;
      });
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoadingDetails = false;
        _errorMessage = error is ApiException
            ? error.userMessage
            : error.toString();
      });
    }
  }

  LatLng get _center {
    final position = _currentPosition;
    return position == null
        ? _fallbackCenter
        : LatLng(position.latitude, position.longitude);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('避難所マップ'),
        actions: [
          if (widget.openHousehold != null)
            IconButton(
              tooltip: '世帯メンバー',
              onPressed: widget.openHousehold,
              icon: const Icon(Icons.group),
            ),
          PopupMenuButton<bool>(
            tooltip: '地図を切り替え',
            onSelected: (value) => setState(() => _useGsiMap = value),
            itemBuilder: (context) => const [
              PopupMenuItem(value: false, child: Text('OpenStreetMap')),
              PopupMenuItem(value: true, child: Text('国土地理院地図')),
            ],
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Stack(
              children: [
                FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: _fallbackCenter,
                    initialZoom: 13,
                    onTap: (_, _) => setState(() => _selectedShelter = null),
                  ),
                  children: [
                    TileLayer(
                      urlTemplate: _useGsiMap
                          ? 'https://cyberjapandata.gsi.go.jp/xyz/std/{z}/{x}/{y}.png'
                          : 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.tomayaken.app',
                      maxNativeZoom: _useGsiMap ? 18 : 19,
                    ),
                    MarkerLayer(
                      markers: [
                        ..._shelters
                            .where(
                              (shelter) => !_shelterIdsWithoutMapPins.contains(
                                shelter.id,
                              ),
                            )
                            .map(
                              (shelter) => Marker(
                                point: LatLng(
                                  shelter.latitude,
                                  shelter.longitude,
                                ),
                                width: 44,
                                height: 44,
                                child: IconButton(
                                  tooltip: shelter.name,
                                  onPressed: () => _selectShelter(shelter),
                                  icon: const Icon(
                                    Icons.location_on,
                                    color: Colors.red,
                                    size: 36,
                                  ),
                                ),
                              ),
                            ),
                        if (_currentPosition != null)
                          Marker(
                            point: LatLng(
                              _currentPosition!.latitude,
                              _currentPosition!.longitude,
                            ),
                            width: 32,
                            height: 32,
                            child: const DecoratedBox(
                              decoration: BoxDecoration(
                                color: Colors.blue,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.my_location,
                                color: Colors.white,
                                size: 20,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
                Align(
                  alignment: Alignment.bottomRight,
                  child: SafeArea(
                    minimum: const EdgeInsets.all(4),
                    child: DecoratedBox(
                      decoration: const BoxDecoration(color: Colors.white),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 2,
                        ),
                        child: Text(
                          _useGsiMap
                              ? '地図: 国土地理院'
                              : '© OpenStreetMap contributors',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ),
                    ),
                  ),
                ),
                if (_errorMessage != null)
                  _ErrorBanner(
                    message: _errorMessage!,
                    onClose: () => setState(() => _errorMessage = null),
                  ),
                if (_selectedShelter != null)
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: _ShelterCard(
                      shelter: _selectedShelter!,
                      isLoading: _isLoadingDetails,
                      onClose: () => setState(() => _selectedShelter = null),
                    ),
                  ),
              ],
            ),
      floatingActionButton: _isLoading
          ? null
          : FloatingActionButton(
              tooltip: '現在地へ移動',
              onPressed: () => _mapController.move(_center, 13),
              child: const Icon(Icons.my_location),
            ),
    );
  }
}

class LocationService {
  Future<Position> getCurrentPosition() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const LocationException('位置情報サービスを有効にしてください。');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw const LocationException('位置情報の利用を許可してください。');
    }
    return Geolocator.getCurrentPosition();
  }
}

class LocationException implements Exception {
  const LocationException(this.message);

  final String message;

  @override
  String toString() => message;
}

class _ShelterCard extends StatelessWidget {
  const _ShelterCard({
    required this.shelter,
    required this.isLoading,
    required this.onClose,
  });

  final Shelter shelter;
  final bool isLoading;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    shelter.name,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  onPressed: onClose,
                  icon: const Icon(Icons.close),
                  tooltip: '閉じる',
                ),
              ],
            ),
            if (shelter.address != null) Text(shelter.address!),
            if (shelter.crowding != null) Text('混雑状況: ${shelter.crowding}'),
            if (shelter.distanceMeters != null)
              Text('距離: ${shelter.distanceMeters!.round()}m'),
            if (isLoading)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: LinearProgressIndicator(),
              ),
          ],
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message, required this.onClose});

  final String message;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.errorContainer,
      child: ListTile(
        leading: Icon(
          Icons.error_outline,
          color: Theme.of(context).colorScheme.onErrorContainer,
        ),
        title: Text(message),
        trailing: IconButton(
          onPressed: onClose,
          icon: const Icon(Icons.close),
          tooltip: '閉じる',
        ),
      ),
    );
  }
}
