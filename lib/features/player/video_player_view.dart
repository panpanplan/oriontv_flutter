import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fvp/fvp.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:video_player/video_player.dart';

import '../../core/theme/app_theme.dart';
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
/// 进度条与快进 / 快退 / 播放暂停是基础控件；
/// 选集 / 倍速 / 换源 / 片头片尾等媒体按钮在原版位于同一控制条内，
/// 这里通过可选回调挂载，缺省时不显示。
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

  /// 桌面端窗口是否已全屏（用于切换图标）。
  final bool isFullscreen;

  /// 切换桌面端窗口全屏；为 null 时不显示全屏按钮。
  final VoidCallback? onToggleFullscreen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.black.withValues(alpha: 0.75)],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              _ControlButton(
                icon: Icons.replay_10,
                onPressed: onSeekBackward,
                semanticLabel: '快退',
              ),
              const SizedBox(width: 16),
              _ControlButton(
                icon: Icons.play_arrow,
                onPressed: onTogglePlayPause,
                semanticLabel: '播放',
              ),
              const SizedBox(width: 16),
              _ControlButton(
                icon: Icons.forward_10,
                onPressed: onSeekForward,
                semanticLabel: '快进',
              ),
              const SizedBox(width: 24),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: progress.clamp(0.0, 1.0),
                    minHeight: 4,
                    backgroundColor: Colors.white24,
                    valueColor: const AlwaysStoppedAnimation(AppColors.primary),
                  ),
                ),
              ),
              const SizedBox(width: 24),
              Text(
                '${_formatDuration(positionMs)} / ${_formatDuration(durationMs)}',
                style: const TextStyle(color: AppColors.darkText, fontSize: 13),
              ),
              if (onToggleFullscreen != null) ...[
                const SizedBox(width: 12),
                _ControlButton(
                  icon: isFullscreen ? Icons.fullscreen_exit : Icons.fullscreen,
                  onPressed: onToggleFullscreen!,
                  semanticLabel: isFullscreen ? '退出全屏' : '全屏',
                ),
              ],
            ],
          ),
          if (hasMediaButtons) ...[
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (onMarkIntroEnd != null)
                  _MediaButton(
                    icon: LucideIcons.arrowDownToDot,
                    semanticLabel: '标记片头结束',
                    timeLabel: introEndTimeMs != null
                        ? _formatDuration(introEndTimeMs!)
                        : null,
                    onPressed: onMarkIntroEnd!,
                  ),
                if (onPlayNextEpisode != null)
                  _MediaButton(
                    icon: LucideIcons.skipForward,
                    semanticLabel: '下一集',
                    enabled: hasNextEpisode,
                    onPressed: hasNextEpisode ? onPlayNextEpisode! : null,
                  ),
                if (onMarkOutroStart != null)
                  _MediaButton(
                    icon: LucideIcons.arrowUpFromDot,
                    semanticLabel: '标记片尾开始',
                    timeLabel: outroStartTimeMs != null
                        ? _formatDuration(outroStartTimeMs!)
                        : null,
                    onPressed: onMarkOutroStart!,
                  ),
                if (onSelectEpisode != null)
                  _MediaButton(
                    icon: LucideIcons.list,
                    semanticLabel: '选择剧集',
                    onPressed: onSelectEpisode!,
                  ),
                if (onSelectSpeed != null)
                  _MediaButton(
                    icon: LucideIcons.gauge,
                    semanticLabel: '播放速度',
                    timeLabel: playbackRate != 1.0 ? '${playbackRate}x' : null,
                    onPressed: onSelectSpeed!,
                  ),
                if (onSelectSource != null)
                  _MediaButton(
                    icon: LucideIcons.tv,
                    semanticLabel: '选择播放源',
                    onPressed: onSelectSource!,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// 是否存在媒体按钮。
  bool get hasMediaButtons =>
      onSelectEpisode != null ||
      onSelectSpeed != null ||
      onSelectSource != null ||
      onMarkIntroEnd != null ||
      onMarkOutroStart != null ||
      onPlayNextEpisode != null;

  static String _formatDuration(int milliseconds) {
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

/// 控制条媒体按钮。
///
/// 对应原 TS 版 `components/MediaButton.tsx`（37 行）。
class _MediaButton extends StatelessWidget {
  const _MediaButton({
    required this.icon,
    required this.semanticLabel,
    required this.onPressed,
    this.timeLabel,
    this.enabled = true,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback? onPressed;

  /// 右上角的小标签（如倍速、时间）。
  final String? timeLabel;

  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticLabel,
      button: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            IconButton(
              onPressed: onPressed,
              icon: Icon(
                icon,
                color: enabled ? Colors.white : const Color(0xFF666666),
                size: 24,
              ),
              tooltip: semanticLabel,
            ),
            if (timeLabel != null)
              Positioned(
                top: 2,
                right: -2,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Text(
                    timeLabel!,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 控制条按钮。
class _ControlButton extends StatelessWidget {
  const _ControlButton({
    required this.icon,
    required this.onPressed,
    required this.semanticLabel,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticLabel,
      button: true,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(AppRadius.medium),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(icon, color: Colors.white, size: 28),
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
