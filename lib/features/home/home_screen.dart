import 'package:dpad/dpad.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../core/responsive/device_type.dart';
import '../../core/responsive/responsive_config.dart';
import '../../core/router/app_router.dart';
import '../../core/router/back_handler.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/responsive_navigation.dart';
import '../tv/app_error_state.dart';
import '../tv/tv_focus_widgets.dart';
import '../tv/tv_top_bar.dart';
import 'home_provider.dart';
import 'video_card.dart';

/// 首页。
///
/// 对应原 TS 版 `app/index.tsx`（381 行）。
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  @override
  void initState() {
    super.initState();
    // 首帧后加载数据
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(homeProvider.notifier).fetchInitialData();
    });
  }

  @override
  Widget build(BuildContext context) {
    final homeState = ref.watch(homeProvider);
    final config = ref.watch(responsiveConfigProvider);

    final content = SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // TV 端用统一顶栏导航（首页 / 搜索 / 直播 / 收藏 / 设置），
          // 避免进入子页面后只能靠返回键退回首页的「导航孤岛」。
          if (config.deviceType == DeviceType.tv)
            const TvTopBar(showBack: false)
          else
            _HomeHeader(config: config),
          _CategoryBar(
            categories: homeState.categories,
            selected: homeState.selectedCategory,
            onSelect: (category) =>
                ref.read(homeProvider.notifier).selectCategory(category),
          ),
          Expanded(
            child: _ContentArea(
              state: homeState,
              config: config,
              onLoadMore: () => ref.read(homeProvider.notifier).loadMoreData(),
            ),
          ),
        ],
      ),
    );

    // TV 端不套导航外壳（原版 `app/index.tsx:376-380`）。
    Widget body = content;
    if (config.deviceType != DeviceType.tv) {
      body = ResponsiveNavigation(child: content);
    }

    return Scaffold(
      backgroundColor: AppColors.darkBackground,
      // 首页是导航栈底：系统返回键无处可弹，交给 BackHandler
      // 走「再按一次退出应用」，避免一次误触就丢掉整个应用状态。
      body: BackHandler(child: body),
    );
  }
}

/// 首页顶栏。
///
/// 对应原 TS 版首页顶部的搜索 / 设置 / 收藏 / 登出按钮区。
class _HomeHeader extends StatelessWidget {
  const _HomeHeader({required this.config});

  final ResponsiveConfig config;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: config.spacing * 2,
        vertical: config.spacing,
      ),
      child: Row(
        children: [
          const Text(
            'OrionTV',
            style: TextStyle(
              color: AppColors.darkText,
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
          const Spacer(),
          // TV 端没有导航容器（`ResponsiveNavigation` 在 TV 下直接返回内容），
          // 侧边栏 / 底部 Tab 里的「直播」入口在电视上不存在，
          // 只能放在顶栏 —— 与原版 `app/index.tsx:203` 的 TV 顶栏一致。
          //
          // 平板端的侧边栏已有该入口，手机端按原版隐藏直播，故只给 TV 加。
          if (config.deviceType == DeviceType.tv)
            _HeaderButton(
              icon: LucideIcons.tv,
              label: '直播',
              onPressed: () => AppNav.live(context),
            ),
          _HeaderButton(
            icon: LucideIcons.search,
            label: '搜索',
            onPressed: () => AppNav.search(context),
          ),
          _HeaderButton(
            icon: LucideIcons.heart,
            label: '收藏',
            onPressed: () => AppNav.favorites(context),
          ),
          _HeaderButton(
            icon: LucideIcons.settings,
            label: '设置',
            onPressed: () => AppNav.settings(context),
          ),
        ],
      ),
    );
  }
}

/// 顶栏按钮。
class _HeaderButton extends StatelessWidget {
  const _HeaderButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TvFocusCard(
      onSelect: onPressed,
      style: const TvFocusStyle(scale: 1.1),
      child: Semantics(
        label: label,
        button: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Icon(icon, color: AppColors.darkText, size: 22),
        ),
      ),
    );
  }
}

/// 分类导航条。
class _CategoryBar extends StatelessWidget {
  const _CategoryBar({
    required this.categories,
    required this.selected,
    required this.onSelect,
  });

  final List<HomeCategory> categories;
  final HomeCategory selected;
  final ValueChanged<HomeCategory> onSelect;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: categories.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final category = categories[index];
          final isSelected = category.title == selected.title;

          return TvFocusCard(
            onSelect: () => onSelect(category),
            style: const TvFocusStyle(scale: 1.06),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: isSelected
                    ? AppColors.primary.withValues(alpha: 0.2)
                    : Colors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(AppRadius.medium),
                border: Border.all(
                  color: isSelected
                      ? AppColors.primary
                      : Colors.white.withValues(alpha: 0.1),
                ),
              ),
              child: Text(
                category.title,
                style: TextStyle(
                  color: isSelected ? AppColors.primary : AppColors.darkText,
                  fontSize: 14,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// 内容区域。
class _ContentArea extends ConsumerStatefulWidget {
  const _ContentArea({
    required this.state,
    required this.config,
    required this.onLoadMore,
  });

  final HomeState state;
  final ResponsiveConfig config;
  final VoidCallback onLoadMore;

  @override
  ConsumerState<_ContentArea> createState() => _ContentAreaState();
}

class _ContentAreaState extends ConsumerState<_ContentArea> {
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  /// 触底加载更多。
  ///
  /// 对应原 TS 版 `LOAD_MORE_THRESHOLD = 200` 的预加载阈值。
  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 200) {
      widget.onLoadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;

    if (state.loading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }

    if (state.error != null) {
      return AppErrorState(
        message: state.error!,
        onRetry: () => ref.read(homeProvider.notifier).fetchInitialData(),
      );
    }

    if (state.contentData.isEmpty) {
      return const Center(
        child: Text(
          '暂无内容',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 15),
        ),
      );
    }

    final columns = widget.config.columns;

    return Column(
      children: [
        Expanded(
          child: DpadRegion(
            memoryKey: 'home/grid',
            child: GridView.builder(
              controller: _scrollController,
              padding: EdgeInsets.all(widget.config.spacing),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                mainAxisSpacing: widget.config.spacing,
                crossAxisSpacing: widget.config.spacing,
                childAspectRatio: widget.config.cardWidth / widget.config.cardHeight,
              ),
              itemCount: state.contentData.length,
              itemBuilder: (context, index) {
                final item = state.contentData[index];
                return VideoCard(
                  entry: index == 0,
                  id: item.id,
                  source: item.source,
                  title: item.title,
                  poster: item.poster,
                  year: item.year,
                  rate: item.rate,
                  sourceName: item.sourceName,
                  progress: item.progress,
                  playTime: item.playTime ?? 0,
                  episodeIndex: item.episodeIndex,
                  totalEpisodes: item.totalEpisodes,
                  width: widget.config.cardWidth,
                  height: widget.config.cardHeight,
                );
              },
            ),
          ),
        ),
        if (state.loadMoreError != null)
          _LoadMoreErrorFooter(
            message: state.loadMoreError!,
            onRetry: () => ref.read(homeProvider.notifier).retryLoadMore(),
          ),
      ],
    );
  }
}

/// 分页加载失败时的底部重试条。
///
/// 保留已展示的列表，仅在底部提示错误并提供可聚焦的重试按钮
/// （[TvFocusCard] 包裹，遥控器中心键可激活）。
class _LoadMoreErrorFooter extends StatelessWidget {
  const _LoadMoreErrorFooter({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 12),
      alignment: Alignment.center,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            message,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 14,
            ),
          ),
          const SizedBox(width: 12),
          TvFocusCard(
            style: const TvFocusStyle(scale: 1.05, borderWidth: 2),
            onSelect: onRetry,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppRadius.medium),
                border: Border.all(color: AppColors.primary),
              ),
              child: const Text(
                '重试',
                style: TextStyle(color: AppColors.primary, fontSize: 14),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
