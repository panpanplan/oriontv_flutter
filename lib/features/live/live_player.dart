import 'dart:async';

import 'package:flutter/material.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../player/playback_error_classifier.dart';
import '../player/player_provider.dart';
import '../player/video_player_view.dart';
import '../tv/tv_focus_widgets.dart';

/// 直播播放器。
///
/// 对应原 TS 版 `components/LivePlayer.tsx`（149 行）。
///
/// 保留原版的三个关键行为：
/// - 15 秒起播超时（超时后提示「加载失败，请重试」）；
/// - 缓冲时显示加载浮层；
/// - 播放成功后顶部显示频道名浮层。
class LivePlayer extends StatefulWidget {
  const LivePlayer({
    super.key,
    required this.streamUrl,
    this.channelTitle,
    this.isFullscreen = false,
    this.onToggleFullscreen,
  });

  /// 直播地址。为 null 时提示「按向下键选择频道」。
  final String? streamUrl;

  /// 频道名浮层文案。
  final String? channelTitle;

  /// 是否处于全屏，决定右上角按钮图标。
  final bool isFullscreen;

  /// 切换全屏的回调。为 null 时不显示全屏按钮（纯播放场景）。
  final VoidCallback? onToggleFullscreen;

  @override
  State<LivePlayer> createState() => _LivePlayerState();
}

class _LivePlayerState extends State<LivePlayer> {
  /// 起播超时（与原版 `PLAYBACK_TIMEOUT` 一致）。
  static const Duration playbackTimeout = Duration(seconds: 15);

  Timer? _timeoutTimer;
  bool _timedOut = false;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    // 直播期间保持屏幕常亮（对应原版 `useKeepAwake()`）。
    WakelockPlus.enable();
    _armTimeout();
  }

  @override
  void didUpdateWidget(covariant LivePlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.streamUrl != widget.streamUrl) {
      _armTimeout();
    }
  }

  @override
  void dispose() {
    WakelockPlus.disable();
    _timeoutTimer?.cancel();
    super.dispose();
  }

  /// 重新计时起播超时。
  void _armTimeout() {
    _timeoutTimer?.cancel();
    final hasUrl = widget.streamUrl != null;
    if (mounted) {
      setState(() {
        _timedOut = false;
        _loading = hasUrl;
      });
    }
    if (!hasUrl) return;

    _timeoutTimer = Timer(playbackTimeout, () {
      if (!mounted) return;
      setState(() {
        _timedOut = true;
        _loading = false;
      });
    });
  }

  /// 播放状态回调。
  void _handleStatus(PlaybackStatus status) {
    if (!mounted) return;

    if (status.isLoaded && status.isPlaying) {
      // 开始播放即视为成功，取消超时。
      _timeoutTimer?.cancel();
    }

    final loading = status.isLoaded ? status.isBuffering : true;
    if (loading != _loading) {
      setState(() => _loading = loading);
    }
  }

  /// 播放错误回调。
  void _handleError(PlaybackErrorType type, Object error) {
    if (!mounted) return;
    _timeoutTimer?.cancel();
    setState(() {
      _timedOut = true;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final url = widget.streamUrl;

    if (url == null) {
      return const _LiveMessage(text: '点击画面或按 ↓ 键选择频道');
    }

    if (_timedOut) {
      return const _LiveMessage(text: '加载失败，点击画面重新选台');
    }

    final title = widget.channelTitle;

    return Stack(
      fit: StackFit.expand,
      children: [
        VideoPlayerView(
          url: url,
          useNativeControls: false,
          // 加载浮层由本组件统一显示，关掉播放器内置加载圈避免双圈。
          showLoadingIndicator: false,
          onStatusChanged: _handleStatus,
          onError: _handleError,
        ),
        if (_loading)
          const _LoadingOverlay(),
        if (title != null && title.isNotEmpty && !_loading && !_timedOut)
          Positioned(
            top: 20,
            left: 20,
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(5),
              ),
              child: Text(
                title,
                style: const TextStyle(color: Colors.white, fontSize: 18),
              ),
            ),
          ),
        if (widget.onToggleFullscreen != null)
          Positioned(
            top: 20,
            right: 20,
            // TvFocusCard：TV 中心键 / 鼠标点击均可触发，且不抢初始焦点。
            child: TvFocusCard(
              onSelect: widget.onToggleFullscreen,
              padding: const EdgeInsets.all(8),
              child: Icon(
                widget.isFullscreen
                    ? Icons.fullscreen_exit
                    : Icons.fullscreen,
                color: Colors.white,
              ),
            ),
          ),
      ],
    );
  }
}

/// 直播页提示文案。
class _LiveMessage extends StatelessWidget {
  const _LiveMessage({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Text(
          text,
          style: const TextStyle(color: Colors.white, fontSize: 16),
        ),
      ),
    );
  }
}

/// 加载浮层。
class _LoadingOverlay extends StatelessWidget {
  const _LoadingOverlay();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black.withValues(alpha: 0.5),
      child: const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: Colors.white),
            SizedBox(height: 10),
            Text(
              '加载中...',
              style: TextStyle(color: Colors.white, fontSize: 16),
            ),
          ],
        ),
      ),
    );
  }
}
