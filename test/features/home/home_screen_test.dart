import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:oriontv_flutter/core/responsive/platform_capabilities.dart';
import 'package:oriontv_flutter/core/responsive/responsive_config.dart';
import 'package:oriontv_flutter/features/home/home_provider.dart';
import 'package:oriontv_flutter/features/home/home_screen.dart';

/// 假的首页控制器：不发起任何网络请求。
class _FakeHomeNotifier extends HomeNotifier {
  @override
  HomeState build() => const HomeState(loading: false);

  @override
  Future<void> fetchInitialData() async {}
}

/// 特征测试：锁定 TV 端的「直播」入口。
///
/// TV 端不套导航外壳（`ResponsiveNavigation` 在 TV 下直接返回内容），
/// 侧边栏 / 底部 Tab 里的「直播」入口在电视上并不存在，
/// 直播页只能从首页顶栏进入 —— 与原版 `app/index.tsx:203` 的 TV 顶栏一致。
void main() {
  /// 构造路由表：首页 + 直播页（直播页用占位组件，不加载真实频道）。
  GoRouter buildRouter() {
    return GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(path: '/', builder: (context, state) => const HomeScreen()),
        GoRoute(
          path: '/live',
          builder: (context, state) => const Scaffold(body: Text('直播页')),
        ),
      ],
    );
  }

  /// 渲染首页。
  Future<void> pumpHome(
    WidgetTester tester, {
    required bool isTv,
    required Size size,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(
      overrides: [
        platformCapabilitiesProvider.overrideWithValue(
          AsyncData(
            PlatformCapabilities(
              isAndroidTv: isTv,
              isDesktop: false,
              isWeb: false,
              isAppleDevice: false,
              hasTouchscreen: !isTv,
            ),
          ),
        ),
        homeProvider.overrideWith(_FakeHomeNotifier.new),
      ],
    );
    addTearDown(container.dispose);

    final router = buildRouter();
    addTearDown(router.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('TV 端首页顶栏提供「直播」入口', (tester) async {
    await pumpHome(tester, isTv: true, size: const Size(1920, 1080));

    // 顶栏按钮以语义标签暴露，「直播」入口因此可被定位。
    expect(find.bySemanticsLabel('直播'), findsOneWidget);
  });

  testWidgets('TV 端点击「直播」入口进入直播页', (tester) async {
    await pumpHome(tester, isTv: true, size: const Size(1920, 1080));

    await tester.tap(find.bySemanticsLabel('直播'));
    await tester.pumpAndSettle();

    expect(find.text('直播页'), findsOneWidget);
  });

  testWidgets('非 TV 端不在首页顶栏显示「直播」入口', (tester) async {
    await pumpHome(tester, isTv: false, size: const Size(390, 844));

    // 手机端隐藏直播（与原版一致），平板端由侧边栏提供入口，
    // 两者都不在首页顶栏重复显示。
    expect(find.bySemanticsLabel('直播'), findsNothing);
  });
}
