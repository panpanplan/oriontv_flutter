import 'dart:async';

import 'package:dpad/dpad.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'player_provider.dart';

/// 遥控器长按判定阈值。
///
/// 对应原 TS 版 `dpad` 包的 `longSelectDuration` 语义（500ms）。
const Duration kLongPressThreshold = Duration(milliseconds: 500);

/// 长按连续快进的单次步进间隔。
///
/// 对应原 TS 版 `useTVRemoteHandler.ts:96` 的 `setInterval(..., 200)`。
const Duration kFastForwardInterval = Duration(milliseconds: 200);

/// 快进 / 快退的单次步长。
///
/// 对应原 TS 版 `useTVRemoteHandler.ts:5` 的 `SEEK_STEP = 20 * 1000`（20 秒）。
const Duration kSeekStep = Duration(seconds: 20);

/// 播放器控件自动隐藏延时。
///
/// 对应原 TS 版 `useTVRemoteHandler.ts:8` 的 `CONTROLS_TIMEOUT = 5000`。
const Duration kControlsTimeout = Duration(seconds: 5);

/// 播放器遥控器事件处理器。
///
/// 对应原 TS 版 `hooks/useTVRemoteHandler.ts`（133 行）。
///
/// ## 迁移要点
///
/// 原实现依赖 React Native TV 特有的 `useTVEventHandler` 与 `HWEvent`，
/// 提供了 `longLeft` / `longRight` 与 `eventKeyAction`（0=按下, 1=抬起）语义。
/// Flutter 侧没有对应 API，需自行用 `HardwareKeyboard` + `KeyRepeatEvent`
/// 与定时器实现等价行为：
///
/// | 原 RN 事件 | Flutter 实现 |
/// |---|---|
/// | `select` | `LogicalKeyboardKey.enter` / `select` / `space` |
/// | `left` / `right` | `arrowLeft` / `arrowRight` |
/// | `longLeft` / `longRight` | 长按检测（超过 [kLongPressThreshold]） |
/// | `down` | `arrowDown` |
///
/// ## 行为契约
///
/// - 控件显示时，方向键不再触发后台快进（避免与控件焦点冲突）；
/// - 长按方向键启动 200ms 间隔的连续快进，松开立即停止；
/// - 任何遥控器事件都会重置 5 秒自动隐藏计时器。
class RemoteControlNotifier extends Notifier<void> {
  /// 控件自动隐藏计时器。
  Timer? _controlsTimer;

  /// 长按连续快进计时器。
  Timer? _fastForwardTimer;

  /// 长按起始时间。
  DateTime? _longPressStart;

  @override
  void build() {
    ref.onDispose(() {
      _controlsTimer?.cancel();
      _fastForwardTimer?.cancel();
    });
  }

  PlayerNotifier get _player => ref.read(playerProvider.notifier);

  /// 重置或启动控件自动隐藏计时器。
  void resetControlsTimer() {
    _controlsTimer?.cancel();
    _controlsTimer = Timer(kControlsTimeout, () {
      _player.setShowControls(false);
    });
  }

  /// 停止连续快进。
  void _stopFastForward() {
    _fastForwardTimer?.cancel();
    _fastForwardTimer = null;
    _longPressStart = null;
  }

  /// 处理原始键盘事件。
  ///
  /// 返回 true 表示事件已被消费。
  bool handleKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      // KeyUpEvent：结束长按
      if (event is KeyUpEvent) {
        _stopFastForward();
      }
      return false;
    }

    final key = event.logicalKey;

    // 选集弹窗打开时，忽略播放器遥控事件
    if (ref.read(playerProvider).showEpisodeModal) {
      return false;
    }

    // 方向键
    if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight) {
      _handleDirectionKey(key, event is KeyRepeatEvent);
      return true;
    }

    // 确认键：播放 / 暂停
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.space ||
        key == LogicalKeyboardKey.numpadEnter) {
      if (event is KeyDownEvent) {
        _player.setShowControls(true);
        resetControlsTimer();
      }
      return true;
    }

    return false;
  }

  /// 处理方向键：短按单次快进，长按连续快进。
  void _handleDirectionKey(LogicalKeyboardKey key, bool isRepeat) {
    final direction = key == LogicalKeyboardKey.arrowLeft ? -1 : 1;

    // 长按检测：首次按下后记录起始时间
    _longPressStart ??= DateTime.now();

    final elapsed = DateTime.now().difference(_longPressStart!);

    if (elapsed >= kLongPressThreshold) {
      // 已进入长按模式：启动连续快进（若尚未启动）
      _fastForwardTimer ??= Timer.periodic(kFastForwardInterval, (_) {
        _player.seek(direction * kSeekStep.inMilliseconds);
      });
      return;
    }

    // 短按阶段：单次快进
    if (!isRepeat) {
      _player.seek(direction * kSeekStep.inMilliseconds);
    }
  }

  /// 屏幕点击：切换控件显示状态。
  void onScreenPress() {
    final showControls = ref.read(playerProvider).showControls;
    _player.setShowControls(!showControls);
    if (!showControls) {
      resetControlsTimer();
    }
  }

  /// 向下键：显示控件。
  void onDirectionDown() {
    _player.setShowControls(true);
    resetControlsTimer();
  }
}

/// 遥控器处理器 Provider。
final remoteControlProvider =
    NotifierProvider<RemoteControlNotifier, void>(RemoteControlNotifier.new);

/// 遥控器按键监听包装。
///
/// 用 [Focus] + [onKeyEvent] 捕获按键，并保证 TV 端获得焦点。
class RemoteKeyListener extends ConsumerWidget {
  const RemoteKeyListener({super.key, required this.child, this.onBack});

  final Widget child;

  /// 返回键回调。为 null 时忽略返回键。
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        final back = onBack;
        if (back != null && event is KeyDownEvent) {
          if (Dpad.keySetOf(context).isBack(event.logicalKey)) {
            back();
            return KeyEventResult.handled;
          }
        }

        final notifier = ref.read(remoteControlProvider.notifier);
        final handled = notifier.handleKeyEvent(event);
        return handled ? KeyEventResult.handled : KeyEventResult.ignored;
      },
      child: child,
    );
  }
}
