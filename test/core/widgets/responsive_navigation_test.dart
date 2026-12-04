import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:oriontv_flutter/core/widgets/responsive_navigation.dart';

/// 特征测试：锁定响应式导航的外壳行为。
///
/// - 手机 → 底部 Tab 栏，且隐藏「直播」入口（与原版一致）；
/// - 平板 → 侧边栏；
/// - TV → 不加任何导航容器。
void main() {
  /// 构造带响应式导航的路由表。
  GoRouter buildRouter() {
    return GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const ResponsiveNavigation(
            child: Scaffold(body: Text('页面内容')),
          ),
        ),
        for (final path in ['/search', '/live', '/favorites', '/settings'])
          GoRoute(path: path, builder: (context, state) => const SizedBox()),
      ],
    );
  }

  Future<void> pumpApp(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp.router(routerConfig: buildRouter()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('手机端显示底部 Tab 栏并隐藏「直播」', (tester) async {
    await pumpApp(tester, const Size(390, 844));

    expect(find.text('首页'), findsOneWidget);
    expect(find.text('搜索'), findsOneWidget);
    expect(find.text('收藏'), findsOneWidget);
    expect(find.text('设置'), findsOneWidget);
    // 手机端隐藏「直播」Tab
    expect(find.text('直播'), findsNothing);
    // 页面内容仍然渲染
    expect(find.text('页面内容'), findsOneWidget);
  });

  testWidgets('TV 端不显示任何导航容器', (tester) async {
    await pumpApp(tester, const Size(1400, 900));

    expect(find.text('首页'), findsNothing);
    expect(find.text('搜索'), findsNothing);
    expect(find.text('页面内容'), findsOneWidget);
  });
}
