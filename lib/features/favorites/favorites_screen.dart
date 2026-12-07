import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/responsive/device_type.dart';
import '../../core/responsive/responsive_config.dart';
import '../../core/router/back_handler.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/responsive_navigation.dart';
import '../home/video_card.dart';
import '../tv/app_error_state.dart';
import '../tv/tv_top_bar.dart';
import 'favorites_provider.dart';

/// 我的收藏页。
///
/// 对应原 TS 版 `app/favorites.tsx`（107 行）。
class FavoritesScreen extends ConsumerStatefulWidget {
  const FavoritesScreen({super.key});

  @override
  ConsumerState<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends ConsumerState<FavoritesScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(favoritesProvider.notifier).fetchFavorites();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(favoritesProvider);
    final config = ref.watch(responsiveConfigProvider);

    final content = Padding(
      padding: EdgeInsets.only(
        top: config.deviceType == DeviceType.tv ? config.spacing * 2 : 0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (config.deviceType == DeviceType.tv)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: config.spacing * 1.5),
              child: Text(
                '我的收藏',
                style: TextStyle(
                  fontSize: switch (config.deviceType) {
                    DeviceType.mobile => 24,
                    DeviceType.tablet => 28,
                    DeviceType.tv => 32,
                  },
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),
          Expanded(child: _buildContent(config, state)),
        ],
      ),
    );

    // TV 端：统一顶栏导航 + 内容区；不套导航外壳（原版 `favorites.tsx:90-92`）。
    Widget body;
    if (config.deviceType == DeviceType.tv) {
      body = Column(
        children: [
          const TvTopBar(showBack: true),
          Expanded(child: content),
        ],
      );
    } else {
      body = ResponsiveNavigation(
        child: Column(
          children: [
            const AppHeader(title: '我的收藏', showBackButton: true),
            Expanded(child: content),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.darkBackground,
      // 系统返回键：能退上一页就退，退无可退时走「再按一次退出应用」。
      body: BackHandler(child: body),
    );
  }

  /// 内容区：加载中 / 出错 / 空态 / 收藏网格。
  Widget _buildContent(ResponsiveConfig config, FavoritesState state) {
    if (state.loading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }

    if (state.error != null) {
      return AppErrorState(
        message: state.error!,
        onRetry: () => ref.read(favoritesProvider.notifier).fetchFavorites(),
      );
    }

    if (state.items.isEmpty) {
      return const Center(
        child: Text(
          '暂无收藏',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 15),
        ),
      );
    }

    return GridView.builder(
      padding: EdgeInsets.all(config.spacing),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: config.columns,
        mainAxisSpacing: config.spacing,
        crossAxisSpacing: config.spacing,
        childAspectRatio: config.cardWidth / config.cardHeight,
      ),
      itemCount: state.items.length,
      itemBuilder: (context, index) {
        final item = state.items[index];
        final favorite = item.favorite;
        return VideoCard(
          entry: index == 0,
          id: item.id,
          source: item.source,
          title: favorite.title,
          poster: favorite.cover,
          year: favorite.year,
          sourceName: favorite.sourceName,
          episodeIndex: 1,
          progress: 0,
          width: config.cardWidth,
          height: config.cardHeight,
        );
      },
    );
  }
}
