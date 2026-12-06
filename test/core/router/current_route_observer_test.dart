import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:oriontv_flutter/core/router/app_router.dart';

/// 特征测试：锁定路由观察器不得在构建期同步修改 Provider。
///
/// 原实现里 [CurrentRouteObserver] 的回调直接写 `currentRouteProvider`，
/// 而该回调发生在 Navigator 推送 / 弹出路由的过程中 —— 也就是 widget 树
/// 的构建期。Riverpod 检测到构建期修改 Provider 后会抛异常，异常向上冒泡
/// 打断 Navigator 的历史更新流程，最终表现为：
///
/// - macOS 桌面端点击侧边栏导航项毫无反应（路由没有真正入栈）；
/// - Flutter 日志里出现 `!navigator._debugLocked` 断言失败。
///
/// 该问题只在 debug 模式下暴露（Riverpod 的构建期检查是 debug-only），
/// release 构建下反而正常，因此很容易被漏掉。
void main() {
  Future<void> pumpApp(WidgetTester tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final router = GoRouter(
      initialLocation: AppRouter.home,
      observers: [
        // 与 main.dart 中一致：使用延迟写入的版本。
        CurrentRouteObserver((path) {
          container.read(currentRouteProvider.notifier).setDeferred(path);
        }),
      ],
      routes: [
        GoRoute(
          path: AppRouter.home,
          builder: (context, state) => const Scaffold(body: Text('首页')),
        ),
        GoRoute(
          path: AppRouter.search,
          builder: (context, state) => const Scaffold(body: Text('搜索页')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('路由观察器在构建期不修改 Provider，推送路由不报错', (tester) async {
    await pumpApp(tester);

    // 触发一次路由推送（等同于点击导航项）。
    final router = GoRouter.of(tester.element(find.text('首页')));
    router.push('/search');
    await tester.pumpAndSettle();

    // 路由确实入栈了。
    expect(find.text('搜索页'), findsOneWidget);

    // 构建期没有修改 Provider：不应触发 Navigator 的断言。
    expect(tester.takeException(), isNull);
  });

  testWidgets('延迟写入后当前路由最终被记录', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final router = GoRouter(
      initialLocation: AppRouter.home,
      observers: [
        CurrentRouteObserver((path) {
          container.read(currentRouteProvider.notifier).setDeferred(path);
        }),
      ],
      routes: [
        GoRoute(
          path: AppRouter.home,
          builder: (context, state) => const Scaffold(body: Text('首页')),
        ),
        GoRoute(
          path: AppRouter.search,
          builder: (context, state) => const Scaffold(body: Text('搜索页')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(container.read(currentRouteProvider), AppRouter.home);

    router.push('/search');
    await tester.pumpAndSettle();

    // 微任务执行后，当前路由被更新为搜索页。
    expect(container.read(currentRouteProvider), AppRouter.search);
  });
}
