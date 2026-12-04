import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/app_modal.dart';
import '../../../core/widgets/styled_button.dart';
import '../../../data/models/api_models.dart';
import '../../detail/detail_provider.dart';
import '../player_provider.dart';

/// 换源弹窗。
///
/// 对应原 TS 版 `components/SourceSelectionModal.tsx`（97 行）。
class SourceSelectionModal extends ConsumerWidget {
  const SourceSelectionModal({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = ref.watch(playerProvider);
    final detail = ref.watch(detailProvider);

    return AppSidePanel(
      visible: player.showSourceModal,
      title: '选择播放源',
      onClose: () =>
          ref.read(playerProvider.notifier).setShowSourceModal(false),
      child: GridView.count(
        crossAxisCount: 3,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 2.6,
        children: [
          for (final item in detail.searchResults)
            StyledButton(
              text: item.sourceName,
              isSelected: detail.detail?.source == item.source,
              autofocus: detail.detail?.source == item.source,
              textStyle: const TextStyle(fontSize: 14),
              onPressed: () => _selectSource(ref, item),
            ),
        ],
      ),
    );
  }

  /// 切换播放源，并保留当前播放进度。
  Future<void> _selectSource(WidgetRef ref, SearchResult item) async {
    final detailState = ref.read(detailProvider);
    final playerState = ref.read(playerProvider);

    if (detailState.detail?.source != item.source) {
      await ref.read(detailProvider.notifier).setDetail(item);

      // 换源后重新加载，保留当前播放位置。
      final position = playerState.status.isLoaded
          ? playerState.status.positionMillis
          : null;

      await ref
          .read(playerProvider.notifier)
          .loadVideo(
            source: item.source,
            id: item.id.toString(),
            episodeIndex: playerState.currentEpisodeIndex,
            title: item.title,
            position: position,
          );
    }

    ref.read(playerProvider.notifier).setShowSourceModal(false);
  }
}
