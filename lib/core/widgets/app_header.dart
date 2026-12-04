import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../responsive/device_type.dart';
import '../responsive/responsive_config.dart';
import '../theme/app_theme.dart';
import '../../features/tv/tv_focus_widgets.dart';

/// 顶部页头。
///
/// 对应原 TS 版 `components/navigation/ResponsiveHeader.tsx`（135 行）。
///
/// TV 端不显示页头（原版直接返回 null），使用页面内导航。
class AppHeader extends ConsumerWidget {
  const AppHeader({
    super.key,
    this.title,
    this.showBackButton = false,
    this.actions = const [],
    this.onBack,
  });

  /// 标题。
  final String? title;

  /// 是否显示返回按钮。
  final bool showBackButton;

  /// 右侧操作区。
  final List<Widget> actions;

  /// 自定义返回行为。默认使用 GoRouter 的返回。
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(responsiveConfigProvider);
    if (config.deviceType == DeviceType.tv) {
      return const SizedBox.shrink();
    }

    final minTouchTarget = DeviceUtils.minTouchTargetSize(config.deviceType);

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.cardBackground,
        border: Border(
          bottom: BorderSide(color: AppColors.darkBorder, width: 1),
        ),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: config.spacing,
          vertical: config.spacing * 0.75,
        ),
        child: Row(
          children: [
            SizedBox(
              width: minTouchTarget + config.spacing,
              child: showBackButton
                  ? TvFocusCard(
                      onSelect: () => _handleBack(context),
                      child: SizedBox(
                        width: minTouchTarget,
                        height: minTouchTarget,
                        child: const Icon(
                          LucideIcons.arrowLeft,
                          color: AppColors.darkText,
                          size: 20,
                        ),
                      ),
                    )
                  : null,
            ),
            Expanded(
              child: Text(
                title ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.darkText,
                  fontSize: DeviceUtils.optimalFontSize(
                    config.deviceType,
                    config.deviceType == DeviceType.mobile ? 18 : 20,
                  ),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            SizedBox(
              width: minTouchTarget + config.spacing,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: actions,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _handleBack(BuildContext context) {
    if (onBack != null) {
      onBack!();
      return;
    }
    final router = GoRouter.of(context);
    if (router.canPop()) {
      router.pop();
    } else {
      router.go('/');
    }
  }
}
