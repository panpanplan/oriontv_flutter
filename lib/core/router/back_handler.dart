import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../widgets/app_toast.dart';

/// 「再按一次退出应用」的提示文案。
const String kExitConfirmMessage = '再按一次退出应用';

/// 二次确认退出的等待时长。
///
/// 超过此时长未再次按下返回键，则视为用户放弃退出。
const Duration kExitConfirmTimeout = Duration(seconds: 2);

/// 同一次物理返回键的重复回调合并窗口。
///
/// Android 上返回键可能同时到达「按键事件回退」和
/// `popRoute → PopScope` 两条通道，两条最终都会调用 [BackHandler] 的处理函数。
/// 若不去重，播放页控制条收起后一次返回会连退两层路由。
const Duration kBackEventCoalesceWindow = Duration(milliseconds: 150);

/// 最近一次返回键被处理的时间。
///
/// 必须是全局状态：第一条通道 pop 掉当前页面后，第二条通道会落到
/// 新暴露页面的 [BackHandler] 上，按页面实例去重无法拦住它。
DateTime? _lastBackHandledAt;

/// 返回键合并窗口使用的时钟；测试环境可替换为假时钟。
@visibleForTesting
DateTime Function() backEventClock = DateTime.now;

/// 本次回调是否属于同一次物理按键的重复通道。
bool _isDuplicateBackEvent() {
  final now = backEventClock();
  final last = _lastBackHandledAt;
  _lastBackHandledAt = now;
  return last != null && now.difference(last) < kBackEventCoalesceWindow;
}

/// 仅供测试：重置跨页面共享的合并状态。
@visibleForTesting
void resetBackEventCoalescingForTest() => _lastBackHandledAt = null;

/// 返回键处理器。
///
/// ## 为什么需要它
///
/// Android TV / Android 平板的**系统返回键**（遥控器返回键、手势返回）
/// 并不走 Flutter 的按键事件分发，而是通过 `SystemNavigator.popRoute`
/// 通道直接通知框架，随后由 `Navigator.maybePop()` 弹出当前路由。
///
/// 这带来两个问题：
///
/// 1. **播放页直接退出应用**：`maybePop()` 只认「能不能弹栈」，
///    不给页面拦截「先收起控制条、再返回上一页」的机会，
///    栈里只剩一页时就只能由系统关掉 Activity。
/// 2. **首页直接退出应用**：首页是栈底，弹无可弹，
///    一次误触就让用户丢掉整个应用状态。
///
/// ## 拦截方式
///
/// 用 [PopScope] 把系统返回键拦下来：`canPop: false` 时
/// `Route.popDisposition` 为 `doNotPop`，`maybePop()` 不再弹栈，
/// 转而回调 `onPopInvokedWithResult`，由本处理器决定「这一按做什么」。
///
/// 注意 [PopScope] 只拦截**系统返回键**；编程式的
/// `Navigator.pop()` / `GoRouter.pop()` 不受影响（走的是
/// `imperativeRemoval` 路径），因此应用内主动跳转依旧正常。
///
/// ## 与按键事件路径的关系
///
/// 部分设备 / 桌面端会把返回键上报为键盘事件（`escape` / `goBack`）。
/// 这条路径由各页面自己的按键监听处理（如 `RemoteKeyListener`），未消费时
/// 通过 [BackHandlerScope] 交回本组件。实测 Android TV 上同一次按键的
/// 两条通道都会到达，因此本组件按 [kBackEventCoalesceWindow] 合并重复回调，
/// 保证一次按键只产生一次效果。
class BackHandler extends ConsumerStatefulWidget {
  const BackHandler({super.key, required this.child, this.onBack});

  /// 子组件。
  final Widget child;

  /// 返回键被按下时的回调。
  ///
  /// 返回 `true` 表示已消费本次返回键（不再执行默认行为）；
  /// 返回 `false` 表示交回默认处理（返回上一页 / 二次确认退出）。
  final bool Function()? onBack;

  @override
  ConsumerState<BackHandler> createState() => _BackHandlerState();
}

class _BackHandlerState extends ConsumerState<BackHandler> {
  /// 是否已经提示过「再按一次退出」。
  bool _exitArmed = false;

  /// 解除「再按一次退出」状态的计时器。
  Timer? _exitTimer;

  @override
  void dispose() {
    _exitTimer?.cancel();
    super.dispose();
  }

  /// 处理返回键。
  ///
  /// 返回 true 表示已消费。
  Future<bool> _handleBack() async {
    // 同一次按键的两条通道只处理一次；否则播放页控制条收起后
    // 一次返回会连续 pop 两层路由。
    if (_isDuplicateBackEvent()) return true;

    final custom = widget.onBack;
    if (custom != null && custom()) {
      return true;
    }

    // 栈里还有页面可退 → 返回上一页。
    //
    // `GoRouter.of` 在没有路由的上下文（如测试用的裸 Scaffold）会抛异常，
    // 此时退化为「栈底」处理，不让返回键把整个应用带崩。
    final router = _tryRouter();
    if (router != null && router.canPop()) {
      router.pop();
      return true;
    }

    // 已在栈底（首页）：第一次提示，第二次才真正退出。
    if (!_exitArmed) {
      _exitArmed = true;
      AppToast.show(kExitConfirmMessage, duration: kExitConfirmTimeout);
      _exitTimer?.cancel();
      _exitTimer = Timer(kExitConfirmTimeout, () {
        if (mounted) setState(() => _exitArmed = false);
      });
      return true;
    }

    // 第二次按下：退出应用。
    _exitTimer?.cancel();
    _exitArmed = false;
    await SystemNavigator.pop();
    return true;
  }

  /// 获取当前 [GoRouter]；不在路由上下文中时返回 null。
  GoRouter? _tryRouter() {
    try {
      return GoRouter.of(context);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return BackHandlerScope(
      handler: _handleBack,
      child: PopScope(
        // 拦下系统返回键，改由 [_handleBack] 决定行为。
        canPop: false,
        onPopInvokedWithResult: (didPop, result) {
          if (didPop) return;
          _handleBack();
        },
        child: widget.child,
      ),
    );
  }
}

/// 让按「返回键」按键事件的处理函数找到最近的 [BackHandler]。
///
/// [RemoteKeyListener] 这类按键监听节点在收到返回键、且自身的回调
/// 未消费时，会通过本 Scope 交回 [BackHandler] 统一处理，
/// 避免「系统通道」与「按键事件通道」各处理一次导致退了两层。
class BackHandlerScope extends InheritedWidget {
  const BackHandlerScope({
    super.key,
    required this.handler,
    required super.child,
  });

  /// 返回键处理函数。
  final VoidCallback handler;

  /// 向上查找最近的 [BackHandlerScope]。
  static VoidCallback? of(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<BackHandlerScope>()
        ?.handler;
  }

  @override
  bool updateShouldNotify(BackHandlerScope oldWidget) => false;
}
