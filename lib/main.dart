import 'dart:io';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dpad/dpad.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:window_manager/window_manager.dart';

import 'core/responsive/device_type.dart';
import 'core/responsive/platform_capabilities.dart';
import 'core/responsive/responsive_config.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/app_toast.dart';
import 'data/api/api_client.dart';
import 'data/providers/data_providers.dart';
import 'features/auth/login_modal.dart';
import 'features/bootstrap/bootstrap_provider.dart';
import 'features/detail/detail_screen.dart';
import 'features/favorites/favorites_screen.dart';
import 'features/home/home_screen.dart';
import 'features/live/live_screen.dart';
import 'features/player/play_screen.dart';
import 'features/player/video_player_view.dart';
import 'features/remote_control/remote_control_modal.dart';
import 'features/remote_control/remote_control_store.dart';
import 'features/search/search_screen.dart';
import 'features/settings/settings_provider.dart';
import 'features/settings/settings_screen.dart';
import 'features/tv/app_dialog.dart';
import 'features/tv/tv_focus_widgets.dart';
import 'features/tv/tv_top_bar.dart';
import 'features/update/update_modal.dart';
import 'features/update/update_provider.dart';

/// 应用入口。
///
/// ## 迁移要点
///
/// - 原 RN 版的 `expo-router` 文件路由 → `go_router` 声明式路由；
/// - 原 `app/_layout.tsx` 的全局 Toast Provider → Flutter 用 `ScaffoldMessenger`；
/// - 原 `app/_layout.tsx` 全局挂载的 `LoginModal` / `UpdateModal`
///   → 挂到 [MaterialApp.router] 的 `builder` 中；
/// - **fvp 注册必须在 `runApp` 之前**，否则 Windows / Linux 会回退到
///   官方 `video_player`（而官方不支持这两个平台）。
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 注册 fvp，使 video_player 覆盖 Windows / Linux 等全部目标平台
  registerFvp();

  // 以下三项初始化互不依赖，并发启动以缩短首帧前的等待（即启动画面停留时间）。
  // 原串行写法下，桌面端要依次等「窗口管理 → 能力探测 → 取应用目录」三个
  // 平台通道往返；并发后只需等其中最慢的一项。
  //
  // - 平台能力探测：Android 需走 device_info 通道，其余平台同步返回；
  //   必须在首帧前完成，否则首帧会按「无触屏」误判设备类型并发生布局闪跳。
  // - 桌面窗口管理：仅桌面端（isDesktopPlatform），不能用 !kIsWeb 判断，
  //   否则移动端会抛 MissingPluginException 中断启动（白屏）。
  // - 应用支持目录：path_provider 通道，用于定位 Cookie 持久化目录；
  //   Web 无文件系统、取不到时退回内存态 CookieJar，不阻断启动。
  final capabilitiesFuture = PlatformCapabilities.detect();
  final windowFuture = isDesktopPlatform
      ? windowManager.ensureInitialized()
      : Future<void>.value();
  final supportDirFuture =
      kIsWeb ? Future<Directory?>.value(null) : _supportDirectory();

  final capabilities = await capabilitiesFuture;
  await windowFuture;
  final supportDir = await supportDirFuture;

  // 构建 Cookie 持久化目录 override：取不到目录时返回 null，Provider 退回默认实现。
  // 不声明返回类型：Riverpod 3 的 `Override` 未被公共 barrel 导出，由编译器推断。
  final cookieOverride = supportDir == null
      ? null
      : apiClientProvider.overrideWith(
          (ref) => ApiClient(
            cookieJar: PersistCookieJar(
              storage: FileStorage('${supportDir.path}/cookies'),
            ),
          ),
        );

  runApp(
    ProviderScope(
      overrides: [
        ?cookieOverride,
        // 注入已探测好的平台能力，使首帧即得到正确的设备类型。
        platformCapabilitiesProvider.overrideWithValue(AsyncData(capabilities)),
      ],
      child: const OrionTVApp(),
    ),
  );
}

/// 安全获取应用支持目录；失败返回 null（Cookie 退回内存态，不阻断启动）。
Future<Directory?> _supportDirectory() async {
  try {
    return await getApplicationSupportDirectory();
  } catch (_) {
    return null;
  }
}

/// OrionTV 应用根组件。
class OrionTVApp extends ConsumerStatefulWidget {
  const OrionTVApp({super.key});

  @override
  ConsumerState<OrionTVApp> createState() => _OrionTVAppState();
}

class _OrionTVAppState extends ConsumerState<OrionTVApp> {
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    _router = _buildRouter();

    // 启动流程（对应原版 `app/_layout.tsx` 的几个 useEffect）。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initialize();
    });
  }

  /// 路由表。
  ///
  /// 对应原版 `app/_layout.tsx:78-86` 的 `<Stack.Screen>` 列表。
  GoRouter _buildRouter() {
    return GoRouter(
      initialLocation: AppRouter.home,
      observers: [
        // 记录当前路由，供挂载在路由树之外的全局弹窗判断所在页面。
        //
        // 必须用延迟写入：路由观察器的回调发生在 Navigator 推送 / 弹出路由的
        // 过程中，也就是 widget 树构建期。此处同步写 Provider 会触发
        // Riverpod 的「构建期修改 Provider」异常，异常打断 Navigator 的
        // 历史更新流程，表现为点击导航栏没有反应、路由没有真正入栈。
        CurrentRouteObserver((path) {
          ref.read(currentRouteProvider.notifier).setDeferred(path);
        }),
      ],
      routes: [
        GoRoute(
          path: AppRouter.home,
          builder: (context, state) => const HomeScreen(),
        ),
        GoRoute(
          path: AppRouter.detail,
          builder: (context, state) => DetailScreen(
            q: state.uri.queryParameters['q'] ?? '',
            source: state.uri.queryParameters['source'],
            id: state.uri.queryParameters['id'],
          ),
        ),
        GoRoute(
          path: AppRouter.play,
          builder: (context, state) {
            final params = state.uri.queryParameters;
            return PlayScreen(
              source: params['source'] ?? '',
              id: params['id'] ?? '',
              episodeIndex: int.tryParse(params['episodeIndex'] ?? '') ?? 0,
              title: params['title'] ?? '',
              position: int.tryParse(params['position'] ?? ''),
            );
          },
        ),
        GoRoute(
          path: AppRouter.search,
          builder: (context, state) =>
              SearchScreen(initialQuery: state.uri.queryParameters['q']),
        ),
        GoRoute(
          path: AppRouter.live,
          builder: (context, state) => const LiveScreen(),
        ),
        GoRoute(
          path: AppRouter.favorites,
          builder: (context, state) => const FavoritesScreen(),
        ),
        GoRoute(
          path: AppRouter.settings,
          builder: (context, state) => const SettingsScreen(),
        ),
      ],
    );
  }

  /// 启动初始化。
  ///
  /// 对应原版 `app/_layout.tsx:52-96`：
  /// 载入设置 → 初始化更新存储 → 检查登录 → 自动检查更新 →
  /// 按设置启停远程控制服务。
  Future<void> _initialize() async {
    // 存储就绪 → 载入设置 → 检查登录态，统一由启动流程负责。
    // 首页等页面复用同一份 Future，不会重复初始化。
    await ref.read(appBootstrapProvider.future);

    await ref.read(updateProvider.notifier).init();

    final settings = ref.read(settingsProvider);

    await _syncRemoteControlServer(settings.remoteInputEnabled);
    await _maybeAutoCheckUpdate();
  }

  /// 按设置启停远程控制服务。
  ///
  /// 对应原版 `app/_layout.tsx:88-96`：仅在非手机端且开启远程输入时启动。
  Future<void> _syncRemoteControlServer(bool enabled) async {
    final config = ref.read(responsiveConfigProvider);
    final notifier = ref.read(remoteControlStoreProvider.notifier);

    if (enabled && config.deviceType != DeviceType.mobile) {
      await notifier.startServer();
    } else {
      notifier.stopServer();
    }
  }

  /// 自动检查更新。
  ///
  /// 对应原版 `app/_layout.tsx:74-84`：仅 Android、距上次检查超过
  /// 12 小时时静默检查。
  Future<void> _maybeAutoCheckUpdate() async {
    if (defaultTargetPlatform != TargetPlatform.android) return;

    final update = ref.read(updateProvider);
    const checkInterval = Duration(hours: 12);
    final elapsed =
        DateTime.now().millisecondsSinceEpoch - update.lastCheckTime;
    if (elapsed < checkInterval.inMilliseconds) return;

    await ref.read(updateProvider.notifier).checkForUpdate(silent: true);
  }

  @override
  Widget build(BuildContext context) {
    // 远程输入开关变化时同步远程控制服务。
    ref.listen<bool>(
      settingsProvider.select((s) => s.remoteInputEnabled),
      (prev, next) => _syncRemoteControlServer(next),
    );

    // TV 端安装 d-pad 根节点。
    //
    // 缺少根节点时，框架自带的方向键快捷键会被 EditableText 当作
    // 「移动光标」消费掉，遥控器一旦聚焦到设置页的输入框就再也走不出去，
    // 够不到「保存设置」按钮。dpad 的遍历策略规定单行输入框内的上下键
    // 直接用于导航离开，从而不会把用户困在输入框里。
    //
    // 非 TV 端不安装：避免引入遥控器专属的焦点描边与遍历顺序。
    //
    // 设备类型必须在 build 阶段读取：MaterialApp 的 builder 回调是在后代
    // 组件的 build 阶段才被调用的，那时已不允许再 watch Provider。
    final isTv =
        ref.watch(responsiveConfigProvider).deviceType == DeviceType.tv;

    return MaterialApp.router(
      title: 'OrionTV',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.dark,
      scaffoldMessengerKey: AppToast.messengerKey,
      routerConfig: _router,
      builder: (context, child) {
        // 全局弹窗：对应原版 `app/_layout.tsx:99-100`。
        final content = Stack(
          children: [
            child ?? const SizedBox.shrink(),
            const LoginModal(),
            const UpdateModal(),
            const RemoteControlModal(),
          ],
        );

        return isTv
            ? Dpad(
                // 菜单键呼出全局导航面板（首页/搜索/直播/收藏/设置）。
                onMenu: () => _openTvGlobalMenu(context),
                child: content,
              )
            : content;
      },
    );
  }

  /// 呼出 TV 全局导航面板（由遥控器菜单键 [Dpad.onMenu] 触发）。
  ///
  /// 面板列出与顶栏一致的 5 个导航项，当前路由高亮；选中即关闭面板并跳转。
  /// 按钮用 [TvFocusCard] 包裹，保证遥控器中心键可选中。
  void _openTvGlobalMenu(BuildContext context) {
    final String current = GoRouterState.of(context).uri.path;
    showAppDialog<void>(
      context,
      builder: (ctx) => AppDialog(
        title: const Text('导航'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 300),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final item in kTvNavItems)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: TvFocusCard(
                    style: const TvFocusStyle(scale: 1.04, borderWidth: 2),
                    onSelect: () {
                      Navigator.of(ctx).pop();
                      if (current != item.path) {
                        ctx.go(item.path);
                      }
                    },
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: item.path == current
                            ? AppColors.primary.withValues(alpha: 0.12)
                            : Colors.transparent,
                        borderRadius:
                            BorderRadius.circular(AppRadius.medium),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            item.icon,
                            size: 22,
                            color: item.path == current
                                ? AppColors.primary
                                : AppColors.textSecondary,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              item.label,
                              style: TextStyle(
                                color: item.path == current
                                    ? AppColors.primary
                                    : AppColors.darkText,
                                fontWeight: item.path == current
                                    ? FontWeight.w600
                                    : FontWeight.normal,
                              ),
                            ),
                          ),
                          if (item.path == current)
                            const Icon(Icons.check_rounded,
                                size: 20, color: AppColors.primary),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          AppDialogAction(
            label: '关闭',
            isDefault: true,
            onPressed: () => Navigator.of(ctx).pop(),
          ),
        ],
      ),
    );
  }
}
