import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// 应用路由定义。
///
/// 对应原 TS 版 `app/` 目录下的 Expo Router 文件路由：
/// - `app/index.tsx`       → `/`
/// - `app/detail.tsx`      → `/detail`
/// - `app/play.tsx`        → `/play`
/// - `app/search.tsx`      → `/search`
/// - `app/live.tsx`        → `/live`
/// - `app/favorites.tsx`   → `/favorites`
/// - `app/settings.tsx`    → `/settings`
///
/// 原实现通过 `router.push({ pathname, params })` 传参，
/// 这里改用 GoRouter 的命名路由 + query 参数。
class AppRouter {
  const AppRouter._();

  static const String home = '/';
  static const String detail = '/detail';
  static const String play = '/play';
  static const String search = '/search';
  static const String live = '/live';
  static const String favorites = '/favorites';
  static const String settings = '/settings';
}

/// 路由辅助方法。
///
/// 封装带参数的导航调用，避免各处重复拼装 query 参数。
///
/// ## 跳转语义
///
/// - [push]：压入导航栈。用于「从某个页面进入另一个页面」，
///   这样系统返回键会回到上一个页面。原版 RN 用的是
///   `router.push({ pathname, params })`，语义一致。
/// - [go]：替换整个导航栈。用于「切换标签页」或「回到首页」，
///   此时返回键不应该逐级回退。
class AppNav {
  const AppNav._();

  /// 从 [context] 获取 GoRouter。
  static GoRouter of(BuildContext context) =>
      GoRouter.of(context);

  /// 跳转首页（替换导航栈）。
  static void goHome(BuildContext context) {
    of(context).go(AppRouter.home);
  }

  /// 跳转详情页。
  static void detail(
    BuildContext context, {
    required String source,
    required String q,
    String? id,
  }) {
    of(context).push(
      Uri(
        path: AppRouter.detail,
        queryParameters: {
          'source': source,
          'q': q,
          'id': ?id,
        },
      ).toString(),
    );
  }

  /// 跳转播放页。
  static void play(
    BuildContext context, {
    required String source,
    required String id,
    required int episodeIndex,
    required String title,
    int? position,
  }) {
    of(context).push(
      Uri(
        path: AppRouter.play,
        queryParameters: {
          'source': source,
          'id': id,
          'episodeIndex': episodeIndex.toString(),
          'title': title,
          if (position != null) 'position': position.toString(),
        },
      ).toString(),
    );
  }

  /// 跳转搜索页。
  static void search(BuildContext context, {String? query}) {
    of(context).push(
      Uri(
        path: AppRouter.search,
        queryParameters: query == null ? null : {'q': query},
      ).toString(),
    );
  }

  /// 跳转直播页。
  static void live(BuildContext context) {
    of(context).push(AppRouter.live);
  }

  /// 跳转收藏页。
  static void favorites(BuildContext context) {
    of(context).push(AppRouter.favorites);
  }

  /// 跳转设置页。
  static void settings(BuildContext context) {
    of(context).push(AppRouter.settings);
  }

  /// 返回上一页。
  static void back(BuildContext context) {
    final router = of(context);
    if (router.canPop()) {
      router.pop();
    } else {
      router.go(AppRouter.home);
    }
  }
}

/// 当前路由 Provider。
///
/// 全局弹窗（登录 / 更新）挂载在路由树之外，拿不到 `GoRouterState`，
/// 这里用 [CurrentRouteObserver] 记录当前路由路径。
final currentRouteProvider =
    NotifierProvider<CurrentRouteNotifier, String>(CurrentRouteNotifier.new);

/// 当前路由记录器。
class CurrentRouteNotifier extends Notifier<String> {
  @override
  String build() => AppRouter.home;

  void set(String path) {
    if (state == path) return;
    state = path;
  }

  /// 延迟写入当前路由。
  ///
  /// [CurrentRouteObserver] 的回调发生在 Navigator 推送 / 弹出路由的过程中，
  /// 此时正处于 widget 树的构建期，直接写 Provider 会触发 Riverpod 的
  /// 「Tried to modify a provider while the widget tree was building」，
  /// 异常向上冒泡打断 Navigator 的历史更新流程，最终表现为：
  /// 路由没有真正入栈、点击导航栏毫无反应。
  ///
  /// 用微任务把写入推迟到本轮构建结束之后，即可避免该冲突。
  void setDeferred(String path) {
    if (state == path) return;
    Future.microtask(() => set(path));
  }
}

/// 路由观察器：把当前路由同步到 [currentRouteProvider]。
class CurrentRouteObserver extends NavigatorObserver {
  CurrentRouteObserver(this.onChanged);

  final ValueChanged<String> onChanged;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _notify(route);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute != null) _notify(previousRoute);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (newRoute != null) _notify(newRoute);
  }

  void _notify(Route<dynamic> route) {
    final name = route.settings.name;
    if (name != null) onChanged(name);
  }
}
