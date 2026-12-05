import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../responsive/device_type.dart';
import '../responsive/responsive_config.dart';
import '../theme/app_theme.dart';

/// 导航项。
class NavItem {
  const NavItem({
    required this.label,
    required this.icon,
    required this.route,
    required this.section,
  });

  final String label;
  final IconData icon;
  final String route;

  /// 所属分组（`main` / `user`）。
  final String section;
}

/// 切换到某个导航项。
///
/// 用压栈（[GoRouter.push]）而不是替换（[GoRouter.go]）：系统返回键因此
/// 能回到上一个页面，而不是直接退出应用——与原版 RN 侧边栏 / 底栏的
/// `router.push(route)` 语义一致。
///
/// 已经在该页时不做任何操作：否则会压入一个完全重复的页面，
/// 返回键会先「退回」到内容一模一样的同页，看起来像是没反应。
void _navigateToNavItem(
  BuildContext context,
  NavItem item, {
  required bool isActive,
}) {
  if (isActive) return;
  context.push(item.route);
}

/// 全局导航项列表。
///
/// 对应原 TS 版 `MobileTabContainer.tsx:16-22` 与
/// `TabletSidebarNavigator.tsx:18-25`。
const List<NavItem> kNavItems = [
  NavItem(
    label: '首页',
    icon: LucideIcons.home,
    route: '/',
    section: 'main',
  ),
  NavItem(
    label: '搜索',
    icon: LucideIcons.search,
    route: '/search',
    section: 'main',
  ),
  NavItem(
    label: '直播',
    icon: LucideIcons.tv,
    route: '/live',
    section: 'main',
  ),
  NavItem(
    label: '收藏',
    icon: LucideIcons.heart,
    route: '/favorites',
    section: 'user',
  ),
  NavItem(
    label: '设置',
    icon: LucideIcons.settings,
    route: '/settings',
    section: 'user',
  ),
];

/// 响应式导航外壳。
///
/// 对应原 TS 版 `components/navigation/ResponsiveNavigation.tsx`：
/// - 手机 → 底部 Tab 栏（`MobileTabContainer`，手机端隐藏「直播」）；
/// - 平板 → 可折叠侧边栏（`TabletSidebarNavigator`）；
/// - TV → 不加导航容器。
class ResponsiveNavigation extends ConsumerStatefulWidget {
  const ResponsiveNavigation({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ResponsiveNavigation> createState() =>
      _ResponsiveNavigationState();
}

class _ResponsiveNavigationState extends ConsumerState<ResponsiveNavigation> {
  /// 侧边栏是否折叠。
  bool _collapsed = false;

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(responsiveConfigProvider);

    switch (config.deviceType) {
      case DeviceType.mobile:
        return _MobileTabContainer(
          config: config,
          child: widget.child,
        );
      case DeviceType.tablet:
        return _TabletSidebarNavigator(
          config: config,
          collapsed: _collapsed,
          onToggleCollapse: () => setState(() => _collapsed = !_collapsed),
          child: widget.child,
        );
      case DeviceType.tv:
        return widget.child;
    }
  }
}

/// 移动端底部 Tab 栏。
class _MobileTabContainer extends ConsumerWidget {
  const _MobileTabContainer({required this.config, required this.child});

  final ResponsiveConfig config;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final location = GoRouterState.of(context).uri.path;

    // 手机端隐藏「直播」Tab（与原实现一致）
    final tabs = kNavItems
        .where((item) => item.route != '/live')
        .toList(growable: false);

    return Column(
      children: [
        Expanded(child: child),
        // 用 Material 承载底栏背景：InkWell 需要 Material 祖先才能绘制水波纹，
        // 且水波纹必须画在底栏自身的背景之上（不能落到 Scaffold 更外层的 Material）。
        Material(
          color: AppColors.cardBackground,
          child: Container(
            decoration: const BoxDecoration(
              border: Border(
                top: BorderSide(color: AppColors.darkBorder, width: 1),
              ),
            ),
            padding: EdgeInsets.only(
              top: config.spacing / 2,
              bottom: config.spacing,
              left: config.spacing,
              right: config.spacing,
            ),
            child: Row(
              children: tabs.map((item) {
                final isActive = location == item.route;
                return Expanded(
                  child: InkWell(
                    onTap: () => _navigateToNavItem(
                      context,
                      item,
                      isActive: isActive,
                    ),
                    borderRadius: BorderRadius.circular(AppRadius.medium),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: config.spacing / 2,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            item.icon,
                            size: 20,
                            color: isActive
                                ? AppColors.primary
                                : AppColors.darkIcon,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.label,
                            style: TextStyle(
                              fontSize: 11,
                              color: isActive
                                  ? AppColors.primary
                                  : AppColors.darkIcon,
                              fontWeight:
                                  isActive ? FontWeight.w600 : FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(growable: false),
            ),
          ),
        ),
      ],
    );
  }
}

/// 平板侧边栏导航。
class _TabletSidebarNavigator extends ConsumerWidget {
  const _TabletSidebarNavigator({
    required this.config,
    required this.collapsed,
    required this.onToggleCollapse,
    required this.child,
  });

  final ResponsiveConfig config;
  final bool collapsed;
  final VoidCallback onToggleCollapse;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final location = GoRouterState.of(context).uri.path;
    final sidebarWidth = collapsed ? 60.0 : 200.0;
    final minTouchTarget = DeviceUtils.minTouchTargetSize(config.deviceType);

    return Row(
      children: [
        // 与底部 Tab 栏同理：侧边栏背景由 Material 承载，
        // 保证 InkWell 的水波纹绘制在侧边栏自身背景之上。
        Material(
          color: AppColors.cardBackground,
          child: Container(
            width: sidebarWidth,
            decoration: const BoxDecoration(
              border: Border(
                right: BorderSide(color: AppColors.darkBorder, width: 1),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 侧边栏头部
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: config.spacing,
                    vertical: config.spacing * 1.5,
                  ),
                  decoration: const BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: AppColors.darkBorder, width: 1),
                    ),
                  ),
                  child: Row(
                    children: [
                      InkWell(
                        onTap: onToggleCollapse,
                        borderRadius: BorderRadius.circular(AppRadius.medium),
                        child: SizedBox(
                          width: minTouchTarget,
                          height: minTouchTarget,
                          child: Icon(
                            collapsed ? LucideIcons.menu : LucideIcons.x,
                            color: AppColors.textSecondary,
                            size: 20,
                          ),
                        ),
                      ),
                      if (!collapsed)
                        // 用 Expanded + 省略号约束标题宽度，避免长标题
                        // 在固定宽度的侧边栏中触发 RenderFlex 溢出。
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: Text(
                              'OrionTV',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                // 侧边栏内容
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.only(top: config.spacing),
                    children: [
                      for (final section in const ['main', 'user']) ...[
                        if (!collapsed)
                          Padding(
                            padding: EdgeInsets.only(
                              bottom: config.spacing / 2,
                              left: config.spacing,
                              right: config.spacing,
                            ),
                            child: Text(
                              section == 'main' ? '主要功能' : '用户',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.darkIcon,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        for (final item
                            in kNavItems.where((i) => i.section == section))
                          _SidebarItem(
                            item: item,
                            config: config,
                            collapsed: collapsed,
                            isActive: location == item.route,
                          ),
                        SizedBox(height: config.spacing * 1.5),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(child: child),
      ],
    );
  }
}

/// 侧边栏单项。
class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    required this.item,
    required this.config,
    required this.collapsed,
    required this.isActive,
  });

  final NavItem item;
  final ResponsiveConfig config;
  final bool collapsed;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    final minTouchTarget = DeviceUtils.minTouchTargetSize(config.deviceType);

    return InkWell(
      onTap: () => _navigateToNavItem(context, item, isActive: isActive),
      borderRadius: BorderRadius.circular(AppRadius.medium),
      child: Container(
        margin: EdgeInsets.symmetric(horizontal: config.spacing / 2),
        padding: EdgeInsets.symmetric(
          horizontal: config.spacing,
          vertical: config.spacing * 0.75,
        ),
        constraints: BoxConstraints(minHeight: minTouchTarget),
        decoration: BoxDecoration(
          color: isActive
              ? AppColors.primary.withValues(alpha: 0.15)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.medium),
        ),
        child: Row(
          children: [
            Icon(
              item.icon,
              size: 20,
              color: isActive ? AppColors.primary : AppColors.textSecondary,
            ),
            if (!collapsed)
              // 用 Expanded + 省略号约束文字宽度：侧边栏宽度固定，
              // 而「设置」等标签在部分字体缩放下可能超出剩余空间，
              // 直接放任会触发 RenderFlex 溢出。
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      color: isActive
                          ? AppColors.primary
                          : AppColors.textSecondary,
                      fontWeight:
                          isActive ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
