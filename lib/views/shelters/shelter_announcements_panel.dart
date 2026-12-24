import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/shelter.dart';
import '../../models/shelter_announcement.dart';
import '../../services/api_config.dart';
import '../../services/api_exception.dart';
import '../../services/shelter_announcement_api.dart';

class ShelterAnnouncementsPanel extends StatefulWidget {
  const ShelterAnnouncementsPanel({
    super.key,
    required this.shelter,
    required this.active,
    this.api,
    this.pollInterval = const Duration(seconds: 60),
  });

  final Shelter? shelter;
  final bool active;
  final ShelterAnnouncementApi? api;
  final Duration pollInterval;

  @override
  State<ShelterAnnouncementsPanel> createState() =>
      _ShelterAnnouncementsPanelState();
}

class _ShelterAnnouncementsPanelState extends State<ShelterAnnouncementsPanel>
    with WidgetsBindingObserver {
  late final ShelterAnnouncementApi _api;
  late bool _foreground;
  Timer? _timer;
  int _generation = 0;
  DateTime? _lastRequestAt;
  List<ShelterAnnouncement> _announcements = [];
  String? _error;
  bool _loading = false;
  bool _refreshing = false;

  String? get _shelterId => widget.shelter?.id;

  @override
  void initState() {
    super.initState();
    _api = widget.api ?? ShelterAnnouncementApi();
    _foreground = true;
    WidgetsBinding.instance.addObserver(this);
    if (widget.active && _shelterId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_load());
      });
    }
  }

  @override
  void didUpdateWidget(covariant ShelterAnnouncementsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final shelterChanged = oldWidget.shelter?.id != _shelterId;
    if (shelterChanged) {
      _generation++;
      _timer?.cancel();
      _lastRequestAt = null;
      _announcements = [];
      _error = null;
      _loading = false;
      _refreshing = false;
    }
    if (shelterChanged ||
        (!oldWidget.active && widget.active && _shelterId != null)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_load(force: true));
      });
    }
    if (oldWidget.active && !widget.active) _timer?.cancel();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground) {
      _timer?.cancel();
    } else if (widget.active && _shelterId != null) {
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _generation++;
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    if (widget.api == null) _api.close();
    super.dispose();
  }

  Future<void> _load({bool force = false}) async {
    final shelterId = _shelterId;
    if (!mounted ||
        !_foreground ||
        !widget.active ||
        shelterId == null ||
        _refreshing ||
        (!force &&
            _lastRequestAt != null &&
            DateTime.now().difference(_lastRequestAt!) <
                const Duration(seconds: 2))) {
      return;
    }
    _timer?.cancel();
    final generation = _generation;
    _lastRequestAt = DateTime.now();
    setState(() {
      _loading = _announcements.isEmpty;
      _refreshing = true;
      _error = null;
    });
    try {
      final announcements = await _api.fetchAnnouncements(shelterId);
      if (!mounted || generation != _generation || shelterId != _shelterId) {
        return;
      }
      setState(() => _announcements = announcements);
    } on ApiException catch (error) {
      if (mounted && generation == _generation && shelterId == _shelterId) {
        setState(() => _error = error.userMessage);
      }
    } on ApiConfigurationException catch (error) {
      if (mounted && generation == _generation && shelterId == _shelterId) {
        setState(() => _error = error.toString());
      }
    } on Exception {
      if (mounted && generation == _generation && shelterId == _shelterId) {
        setState(() => _error = 'お知らせを取得できませんでした。通信状態を確認して再読み込みしてください。');
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() {
          _loading = false;
          _refreshing = false;
        });
        _scheduleNextLoad();
      }
    }
  }

  void _scheduleNextLoad() {
    _timer?.cancel();
    if (widget.active &&
        _foreground &&
        _shelterId != null &&
        widget.pollInterval > Duration.zero) {
      _timer = Timer(widget.pollInterval, () => unawaited(_load()));
    }
  }

  String _formatDate(DateTime value) {
    final date = value.toLocal();
    String twoDigits(int number) => number.toString().padLeft(2, '0');
    return '${date.year}/${twoDigits(date.month)}/${twoDigits(date.day)} '
        '${twoDigits(date.hour)}:${twoDigits(date.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final shelter = widget.shelter;
    if (shelter == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            '掲示板を見るには、マップで避難所を選択してください。',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    return RefreshIndicator(
      onRefresh: () => _load(force: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          Text(shelter.name, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          const Text('避難所からのお知らせ'),
          if (_error case final error?)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Material(
                color: Theme.of(context).colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(8),
                child: ListTile(
                  leading: const Icon(Icons.error_outline),
                  title: Text(error),
                  trailing: IconButton(
                    tooltip: '再読み込み',
                    onPressed: _refreshing
                        ? null
                        : () => unawaited(_load(force: true)),
                    icon: const Icon(Icons.refresh),
                  ),
                ),
              ),
            ),
          if (_announcements.isEmpty && _error == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Text(
                '現在、この避難所からのお知らせはありません。',
                textAlign: TextAlign.center,
              ),
            ),
          for (final announcement in _announcements)
            Card(
              margin: const EdgeInsets.only(top: 12),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (announcement.isImportant)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Chip(
                          avatar: const Icon(Icons.priority_high, size: 18),
                          label: const Text('重要'),
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    Text(
                      announcement.title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(announcement.body),
                    const SizedBox(height: 12),
                    Text(
                      '掲載日時：${_formatDate(announcement.publishedAt)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (announcement.expiresAt case final expiresAt?)
                      Text(
                        '掲載期限：${_formatDate(expiresAt)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
