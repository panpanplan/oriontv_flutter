import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:oriontv_flutter/core/router/app_router.dart';
import 'package:oriontv_flutter/core/router/back_handler.dart';

/// 特征测试：锁定系统返回键（Android TV 遥控器返回键 / 平板手势返回）
/// 的处理行为。
///
/// ## 背景
///
/// Android 的系统返回键**不走 Flutter 的按键事件分发**，而是通过
/// `SystemNavigator.popRoute` 通道通知框架，由 `Navigator.maybePop()`
/// 直接弹出当前路由。带来的后果是：
///
/// - 播放页：没有机会「先收起控制条、再返回上一页」，栈里只剩一页时
///   直接退出应用；
/// - 首页：它是栈底，弹无可弹，一次误触就退出应用。
///
/// [BackHandler] 用 `PopScope(canPop: false)` 把这条通道拦下来，
/// 交由应用决定行为。
void main() {
  late GoRouter router;

  Future<void> pumpApp(
    WidgetTester tester, {
    bool Function()? onBack,
  }) async {
    router = GoRouter(
      initialLocation: AppRouter.home,
      routes: [
        GoRoute(
          path: AppRouter.home,
          builder: (context, state) => Scaffold(
            body: BackHandler(
              onBack: onBack,
              child: const Center(child: Text('首页')),
            ),
          ),
        ),
        GoRoute(
          path: AppRouter.settings,
          builder: (context, state) => const Scaffold(body: Text('设置页')),
        ),
      ],
    );

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
  }

  testWidgets('首页按返回键不退出应用，而是提示「再按一次退出应用」', (
    tester,
  ) async {
    await pumpApp(tester);

    // 首页是栈底：系统返回键不应把应用弹空。
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('首页'), findsOneWidget);
  });

  testWidgets('首页连续按两次返回键才退出应用', (tester) async {
    await pumpApp(tester);

    // 捕获退出应用的平台调用：测试环境里 SystemNavigator.pop 是空实现，
    // 真正退出 Activity 只发生在真机上。
    var exitCalls = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemNavigator.pop') exitCalls++;
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
    });

    // 第一次按下：只提示，不退出。
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(exitCalls, 0);
    expect(find.text('首页'), findsOneWidget);

    // 第二次按下：确认退出。
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(exitCalls, 1);
  });

  testWidgets('子页面按返回键回到上一页而不是退出应用', (tester) async {
    await pumpApp(tester);

    router.push(AppRouter.settings);
    await tester.pumpAndSettle();
    expect(find.text('设置页'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('设置页'), findsNothing);
    expect(find.text('首页'), findsOneWidget);
  });

  testWidgets('页面自定义的返回回调消费返回键后，默认行为不再执行', (
    tester,
  ) async {
    var customCalls = 0;

    await pumpApp(
      tester,
      onBack: () {
        customCalls++;
        return true;
      },
    );

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    // 自定义回调被调用，且页面未被弹出。
    expect(customCalls, 1);
    expect(find.text('首页'), findsOneWidget);
  });

  testWidgets('自定义回调返回 false 时交回默认行为（返回上一页）', (
    tester,
  ) async {
    await pumpApp(tester, onBack: () => false);

    router.push(AppRouter.settings);
    await tester.pumpAndSettle();

    // 栈里是设置页，默认行为应弹出它。
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('设置页'), findsNothing);
    expect(find.text('首页'), findsOneWidget);
  });
}
