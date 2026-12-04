import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_theme.dart';
import '../player/player_provider.dart';
import '../player/remote_control_provider.dart';
import '../player/video_player_view.dart';
import 'modals/episode_selection_modal.dart';
import 'modals/source_selection_modal.dart';
import 'modals/speed_selection_modal.dart';

/// 播放页。
///
/// 对应原 TS 版 `app/play.tsx`（252 行）。
class PlayScreen extends ConsumerStatefulWidget {
  const PlayScreen({
    super.key,
    required this.source,
    required this.id,
    required this.episodeIndex,
    required this.title,
    this.position,
  });

  final String source;
  final String id;
  final int episodeIndex;
  final String title;
  final int? position;

  @override
  ConsumerState<PlayScreen> createState() => _PlayScreenState();
}

class _PlayScreenState extends ConsumerState<PlayScreen> {
  final GlobalKey<VideoPlayerViewState> _playerKey =
      GlobalKey<VideoPlayerViewState>();

  @override
  void initState() {
    super.initState();
    // 播放期间保持屏幕常亮（对应原版 `useKeepAwake()`）。
    WakelockPlus.enable();

    // 把控制器操作回调注册到 playerProvider，使 D-pad 遥控与控制条按钮
    // 的 seek / 播放暂停 / 倍速指令能真正作用于 VideoPlayerController。
    _registerPlayerHandlers();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(playerProvider.notifier).loadVideo(
            source: widget.source,
            id: widget.id,
            title: widget.title,
            episodeIndex: widget.episodeIndex,
            position: widget.position,
          );
    });
  }

  void _registerPlayerHandlers() {
    final notifier = ref.read(playerProvider.notifier);
    notifier.seekToHandler =
        (positionMs) => _playerKey.currentState?.seekTo(positionMs);
    notifier.togglePlayPauseHandler =
        () => _playerKey.currentState?.togglePlayPause();
    notifier.setRateHandler =
        (rate) => _playerKey.currentState?.setPlaybackRate(rate);
  }

  @override
  void dispose() {
    WakelockPlus.disable();
    // 先注销控制器回调，避免离开后定时器 / 异步回调触碰已释放的控制器；
    // 再重置播放器状态（对应原版 `reset()`）。
    ref.read(playerProvider.notifier)
      ..clearHandlers()
      ..reset();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final playerState = ref.watch(playerProvider);
    final episode = playerState.currentEpisode;

    return Scaffold(
      backgroundColor: Colors.black,
      body: RemoteKeyListener(
        onBack: () => _handleBack(playerState),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (episode != null)
              VideoPlayerView(
                key: _playerKey,
                url: episode.url,
                initialPositionMs: playerState.initialPosition,
                introEndTimeMs: playerState.introEndTime,
                playbackRate: playerState.playbackRate,
                onStatusChanged: (status) {
                  ref.read(playerProvider.notifier).handlePlaybackStatusUpdate(
                        status,
                      );
                },
                onError: (type, error) async {
                  // 换源容错：播放失败时自动切换到其他可用源
                  final switched = await ref
                      .read(playerProvider.notifier)
                      .handleVideoError(type, episode.url);

                  if (!switched && mounted) {
                    _showErrorDialog(type);
                  }
                },
              )
            else if (playerState.isLoading)
              const Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              )
            else
              const Center(
                child: Text(
                  '未找到可播放内容',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
              ),

            // 顶部信息栏
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: _TopBar(
                title: widget.title,
                episodeIndex: playerState.currentEpisodeIndex,
                totalEpisodes: playerState.episodes.length,
              ),
            ),

            // 控制条
            if (playerState.showControls)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: PlayerControls(
                  progress: playerState.progressPosition,
                  durationMs: playerState.status.durationMillis,
                  positionMs: playerState.status.positionMillis,
                  introEndTimeMs: playerState.introEndTime,
                  outroStartTimeMs: playerState.outroStartTime,
                  playbackRate: playerState.playbackRate,
                  hasNextEpisode: playerState.currentEpisodeIndex <
                      playerState.episodes.length - 1,
                  onTogglePlayPause: () =>
                      ref.read(playerProvider.notifier).togglePlayPause(),
                  onSeekBackward: () => ref
                      .read(playerProvider.notifier)
                      .seek(-20000),
                  onSeekForward: () =>
                      ref.read(playerProvider.notifier).seek(20000),
                  onMarkIntroEnd: () =>
                      ref.read(playerProvider.notifier).setIntroEndTime(),
                  onMarkOutroStart: () =>
                      ref.read(playerProvider.notifier).setOutroStartTime(),
                  onPlayNextEpisode: () => ref
                      .read(playerProvider.notifier)
                      .playEpisode(playerState.currentEpisodeIndex + 1),
                  onSelectEpisode: () => ref
                      .read(playerProvider.notifier)
                      .setShowEpisodeModal(true),
                  onSelectSpeed: () =>
                      ref.read(playerProvider.notifier).setShowSpeedModal(true),
                  onSelectSource: () => ref
                      .read(playerProvider.notifier)
                      .setShowSourceModal(true),
                ),
              ),

            // 选集 / 换源 / 倍速弹窗
            const EpisodeSelectionModal(),
            const SourceSelectionModal(),
            const SpeedSelectionModal(),
          ],
        ),
      ),
    );
  }

  /// 返回键：先收起控制条，再退出播放页。
  ///
  /// 对应原 TS 版 `app/play.tsx:118-127` 的返回键处理。
  void _handleBack(PlayerState playerState) {
    if (playerState.showControls) {
      ref.read(playerProvider.notifier).setShowControls(false);
      return;
    }
    AppNav.back(context);
  }

  void _showErrorDialog(Object type) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('播放失败'),
        content: const Text('所有播放源都不可用，请稍后重试'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('确定'),
          ),
        ],
      ),
    );
  }
}

/// 顶部信息栏。
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.title,
    required this.episodeIndex,
    required this.totalEpisodes,
  });

  final String title;
  final int episodeIndex;
  final int totalEpisodes;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.black.withValues(alpha: 0.7),
            Colors.transparent,
          ],
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (totalEpisodes > 0)
            Text(
              '第 ${episodeIndex + 1} / $totalEpisodes 集',
              style: const TextStyle(color: Colors.white70, fontSize: 14),
            ),
        ],
      ),
    );
  }
}
