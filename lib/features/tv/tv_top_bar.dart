import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_theme.dart';
import 'tv_focus_widgets.dart';

/// TV 端统一顶栏：返回按钮 + 全局页面导航（首页 / 搜索 / 直播 / 收藏 / 设置）。
///
/// TV 布局没有侧边栏 / 底部 Tab（见 `ResponsiveNavigation`），如果只在首页
/// 放导航入口，进入搜索 / 直播等页面后就只能靠返回键逐级退回首页才能切换，
/// 形成「导航孤岛」。所有 TV 页面顶部统一渲染本组件，即可在各功能页之间直达。
///
/// 导航项之间用 `go` 替换导航栈（标签切换语义），避免栈越积越深；返回按钮
/// 仅在非首页显示，调用 [AppNav.back]。
class TvTopBar extends ConsumerWidget {
  const TvTopBar({
    super.key,
    this.showBack = true,
    this.autofocus = false,
  });

  /// 是否显示返回按钮（首页应设为 false）。
  final bool showBack;

  /// 是否让顶栏的第一个可聚焦项 `autofocus`。
  ///
  /// 当页面没有其它更合适的初始焦点目标（如卡片网格的第一项）时传 true，
  /// 保证遥控器进入页面就有落点。
  final bool autofocus;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String current = ref.watch(currentRouteProvider);

    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          if (showBack) ...[
            _TvTopBarButton(
              icon: Icons.arrow_back_rounded,
              label: '返回',
              autofocus: autofocus,
              onSelect: () => AppNav.back(context),
            ),
            const SizedBox(width: 12),
            Container(width: 1, height: 28, color: AppColors.darkBorder),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Row(
              children: [
                for (int i = 0; i < kTvNavItems.length; i++) ...[
                  _TvTopBarButton(
                    icon: kTvNavItems[i].icon,
                    label: kTvNavItems[i].label,
                    selected: current == kTvNavItems[i].path,
                    // 无返回按钮（首页）时，让"首页"项成为初始焦点。
                    autofocus: autofocus && !showBack && i == 0,
                    onSelect: () {
                      if (current != kTvNavItems[i].path) {
                        context.go(kTvNavItems[i].path);
                      }
                    },
                  ),
                  if (i != kTvNavItems.length - 1) const SizedBox(width: 8),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// TV 全局导航项（首页 / 搜索 / 直播 / 收藏 / 设置）。
///
/// 同时被 [TvTopBar] 顶栏与菜单键呼出的全局导航面板复用。
class TvNavItem {
  const TvNavItem(this.icon, this.label, this.path);

  final IconData icon;
  final String label;
  final String path;
}

/// TV 全局导航项清单（顺序即顶栏 / 菜单中的显示顺序）。
const List<TvNavItem> kTvNavItems = <TvNavItem>[
  TvNavItem(Icons.home_rounded, '首页', AppRouter.home),
  TvNavItem(Icons.search_rounded, '搜索', AppRouter.search),
  TvNavItem(Icons.live_tv_rounded, '直播', AppRouter.live),
  TvNavItem(Icons.favorite_rounded, '收藏', AppRouter.favorites),
  TvNavItem(Icons.settings_rounded, '设置', AppRouter.settings),
];

class _TvTopBarButton extends StatelessWidget {
  const _TvTopBarButton({
    required this.icon,
    required this.label,
    required this.onSelect,
    this.selected = false,
    this.autofocus = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onSelect;
  final bool selected;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final Color color = selected ? AppColors.primary : AppColors.darkText;
    return TvFocusCard(
      autofocus: autofocus,
      style: const TvFocusStyle(scale: 1.1),
      onSelect: onSelect,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.primary.withValues(alpha: 0.15)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.medium),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 15,
                fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
