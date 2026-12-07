import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:window_manager/window_manager.dart';

import '../../core/responsive/platform_capabilities.dart';
import '../../core/router/app_router.dart';
import '../../core/router/back_handler.dart';
import '../../core/theme/app_theme.dart';
import '../tv/app_dialog.dart';
import '../tv/app_error_state.dart';
import '../tv/tv_focus_widgets.dart';
import 'player_provider.dart';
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

  /// 桌面端窗口是否处于全屏状态（控制按钮图标切换用）。
  bool _isFullscreen = false;

  @override
  void initState() {
    super.initState();
    // 播放期间保持屏幕常亮（对应原版 `useKeepAwake()`）。
    WakelockPlus.enable();

    // 把控制器操作回调注册到 playerProvider，使 D-pad 遥控与控制条按钮
    // 的 seek / 播放暂停 / 倍速指令能真正作用于 VideoPlayerController。
    _registerPlayerHandlers();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref
          .read(playerProvider.notifier)
          .loadVideo(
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
    notifier.seekToHandler = (positionMs) =>
        _playerKey.currentState?.seekTo(positionMs);
    notifier.togglePlayPauseHandler = () =>
        _playerKey.currentState?.togglePlayPause();
    notifier.setRateHandler = (rate) =>
        _playerKey.currentState?.setPlaybackRate(rate);
  }

  @override
  void dispose() {
    WakelockPlus.disable();
    // 退出播放页时恢复：窗口非全屏、手机恢复竖屏，避免影响其它页面。
    if (_isFullscreen) {
      if (isDesktopPlatform) {
        windowManager.setFullScreen(false);
      }
      if (_needsOrientationLock) {
        SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
      }
    }
    // 先注销控制器回调，避免离开后定时器 / 异步回调触碰已释放的控制器；
    // 再重置播放器状态（对应原版 `reset()`）。
    ref.read(playerProvider.notifier)
      ..clearHandlers()
      ..reset();
    super.dispose();
  }

  /// 是否需要方向锁定（仅 Android / iOS 真机，不含 Web 与桌面）。
  bool get _needsOrientationLock =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// 切换全屏：桌面端切换窗口全屏，手机端切换横屏。
  Future<void> _toggleFullscreen() async {
    final next = !_isFullscreen;
    if (isDesktopPlatform) {
      await windowManager.setFullScreen(next);
    }
    if (_needsOrientationLock) {
      await SystemChrome.setPreferredOrientations(
        next
            ? [
                DeviceOrientation.landscapeLeft,
                DeviceOrientation.landscapeRight,
              ]
            : [DeviceOrientation.portraitUp],
      );
    }
    if (mounted) {
      setState(() => _isFullscreen = next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final playerState = ref.watch(playerProvider);
    final episode = playerState.currentEpisode;

    return Scaffold(
      backgroundColor: Colors.black,
      // 拦截系统返回键（Android TV 遥控器返回键走 popRoute 通道，
      // 不经过按键事件分发，直接弹栈会把应用退掉）。
      // 播放页的返回语义是「先收控制条 → 再返回上一页」。
      body: BackHandler(
        onBack: () => _handleBack(playerState),
        child: MouseRegion(
          // 桌面端：鼠标移动时重置自动隐藏计时器，避免操作途中控制条消失
          onHover: (_) =>
              ref.read(remoteControlProvider.notifier).resetControlsTimer(),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            // 点击屏幕切换控制条显示（对应原版 onScreenPress）。
            // 控制条按钮在更上层，点击按钮时手势竞技场由按钮胜出，
            // 不会误触发此处的屏幕点击。
            onTap: () =>
                ref.read(remoteControlProvider.notifier).onScreenPress(),
            child: RemoteKeyListener(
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
                        ref
                            .read(playerProvider.notifier)
                            .handlePlaybackStatusUpdate(status);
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
                      child: CircularProgressIndicator(
                        color: AppColors.primary,
                      ),
                    )
                  else
                    AppErrorState(
                      message: '未找到可播放内容',
                      retryLabel: '返回',
                      onRetry: () => AppNav.back(context),
                    ),

                  // 快进 / 快退浮层：遥控器左右键跳转时显示进度条，
                  // 避免控制条收起时用户在画面上看不到任何跳转反馈。
                  // 控制条已显示时由控制条自身的进度条反映目标位置，不再叠加浮层。
                  if (playerState.isSeeking && !playerState.showControls)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: SeekIndicator(
                        seekPosition: playerState.seekPosition,
                        positionMs: playerState.seekTargetMs ?? 0,
                        durationMs: playerState.status.durationMillis,
                        deltaMs: playerState.seekDeltaMs,
                      ),
                    ),

                  // 顶部信息栏（含返回按钮），与底部控制条同步显隐
                  if (playerState.showControls)
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: _TopBar(
                        title: widget.title,
                        episodeIndex: playerState.currentEpisodeIndex,
                        totalEpisodes: playerState.episodes.length,
                        // 返回按钮直接退出播放页（不走键盘返回键的「先收起控制条」逻辑）
                        onBack: () => AppNav.back(context),
                      ),
                    ),

                  // 控制条
                  if (playerState.showControls)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: PlayerControls(
                        // 跳转中用目标位置渲染进度，避免播放器位置回报滞后
                        // 导致进度条看起来没动。
                        progress: playerState.isSeeking
                            ? playerState.seekPosition
                            : playerState.progressPosition,
                        durationMs: playerState.status.durationMillis,
                        positionMs: playerState.isSeeking
                            ? (playerState.seekTargetMs ??
                                  playerState.status.positionMillis)
                            : playerState.status.positionMillis,
                        introEndTimeMs: playerState.introEndTime,
                        outroStartTimeMs: playerState.outroStartTime,
                        playbackRate: playerState.playbackRate,
                        hasNextEpisode:
                            playerState.currentEpisodeIndex <
                            playerState.episodes.length - 1,
                        isPlaying: playerState.status.isPlaying,
                        onTogglePlayPause: () =>
                            ref.read(playerProvider.notifier).togglePlayPause(),
                        onSeekBackward: () =>
                            ref.read(playerProvider.notifier).seek(-20000),
                        onSeekForward: () =>
                            ref.read(playerProvider.notifier).seek(20000),
                        onMarkIntroEnd: () =>
                            ref.read(playerProvider.notifier).setIntroEndTime(),
                        onMarkOutroStart: () => ref
                            .read(playerProvider.notifier)
                            .setOutroStartTime(),
                        onPlayNextEpisode: () => ref
                            .read(playerProvider.notifier)
                            .playEpisode(playerState.currentEpisodeIndex + 1),
                        onSelectEpisode: () => ref
                            .read(playerProvider.notifier)
                            .setShowEpisodeModal(true),
                        onSelectSpeed: () => ref
                            .read(playerProvider.notifier)
                            .setShowSpeedModal(true),
                        onSelectSource: () => ref
                            .read(playerProvider.notifier)
                            .setShowSourceModal(true),
                        isFullscreen: _isFullscreen,
                        onToggleFullscreen: _toggleFullscreen,
                      ),
                    ),

                  // 选集 / 换源 / 倍速弹窗
                  const EpisodeSelectionModal(),
                  const SourceSelectionModal(),
                  const SpeedSelectionModal(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 返回键：先收起控制条，再返回上一页。
  ///
  /// 对应原 TS 版 `app/play.tsx:118-127` 的返回键处理。
  ///
  /// 返回 true 表示本次返回键已被消费（控制条已收起）；
  /// 返回 false 表示交回 [BackHandler] 处理「返回上一页 / 退出应用」。
  bool _handleBack(PlayerState playerState) {
    if (playerState.showControls) {
      ref.read(playerProvider.notifier).setShowControls(false);
      return true;
    }
    return false;
  }

  void _showErrorDialog(Object type) {
    showAppDialog<void>(
      context,
      builder: (context) => AppDialog(
        title: const Text('播放失败'),
        content: const Text('所有播放源都不可用，请稍后重试'),
        actions: [
          AppDialogAction(
            label: '确定',
            isDefault: true,
            onPressed: () => Navigator.of(context).pop(),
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
    required this.onBack,
  });

  final String title;
  final int episodeIndex;
  final int totalEpisodes;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black.withValues(alpha: 0.7), Colors.transparent],
        ),
      ),
      child: Row(
        children: [
          // 返回按钮也要可聚焦：TV 端遥控器才能按到它。
          TvFocusCard(
            onSelect: onBack,
            style: const TvFocusStyle(scale: 1.1),
            child: Semantics(
              label: '返回',
              button: true,
              child: const Padding(
                padding: EdgeInsets.all(8),
                child: Icon(Icons.arrow_back, color: Colors.white, size: 24),
              ),
            ),
          ),
          const SizedBox(width: 4),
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
