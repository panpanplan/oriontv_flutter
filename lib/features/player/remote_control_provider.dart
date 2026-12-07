import 'dart:async';

import 'package:dpad/dpad.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/router/back_handler.dart';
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
/// - **控制条隐藏时**：左右键快进 / 快退（长按连续），下键 / 确认键呼出控制条；
/// - **控制条显示时**：方向键与确认键全部交给焦点系统，由控制条上的按钮
///   自行响应。否则按键会被本处理器抢走，遥控器永远操作不了按钮
///   （快进、倍速、选集等都按不动）；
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
    // 提交长按期间累积的预览跳转（短按已通过 seek 提交，此处空操作）。
    _player.commitSeek();
  }

  /// 取消全部计时器（控制条自动隐藏 + 连续快进）。
  ///
  /// 供测试在结束时清理挂起的计时器。
  @visibleForTesting
  void cancelTimersForTest() {
    _controlsTimer?.cancel();
    _controlsTimer = null;
    _stopFastForward();
  }

  /// 处理原始键盘事件。
  ///
  /// 返回 true 表示事件已被消费（焦点系统不再处理）。
  bool handleKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      // KeyUpEvent：结束长按
      if (event is KeyUpEvent) {
        _stopFastForward();
      }
      return false;
    }

    final key = event.logicalKey;

    // 选集 / 换源 / 倍速弹窗打开时，按键全部交给弹窗内的焦点按钮。
    final player = ref.read(playerProvider);
    if (player.showEpisodeModal ||
        player.showSourceModal ||
        player.showSpeedModal) {
      return false;
    }

    // 控制条显示时，方向键与确认键都交给焦点系统：
    // 焦点此刻在控制条按钮上，按键必须由按钮响应，不能在这里被抢走。
    if (player.showControls) {
      if (_isNavigationKey(key)) {
        resetControlsTimer();
      }
      return false;
    }

    // 控制条隐藏：下键 / 确认键呼出控制条。
    if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.space ||
        key == LogicalKeyboardKey.numpadEnter) {
      if (event is KeyDownEvent) {
        onDirectionDown();
      }
      return true;
    }

    // 控制条隐藏：左右键快进 / 快退（长按连续）。
    if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight) {
      _handleDirectionKey(key, event is KeyRepeatEvent);
      return true;
    }

    return false;
  }

  /// 是否为方向键或确认键。
  static bool _isNavigationKey(LogicalKeyboardKey key) =>
      key == LogicalKeyboardKey.arrowUp ||
      key == LogicalKeyboardKey.arrowDown ||
      key == LogicalKeyboardKey.arrowLeft ||
      key == LogicalKeyboardKey.arrowRight ||
      key == LogicalKeyboardKey.enter ||
      key == LogicalKeyboardKey.select ||
      key == LogicalKeyboardKey.space ||
      key == LogicalKeyboardKey.numpadEnter;

  /// 处理方向键：短按单次快进，长按连续快进。
  void _handleDirectionKey(LogicalKeyboardKey key, bool isRepeat) {
    final direction = key == LogicalKeyboardKey.arrowLeft ? -1 : 1;

    // 首次按下（非重复事件）：记录起始时间并立即快进一步。
    if (!isRepeat) {
      _stopFastForward();
      _longPressStart = DateTime.now();
      _player.seek(direction * kSeekStep.inMilliseconds);
      return;
    }

    // 重复事件：超过长按阈值后启动连续快进（若尚未启动）。
    final start = _longPressStart;
    if (start == null) return;
    final elapsed = DateTime.now().difference(start);
    if (elapsed >= kLongPressThreshold) {
      _fastForwardTimer ??= Timer.periodic(kFastForwardInterval, (_) {
        // 长按连续：只更新浮层预览，避免每 200ms 真实 seek 导致播放器卡顿；
        // 抬手时由 _stopFastForward → commitSeek 一次性下发。
        _player.seekPreview(direction * kSeekStep.inMilliseconds);
      });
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

  /// 向下键 / 确认键：呼出控制条。
  void onDirectionDown() {
    _stopFastForward();
    _player.setShowControls(true);
    resetControlsTimer();
  }
}

/// 遥控器处理器 Provider。
final remoteControlProvider = NotifierProvider<RemoteControlNotifier, void>(
  RemoteControlNotifier.new,
);

/// 遥控器按键监听包装。
///
/// 用 [Focus] + [onKeyEvent] 捕获按键。监听节点位于控制条的祖先，
/// 按键会先经过焦点树上的控制条按钮，再到这里 —— 因此控制条显示时
/// 按钮能优先响应；隐藏时本节点持有焦点，负责快进与呼出控制条。
class RemoteKeyListener extends ConsumerStatefulWidget {
  const RemoteKeyListener({super.key, required this.child, this.onBack});

  final Widget child;

  /// 返回键回调。为 null 时忽略返回键。
  ///
  /// 返回 true 表示已消费本次返回键；返回 false 表示交回上层
  /// （[BackHandler]）继续处理「返回上一页 / 二次确认退出」。
  final bool Function()? onBack;

  @override
  ConsumerState<RemoteKeyListener> createState() => _RemoteKeyListenerState();
}

class _RemoteKeyListenerState extends ConsumerState<RemoteKeyListener> {
  final FocusNode _node = FocusNode(debugLabel: 'player-remote');

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final showControls = ref.watch(
      playerProvider.select((s) => s.showControls),
    );

    // 控制条收起后把焦点收回本节点：否则焦点会悬空，方向键不再触发快进。
    ref.listen<bool>(playerProvider.select((s) => s.showControls), (
      prev,
      next,
    ) {
      if (!next) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _node.canRequestFocus) _node.requestFocus();
        });
      }
    });

    return Focus(
      focusNode: _node,
      // 控制条显示时把焦点让给控制条按钮，隐藏时自己接管。
      autofocus: true,
      canRequestFocus: !showControls,
      skipTraversal: true,
      onKeyEvent: (node, event) {
        final back = widget.onBack;
        if (back != null && event is KeyDownEvent) {
          if (Dpad.keySetOf(context).isBack(event.logicalKey)) {
            // 回调未消费时交回上层处理（返回上一页 / 二次确认退出）。
            if (back()) return KeyEventResult.handled;
            final fallback = BackHandlerScope.of(context);
            if (fallback != null) {
              fallback();
              return KeyEventResult.handled;
            }
          }
        }

        final notifier = ref.read(remoteControlProvider.notifier);
        final handled = notifier.handleKeyEvent(event);
        return handled ? KeyEventResult.handled : KeyEventResult.ignored;
      },
      child: widget.child,
    );
  }
}
