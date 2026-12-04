import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/app_modal.dart';
import '../../../core/widgets/styled_button.dart';
import '../player_provider.dart';

/// 选集弹窗。
///
/// 对应原 TS 版 `components/EpisodeSelectionModal.tsx`（118 行）。
class EpisodeSelectionModal extends ConsumerStatefulWidget {
  const EpisodeSelectionModal({super.key});

  @override
  ConsumerState<EpisodeSelectionModal> createState() =>
      _EpisodeSelectionModalState();
}

class _EpisodeSelectionModalState extends ConsumerState<EpisodeSelectionModal> {
  /// 每组的剧集数量。
  static const int episodeGroupSize = 30;

  /// 当前选中的分组下标。
  int _selectedGroup = 0;

  @override
  Widget build(BuildContext context) {
    final player = ref.watch(playerProvider);
    final episodes = player.episodes;

    // 首次构建时定位到当前播放集所在分组。
    if (_selectedGroup == 0 && player.currentEpisodeIndex > 0) {
      _selectedGroup = player.currentEpisodeIndex ~/ episodeGroupSize;
    }

    final groupCount = (episodes.length / episodeGroupSize).ceil();
    final start = _selectedGroup * episodeGroupSize;
    final end = (start + episodeGroupSize).clamp(0, episodes.length);

    return AppSidePanel(
      visible: player.showEpisodeModal,
      title: '选择剧集',
      onClose: () =>
          ref.read(playerProvider.notifier).setShowEpisodeModal(false),
      child: Column(
        children: [
          if (episodes.length > episodeGroupSize)
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (
                    var groupIndex = 0;
                    groupIndex < groupCount;
                    groupIndex++
                  )
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 4,
                      ),
                      child: StyledButton(
                        text:
                            '${groupIndex * episodeGroupSize + 1}-${((groupIndex + 1) * episodeGroupSize).clamp(0, episodes.length)}',
                        isSelected: _selectedGroup == groupIndex,
                        textStyle: const TextStyle(fontSize: 12),
                        onPressed: () =>
                            setState(() => _selectedGroup = groupIndex),
                      ),
                    ),
                ],
              ),
            ),
          Expanded(
            child: GridView.count(
              crossAxisCount: 5,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 2.2,
              children: [
                for (var index = start; index < end; index++)
                  StyledButton(
                    text: episodes[index].title.isEmpty
                        ? '第 ${index + 1} 集'
                        : episodes[index].title,
                    isSelected: player.currentEpisodeIndex == index,
                    autofocus: player.currentEpisodeIndex == index,
                    textStyle: const TextStyle(fontSize: 14),
                    onPressed: () => _selectEpisode(index),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 切换到指定集并关闭弹窗。
  void _selectEpisode(int index) {
    ref.read(playerProvider.notifier).playEpisode(index);
    ref.read(playerProvider.notifier).setShowEpisodeModal(false);
  }
}
