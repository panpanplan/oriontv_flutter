import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:oriontv_flutter/core/responsive/platform_capabilities.dart';
import 'package:oriontv_flutter/core/responsive/responsive_config.dart';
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

  Future<void> pumpApp(
    WidgetTester tester,
    Size size, {
    bool hasTouchscreen = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          // 注入已探测的平台能力，使设备类型判定结果确定可控。
          platformCapabilitiesProvider.overrideWithValue(
            AsyncData(
              PlatformCapabilities(
                isAndroidTv: false,
                isDesktop: false,
                isWeb: false,
                isAppleDevice: false,
                hasTouchscreen: hasTouchscreen,
              ),
            ),
          ),
        ],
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

  testWidgets('带触摸屏的宽屏平板显示侧边栏而非 TV 无导航布局', (tester) async {
    // Android 平板横屏逻辑宽度约 1173dp（超过 tvMin=1024），
    // 但具备真实触摸屏：必须提供可触摸的侧边栏，不能套用 TV 的无导航布局。
    await pumpApp(tester, const Size(1173, 736), hasTouchscreen: true);

    // 侧边栏导航项可见（可触摸）
    expect(find.text('首页'), findsOneWidget);
    expect(find.text('搜索'), findsOneWidget);
    expect(find.text('收藏'), findsOneWidget);
    expect(find.text('设置'), findsOneWidget);
    // 页面内容仍然渲染
    expect(find.text('页面内容'), findsOneWidget);
  });

  testWidgets('无触屏的宽屏仍不显示导航容器（桌面端 TV 布局）', (tester) async {
    await pumpApp(tester, const Size(1400, 900), hasTouchscreen: false);

    expect(find.text('首页'), findsNothing);
    expect(find.text('搜索'), findsNothing);
    expect(find.text('页面内容'), findsOneWidget);
  });

  testWidgets('手机端切换底部 Tab 后，系统返回键回到上一页而不是退出应用', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const ResponsiveNavigation(
            child: Scaffold(body: Text('首页内容')),
          ),
        ),
        GoRoute(
          path: '/settings',
          builder: (context, state) => const ResponsiveNavigation(
            child: Scaffold(body: Text('设置页内容')),
          ),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          platformCapabilitiesProvider.overrideWithValue(
            AsyncData(
              PlatformCapabilities(
                isAndroidTv: false,
                isDesktop: false,
                isWeb: false,
                isAppleDevice: false,
                hasTouchscreen: true,
              ),
            ),
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    // 点底部 Tab 的「设置」
    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();
    expect(find.text('设置页内容'), findsOneWidget);

    // 系统返回键应回到首页，而不是把应用弹空。
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('设置页内容'), findsNothing);
    expect(find.text('首页内容'), findsOneWidget);
  });
}
