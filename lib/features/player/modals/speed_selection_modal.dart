import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/app_modal.dart';
import '../../../core/widgets/styled_button.dart';
import '../player_provider.dart';

/// 倍速选项。
class SpeedOption {
  const SpeedOption(this.rate, this.label);

  final double rate;
  final String label;
}

/// 倍速候选列表。
///
/// 对应原 TS 版 `SpeedSelectionModal.tsx:13-21` 的 `SPEED_OPTIONS`。
const List<SpeedOption> kSpeedOptions = [
  SpeedOption(0.5, '0.5x'),
  SpeedOption(0.75, '0.75x'),
  SpeedOption(1.0, '1x'),
  SpeedOption(1.25, '1.25x'),
  SpeedOption(1.5, '1.5x'),
  SpeedOption(1.75, '1.75x'),
  SpeedOption(2.0, '2x'),
];

/// 倍速选择弹窗。
///
/// 对应原 TS 版 `components/SpeedSelectionModal.tsx`（92 行）。
class SpeedSelectionModal extends ConsumerWidget {
  const SpeedSelectionModal({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = ref.watch(playerProvider);

    return AppSidePanel(
      visible: player.showSpeedModal,
      title: '播放速度',
      width: 500,
      onClose: () => ref.read(playerProvider.notifier).setShowSpeedModal(false),
      child: GridView.count(
        crossAxisCount: 3,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 2.4,
        children: [
          for (final option in kSpeedOptions)
            StyledButton(
              text: option.label,
              isSelected: player.playbackRate == option.rate,
              autofocus: player.playbackRate == option.rate,
              textStyle: const TextStyle(fontSize: 16),
              onPressed: () => _selectSpeed(ref, option.rate),
            ),
        ],
      ),
    );
  }

  /// 应用倍速并关闭弹窗。
  void _selectSpeed(WidgetRef ref, double rate) {
    ref.read(playerProvider.notifier).setPlaybackRate(rate);
    ref.read(playerProvider.notifier).setShowSpeedModal(false);
  }
}
