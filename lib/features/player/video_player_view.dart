import 'dart:async';

import 'package:dpad/dpad.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fvp/fvp.dart';
import 'package:video_player/video_player.dart';

import '../../core/responsive/device_type.dart';
import '../../core/responsive/responsive_config.dart';
import '../../core/theme/app_theme.dart';
import '../tv/tv_focus_widgets.dart';
import 'player_provider.dart';
import 'playback_error_classifier.dart';

/// 视频播放器。
///
/// 对应原 TS 版 `components/LivePlayer.tsx`（149 行）+ `app/play.tsx` 的播放器部分。
///
/// ## 播放器内核
///
/// 原实现用 `expo-av` 的 `<Video>`，底层为 Android ExoPlayer / iOS AVPlayer。
/// Flutter 侧改用 `fvp`（基于 FFmpeg / libmdk），理由：
///
/// - `fvp` 是 `video_player` 的全平台实现，**Windows 与 Linux** 官方
///   `video_player` 并不支持，而本项目需要桌面三端；
/// - fvp 支持硬件解码与 HLS（FFmpeg `hls` demuxer），
///   桌面端不依赖浏览器 `<video>` 的格式支持；
/// - 通过 `fvp.registerWith()` 接管 `video_player` 平台接口，
///   因此 `VideoPlayerController` 的调用方式与官方插件完全一致。
///
/// ## 错误处理
///
/// 原实现靠匹配 Android 异常类名做换源（见 `playback_error_classifier.dart`），
/// 这里改为把异常交给 [PlaybackErrorClassifier] 统一分类。
class VideoPlayerView extends ConsumerStatefulWidget {
  const VideoPlayerView({
    super.key,
    required this.url,
    this.posterUrl,
    this.initialPositionMs = 0,
    this.introEndTimeMs,
    this.playbackRate = 1.0,
    this.useNativeControls = false,
    this.showLoadingIndicator = true,
    this.onStatusChanged,
    this.onError,
    this.onInitialized,
  });

  /// 视频地址。
  final String url;

  /// 海报地址。
  final String? posterUrl;

  /// 起播位置（毫秒）。
  final int initialPositionMs;

  /// 片头结束时间（毫秒）。无续播位置时，起播直接跳到此处自动跳过片头。
  final int? introEndTimeMs;

  /// 播放倍速。
  final double playbackRate;

  /// 是否使用原生控件。非 TV 端为 true（对应原 `useNativeControls: deviceType !== 'tv'`）。
  final bool useNativeControls;

  /// 初始化期间是否显示内置加载圈。
  ///
  /// 外层已有自己的加载浮层时（如直播页 `LivePlayer`）置 false，
  /// 避免两个进度圈叠加。
  final bool showLoadingIndicator;

  /// 播放状态变化回调。
  final void Function(PlaybackStatus status)? onStatusChanged;

  /// 播放错误回调。
  final void Function(PlaybackErrorType type, Object error)? onError;

  /// 初始化完成回调。
  final VoidCallback? onInitialized;

  @override
  VideoPlayerViewState createState() => VideoPlayerViewState();
}

/// 公开的 State 类，供 PlayScreen 通过 GlobalKey 调用
/// [togglePlayPause] / [seekBy] / [seekTo] / [setPlaybackRate]。
class VideoPlayerViewState extends ConsumerState<VideoPlayerView> {
  VideoPlayerController? _controller;
  bool _isInitialized = false;
  bool _hasError = false;
  Object? _lastError;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  @override
  void didUpdateWidget(covariant VideoPlayerView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 切换剧集时重新加载
    if (oldWidget.url != widget.url) {
      _initialize();
    } else if (oldWidget.playbackRate != widget.playbackRate) {
      _controller?.setPlaybackSpeed(widget.playbackRate);
    }
  }

  @override
  void dispose() {
    _controller?.removeListener(_onControllerUpdate);
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _initialize() async {
    final previous = _controller;
    previous?.removeListener(_onControllerUpdate);
    await previous?.dispose();
    _controller = null;
    _isInitialized = false;
    _hasError = false;
    _lastError = null;

    if (widget.url.isEmpty) return;

    final controller = VideoPlayerController.networkUrl(Uri.parse(widget.url));

    controller.addListener(_onControllerUpdate);

    try {
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }

      // 跳转到起播位置：有续播位置则续播，否则若设置了片头结束时间则跳过片头。
      // 对应原 TS 版 useVideoHandlers.onLoad 的 `initialPosition || introEndTime || 0`。
      final jumpPosition = widget.initialPositionMs > 0
          ? widget.initialPositionMs
          : (widget.introEndTimeMs ?? 0);
      if (jumpPosition > 0) {
        await controller.seekTo(Duration(milliseconds: jumpPosition));
      }

      if (widget.playbackRate != 1.0) {
        await controller.setPlaybackSpeed(widget.playbackRate);
      }

      await controller.play();

      setState(() {
        _controller = controller;
        _isInitialized = true;
      });

      widget.onInitialized?.call();
    } catch (error) {
      await controller.dispose();
      if (!mounted) return;

      final type = PlaybackErrorClassifier.classify(error);
      setState(() {
        _hasError = true;
        _lastError = error;
      });
      widget.onError?.call(type, error);
    }
  }

  /// 控制器状态变化回调。
  void _onControllerUpdate() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;

    final value = controller.value;

    // 检测播放错误
    if (value.hasError && !_hasError) {
      final error = value.errorDescription ?? '未知播放错误';
      final type = PlaybackErrorClassifier.classify(error);
      setState(() {
        _hasError = true;
        _lastError = error;
      });
      widget.onError?.call(type, error);
    }

    widget.onStatusChanged?.call(
      PlaybackStatus(
        isLoaded: true,
        isPlaying: value.isPlaying,
        isBuffering: value.isBuffering,
        positionMillis: value.position.inMilliseconds,
        durationMillis: value.duration.inMilliseconds,
      ),
    );
  }

  /// 播放 / 暂停切换。
  Future<void> togglePlayPause() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;

    if (controller.value.isPlaying) {
      await controller.pause();
    } else {
      await controller.play();
    }
  }

  /// 相对跳转（毫秒）。
  Future<void> seekBy(int deltaMs) async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;

    final duration = controller.value.duration;
    final target = controller.value.position + Duration(milliseconds: deltaMs);

    // 钳制到有效范围
    final clamped = target < Duration.zero
        ? Duration.zero
        : (duration > Duration.zero && target > duration ? duration : target);

    await controller.seekTo(clamped);
  }

  /// 跳转到指定位置（毫秒）。
  Future<void> seekTo(int positionMs) async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    await controller.seekTo(Duration(milliseconds: positionMs));
  }

  /// 设置倍速。
  Future<void> setPlaybackRate(double rate) async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    await controller.setPlaybackSpeed(rate);
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;

    if (controller == null || !_isInitialized) {
      return _buildLoadingState();
    }

    if (_hasError) {
      return _buildErrorState();
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        FittedBox(
          fit: BoxFit.contain,
          child: SizedBox(
            width: controller.value.size.width,
            height: controller.value.size.height,
            child: VideoPlayer(controller),
          ),
        ),
        if (widget.useNativeControls)
          VideoProgressIndicator(
            controller,
            allowScrubbing: true,
            padding: EdgeInsets.zero,
          ),
      ],
    );
  }

  Widget _buildLoadingState() {
    return ColoredBox(
      color: Colors.black,
      child: widget.showLoadingIndicator
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            )
          : null,
    );
  }

  Widget _buildErrorState() {
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline,
                size: 48,
                color: AppColors.textSecondary,
              ),
              const SizedBox(height: 12),
              Text(
                '视频播放失败',
                style: TextStyle(
                  color: AppColors.darkText,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '$_lastError',
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 播放器控制条。
///
/// 对应原 TS 版 `components/PlayerControls.tsx`（208 行）。
///
/// 布局参考主流 TV 播放器：上方进度条 + 时间，下方一行带文字标签的按钮。
/// 所有按钮都是 [DpadFocusable]（经 [TvFocusCard]），遥控器可聚焦、可按下；
/// 平板 / 手机上同一套按钮直接点按。
///
/// 按钮尺寸按设备类型缩放：TV 最小 48dp（10 英尺距离），触屏端 44dp 以上。
class PlayerControls extends ConsumerWidget {
  const PlayerControls({
    super.key,
    required this.onTogglePlayPause,
    required this.onSeekBackward,
    required this.onSeekForward,
    this.onSelectEpisode,
    this.onSelectSpeed,
    this.onSelectSource,
    this.onMarkIntroEnd,
    this.onMarkOutroStart,
    this.onPlayNextEpisode,
    this.progress = 0,
    this.durationMs = 0,
    this.positionMs = 0,
    this.introEndTimeMs,
    this.outroStartTimeMs,
    this.playbackRate = 1.0,
    this.hasNextEpisode = false,
    this.isPlaying = true,
    this.isFullscreen = false,
    this.onToggleFullscreen,
  });

  final VoidCallback onTogglePlayPause;
  final VoidCallback onSeekBackward;
  final VoidCallback onSeekForward;

  /// 打开选集弹窗。
  final VoidCallback? onSelectEpisode;

  /// 打开倍速弹窗。
  final VoidCallback? onSelectSpeed;

  /// 打开换源弹窗。
  final VoidCallback? onSelectSource;

  /// 标记片头结束位置。
  final VoidCallback? onMarkIntroEnd;

  /// 标记片尾开始位置。
  final VoidCallback? onMarkOutroStart;

  /// 播放下一集。
  final VoidCallback? onPlayNextEpisode;

  /// 播放进度（0.0 ~ 1.0）。
  final double progress;

  /// 总时长（毫秒）。
  final int durationMs;

  /// 当前播放位置（毫秒）。
  final int positionMs;

  /// 片头结束时间（毫秒）。
  final int? introEndTimeMs;

  /// 片尾开始时间（毫秒，剩余时长）。
  final int? outroStartTimeMs;

  /// 当前倍速。
  final double playbackRate;

  /// 是否还有下一集。
  final bool hasNextEpisode;

  /// 是否正在播放（决定播放 / 暂停图标）。
  final bool isPlaying;

  /// 桌面端窗口是否已全屏（用于切换图标）。
  final bool isFullscreen;

  /// 切换桌面端窗口全屏；为 null 时不显示全屏按钮。
  final VoidCallback? onToggleFullscreen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final deviceType = ref.watch(
      responsiveConfigProvider.select((c) => c.deviceType),
    );
    final isTv = deviceType == DeviceType.tv;
    final isMobile = deviceType == DeviceType.mobile;

    // 按钮尺寸：TV 大、手机小、平板居中。
    final buttonSize = isTv ? 48.0 : (isMobile ? 40.0 : 44.0);
    final iconSize = isTv ? 26.0 : 22.0;
    final fontSize = isTv ? 13.0 : 12.0;
    final spacing = isTv ? 12.0 : 8.0;

    Widget buildButton(_PlayerAction action) {
      return _ControlButton(
        icon: action.icon,
        label: action.label,
        badge: action.badge,
        enabled: action.enabled,
        size: buttonSize,
        iconSize: iconSize,
        fontSize: fontSize,
        autofocus: action.autofocus,
        onPressed: action.onPressed,
      );
    }

    // 第一行：快退 / 播放暂停 / 快进 + 右侧：倍速 / 选集 / 换源 / 下一集。
    final actions = <_PlayerAction>[
      _PlayerAction(
        icon: Icons.replay_10,
        label: '快退 20 秒',
        onPressed: onSeekBackward,
      ),
      _PlayerAction(
        icon: isPlaying ? Icons.pause : Icons.play_arrow,
        label: isPlaying ? '暂停' : '播放',
        autofocus: true,
        onPressed: onTogglePlayPause,
      ),
      _PlayerAction(
        icon: Icons.forward_10,
        label: '快进 20 秒',
        onPressed: onSeekForward,
      ),
      if (onSelectSpeed != null)
        _PlayerAction(
          icon: Icons.speed,
          label: '倍速',
          badge: playbackRate != 1.0 ? _formatRate(playbackRate) : null,
          onPressed: onSelectSpeed!,
        ),
      if (onSelectEpisode != null)
        _PlayerAction(
          icon: Icons.playlist_play,
          label: '选集',
          onPressed: onSelectEpisode!,
        ),
      if (onSelectSource != null)
        _PlayerAction(
          icon: Icons.switch_left,
          label: '换源',
          onPressed: onSelectSource!,
        ),
      if (onPlayNextEpisode != null)
        _PlayerAction(
          icon: Icons.skip_next,
          label: '下一集',
          enabled: hasNextEpisode,
          onPressed: onPlayNextEpisode!,
        ),
      if (onMarkIntroEnd != null)
        _PlayerAction(
          icon: Icons.arrow_downward,
          label: '片头止',
          badge: introEndTimeMs != null
              ? formatDuration(introEndTimeMs!)
              : null,
          onPressed: onMarkIntroEnd!,
        ),
      if (onMarkOutroStart != null)
        _PlayerAction(
          icon: Icons.arrow_upward,
          label: '片尾起',
          badge: outroStartTimeMs != null
              ? formatDuration(outroStartTimeMs!)
              : null,
          onPressed: onMarkOutroStart!,
        ),
      if (onToggleFullscreen != null)
        _PlayerAction(
          icon: isFullscreen ? Icons.fullscreen_exit : Icons.fullscreen,
          label: isFullscreen ? '退出全屏' : '全屏',
          onPressed: onToggleFullscreen!,
        ),
    ];

    return DpadRegion(
      // 每次呼出控制条，焦点都落在「播放 / 暂停」上（标为 entry 的按钮）。
      enter: DpadEnterBehavior.entry,
      // 焦点移出控制条上下边界时停住：防止遥控器误触跳到画面外。
      verticalEdge: DpadEdgeBehavior.stop,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: isTv ? 32 : 16,
          vertical: isTv ? 16 : 12,
        ),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.transparent, Colors.black.withValues(alpha: 0.8)],
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 进度条 + 时间。
            Row(
              children: [
                Expanded(
                  child: _ProgressBar(
                    value: progress.clamp(0.0, 1.0),
                    height: isTv ? 6 : 4,
                  ),
                ),
                SizedBox(width: spacing),
                Text(
                  '${formatDuration(positionMs)} / ${formatDuration(durationMs)}',
                  style: TextStyle(
                    color: AppColors.darkText,
                    fontSize: isTv ? 15 : 12,
                  ),
                ),
              ],
            ),
            SizedBox(height: isTv ? 14 : 10),
            // 按钮行：手机上按钮较多时允许横向滚动。
            if (isMobile)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (var i = 0; i < actions.length; i++) ...[
                      if (i > 0) SizedBox(width: spacing),
                      buildButton(actions[i]),
                    ],
                  ],
                ),
              )
            else
              Wrap(
                spacing: spacing,
                runSpacing: spacing,
                alignment: WrapAlignment.center,
                children: [for (final a in actions) buildButton(a)],
              ),
          ],
        ),
      ),
    );
  }

  static String _formatRate(double rate) {
    if (rate == rate.roundToDouble()) return '${rate.toInt()}x';
    return '${rate}x';
  }

  static String formatDuration(int milliseconds) {
    if (milliseconds <= 0) return '00:00';
    final totalSeconds = milliseconds ~/ 1000;
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;

    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    if (hours > 0) {
      return '$hours:$mm:$ss';
    }
    return '$mm:$ss';
  }
}

/// 快进 / 快退时的进度浮层。
///
/// TV 端遥控器左右键在控制条收起时直接触发快进 / 快退，此时画面上
/// 没有任何进度反馈，用户不知道跳到了哪里。本浮层在跳转期间显示
/// 目标进度、目标时间与跳转幅度，停止操作 1 秒后自动消失
/// （由 `PlayerState.isSeeking` 控制）。
class SeekIndicator extends ConsumerWidget {
  const SeekIndicator({
    super.key,
    required this.seekPosition,
    required this.positionMs,
    required this.durationMs,
    required this.deltaMs,
  });

  /// 目标进度比例（0.0 ~ 1.0）。
  final double seekPosition;

  /// 目标播放位置（毫秒）。
  final int positionMs;

  /// 总时长（毫秒）。
  final int durationMs;

  /// 本次跳转的方向与幅度（毫秒）：正数为快进，负数为快退，0 表示无方向。
  final int deltaMs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final deviceType = ref.watch(
      responsiveConfigProvider.select((c) => c.deviceType),
    );
    final isTv = deviceType == DeviceType.tv;

    final isForward = deltaMs > 0;
    final isBackward = deltaMs < 0;
    final seconds = deltaMs.abs() ~/ 1000;

    final iconSize = isTv ? 28.0 : 22.0;
    final titleSize = isTv ? 20.0 : 16.0;
    final timeSize = isTv ? 18.0 : 14.0;

    return IgnorePointer(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: EdgeInsets.only(
            bottom: isTv ? 96 : 64,
            left: isTv ? 48 : 16,
            right: isTv ? 48 : 16,
          ),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 720),
            padding: EdgeInsets.symmetric(
              horizontal: isTv ? 24 : 16,
              vertical: isTv ? 18 : 12,
            ),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(AppRadius.large),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    if (isForward)
                      Icon(
                        Icons.fast_forward,
                        color: AppColors.primary,
                        size: iconSize,
                      )
                    else if (isBackward)
                      Icon(
                        Icons.fast_rewind,
                        color: AppColors.primary,
                        size: iconSize,
                      ),
                    if (isForward || isBackward) const SizedBox(width: 8),
                    Text(
                      isForward
                          ? '快进 $seconds 秒'
                          : (isBackward ? '快退 $seconds 秒' : '跳转'),
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: titleSize,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${PlayerControls.formatDuration(positionMs)}'
                      ' / ${PlayerControls.formatDuration(durationMs)}',
                      style: TextStyle(
                        color: AppColors.darkText,
                        fontSize: timeSize,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: isTv ? 14 : 10),
                _ProgressBar(
                  value: seekPosition.clamp(0.0, 1.0),
                  height: isTv ? 6 : 4,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 控制条按钮的描述。
class _PlayerAction {
  const _PlayerAction({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.badge,
    this.enabled = true,
    this.autofocus = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final String? badge;
  final bool enabled;
  final bool autofocus;
}

/// 进度条（纯展示；拖动由触屏端的原生进度条负责）。
class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.value, required this.height});

  final double value;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(height / 2),
      child: LinearProgressIndicator(
        value: value,
        minHeight: height,
        backgroundColor: Colors.white24,
        valueColor: const AlwaysStoppedAnimation(AppColors.primary),
      ),
    );
  }
}

/// 控制条按钮：图标 + 文字标签，TV 端可聚焦。
class _ControlButton extends StatelessWidget {
  const _ControlButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.badge,
    this.enabled = true,
    this.autofocus = false,
    this.size = 44,
    this.iconSize = 22,
    this.fontSize = 12,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final String? badge;
  final bool enabled;
  final bool autofocus;

  final double size;
  final double iconSize;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final foreground = enabled ? Colors.white : const Color(0xFF666666);

    return TvFocusCard(
      onSelect: enabled ? onPressed : null,
      autofocus: autofocus,
      entry: autofocus,
      debugLabel: label,
      style: TvFocusStyle(
        scale: 1.08,
        borderColor: AppColors.primary,
        borderWidth: 2,
      ),
      child: Semantics(
        label: label,
        button: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(icon, color: foreground, size: iconSize),
                  if (badge != null)
                    Positioned(
                      right: -14,
                      top: -4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 3,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: Text(
                          badge!,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                label,
                style: TextStyle(color: foreground, fontSize: fontSize),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 注册 fvp 插件。
///
/// 必须在 `runApp` 之前调用，否则 Windows / Linux 会回退到官方
/// `video_player` 实现（而官方并不支持这两个平台）。
///
/// [platforms] 可限制 fvp 生效的平台；不传则全平台生效。
void registerFvp({List<String>? platforms}) {
  if (kIsWeb) return;
  registerWith(
    options: {
      'platforms': ?platforms,
      // 直播流降低延迟；点播保持默认
      'lowLatency': 1,
    },
  );
}
