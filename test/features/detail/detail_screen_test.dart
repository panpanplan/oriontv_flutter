import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:oriontv_flutter/core/responsive/platform_capabilities.dart';
import 'package:oriontv_flutter/core/responsive/responsive_config.dart';
import 'package:oriontv_flutter/data/models/api_models.dart';
import 'package:oriontv_flutter/features/detail/detail_provider.dart';
import 'package:oriontv_flutter/features/detail/detail_screen.dart';

/// 假的详情控制器：不发起任何网络请求，直接给出已就绪的详情数据。
class _FakeDetailNotifier extends DetailNotifier {
  @override
  DetailState build() => DetailState(
    loading: false,
    allSourcesLoaded: true,
    searchResults: const [_detail],
    detail: _detail,
  );

  @override
  Future<void> init(String q, {String? preferredSource, String? id}) async {}

  @override
  void abort() {}
}

/// 测试用的详情数据。
const SearchResult _detail = SearchResult(
  id: '1',
  title: '流浪地球',
  poster: '',
  episodes: ['a', 'b', 'c'],
  source: 'test',
  sourceName: '测试源',
  year: '2019',
  desc:
      '太阳即将毁灭，人类在地球表面建造出巨大的推进器，寻找新的家园。'
      '这是一段刻意写得很长的简介文字，用来验证折叠与展开的行为是否正确，'
      '确保在手机竖屏与宽屏下都能正确判断文本是否被截断。',
  typeName: '科幻',
);

void main() {
  /// 渲染详情页。
  Future<void> pumpDetail(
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
        detailProvider.overrideWith(_FakeDetailNotifier.new),
      ],
    );
    addTearDown(container.dispose);

    final router = GoRouter(
      initialLocation: '/detail',
      routes: [
        GoRoute(
          path: '/detail',
          builder: (context, state) => const DetailScreen(q: '流浪地球'),
        ),
        GoRoute(
          path: '/',
          builder: (context, state) => const Scaffold(body: Text('首页')),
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

  testWidgets('手机端海报在左、标题与简介在右', (tester) async {
    await pumpDetail(tester, isTv: false, size: const Size(390, 844));

    // 页头与正文都有影片标题，这里取靠下的那个（正文标题）。
    final title = find.byWidgetPredicate(
      (widget) =>
          widget is Text && widget.data == '流浪地球' && widget.maxLines == 2,
    );
    expect(title, findsOneWidget);

    // 海报与标题的横向位置：海报靠左，标题在其右侧。
    final posterLeft = tester.getTopLeft(find.byType(ClipRRect).first).dx;
    final titleLeft = tester.getTopLeft(title).dx;
    expect(posterLeft, lessThan(titleLeft));

    // 简介同样位于右侧区域，而不是被挤到海报下方整行铺开。
    final desc = find.byWidgetPredicate(
      (widget) => widget is Text && widget.data!.contains('寻找新的家园'),
    );
    final descLeft = tester.getTopLeft(desc).dx;
    expect(descLeft, greaterThan(posterLeft));
  });

  testWidgets('简介默认折叠，可展开为完整内容', (tester) async {
    await pumpDetail(tester, isTv: false, size: const Size(390, 844));

    // 长简介折叠时给出「展开」入口。
    expect(find.text('展开'), findsOneWidget);

    await tester.tap(find.text('展开'));
    await tester.pumpAndSettle();

    // 展开后入口变成「收起」，正文完整显示。
    expect(find.text('收起'), findsOneWidget);
    expect(find.textContaining('寻找新的家园'), findsOneWidget);
  });

  testWidgets('TV 端详情页不溢出渲染', (tester) async {
    await pumpDetail(tester, isTv: true, size: const Size(1920, 1080));

    expect(find.text('流浪地球'), findsWidgets);
    expect(find.text('选择播放源 共 1 个'), findsOneWidget);
    expect(find.text('播放列表'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('手机端详情页不溢出渲染', (tester) async {
    await pumpDetail(tester, isTv: false, size: const Size(390, 844));

    expect(find.text('流浪地球'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
