import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../services/current_location_service.dart';
import '../../services/location_tracker.dart';

/// 到着予測のための位置情報の送信を、利用者が ON / OFF する欄。
///
/// 対応中の災害があるか、同意が ON の間だけ表示する（いつでも OFF にできるように）。
class LocationSharingTile extends StatelessWidget {
  const LocationSharingTile({super.key, required this.tracker});

  final LocationTracker tracker;

  Future<void> _change(BuildContext context, bool value) async {
    if (value) {
      final agreed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('現在地を送信しますか？'),
          scrollable: true,
          content: Text(
            '避難所に着く人数の予測と物資の配分のために、現在地を運営のサーバーへ送ります。\n\n'
            '${tracker.supportsBackground ? '・災害の対応中に、約2分おきに送ります。画面を閉じている間も、通知を表示して送り続けます。\n'
                      '・アプリを終了すると止まります。\n' : '・災害の対応中に、このアプリを開いている間だけ、約2分おきに送ります。\n'}'
            '・避難所にチェックインすると止まります。\n'
            '・いつでもOFFにできます。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('キャンセル'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('同意して送信する'),
            ),
          ],
        ),
      );
      if (agreed != true) return;
    }
    await tracker.setConsent(value);
  }

  Future<void> _resolve(LocationProblem problem) async {
    if (problem == LocationProblem.denied || kIsWeb) {
      await tracker.requestPermission();
    } else {
      await tracker.openSettings(problem);
    }
  }

  String get _status {
    if (!tracker.consented) return 'OFF：現在地は送信しません';
    if (!tracker.hasDisaster) return '対応中の災害がないため、送信していません';
    if (tracker.halted) return 'チェックイン済みなどのため、送信を停止しています';
    return switch (tracker.problem) {
      LocationProblem.denied ||
      LocationProblem.deniedForever => '位置情報が許可されていないため、送信できません',
      LocationProblem.disabled => '端末の位置情報サービスが無効のため、送信できません',
      LocationProblem.timeout ||
      LocationProblem.unavailable => '現在地を取得できませんでした。約2分後に再試行します',
      null when tracker.sendFailed => '送信できませんでした。約2分後に再試行します',
      null when tracker.lastSentAt != null => '約2分おきに送信しています',
      null => '送信の準備をしています…',
    };
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: tracker,
      builder: (context, _) {
        if (!tracker.hasDisaster && !tracker.consented) {
          return const SizedBox.shrink();
        }
        final problem = tracker.halted || !tracker.hasDisaster
            ? null
            : tracker.problem;
        final canResolve =
            problem == LocationProblem.denied ||
            problem == LocationProblem.deniedForever ||
            problem == LocationProblem.disabled;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            SwitchListTile(
              dense: true,
              title: const Text('到着予測のために現在地を送る'),
              subtitle: Text(_status),
              value: tracker.consented,
              onChanged: (value) => _change(context, value),
            ),
            if (canResolve)
              TextButton(
                onPressed: () => _resolve(problem!),
                child: Text(
                  problem == LocationProblem.denied || kIsWeb
                      ? '位置情報を許可する'
                      : '位置情報の設定を開く',
                ),
              ),
          ],
        );
      },
    );
  }
}
