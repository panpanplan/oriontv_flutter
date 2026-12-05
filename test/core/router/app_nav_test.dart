import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:oriontv_flutter/core/router/app_router.dart';

/// 特征测试：锁定页面跳转的导航栈语义。
///
/// 原版 RN 用的是 `router.push({ pathname, params })`：进入子页面后，
/// 系统返回键回到上一个页面。早期移植时把所有跳转都改成了 `go(...)`
/// （替换整个导航栈），于是 TV 端在设置页按返回键会直接退出应用——
/// 栈里只剩设置页，弹无可弹，只能由系统关掉 Activity。
void main() {
  Future<void> pumpApp(WidgetTester tester) async {
    final router = GoRouter(
      initialLocation: AppRouter.home,
      routes: [
        GoRoute(
          path: AppRouter.home,
          builder: (context, state) => Scaffold(
            body: Column(
              children: [
                const Text('首页'),
                ElevatedButton(
                  onPressed: () => AppNav.settings(context),
                  child: const Text('打开设置'),
                ),
              ],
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

  testWidgets('从首页进入设置页后，系统返回键回到首页而不是退出应用', (tester) async {
    await pumpApp(tester);

    await tester.tap(find.text('打开设置'));
    await tester.pumpAndSettle();
    expect(find.text('设置页'), findsOneWidget);

    // 触发系统返回键（等价于遥控器 / 手机上的返回）。
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    // 回到首页而不是把应用弹空。
    expect(find.text('设置页'), findsNothing);
    expect(find.text('首页'), findsOneWidget);
  });
}
