import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// 居中模态层。
///
/// 对应原 TS 版中 React Native 的 `<Modal transparent>`：
/// 半透明遮罩 + 居中卡片。用于登录、更新、远程输入三类弹窗。
///
/// 需要放在 [Stack] 中（内部用 [SizedBox.expand] 铺满，
/// 不能用 [Positioned] —— ParentDataWidget 必须直接位于 Stack 之下）。
class AppModal extends StatelessWidget {
  const AppModal({
    super.key,
    required this.visible,
    required this.child,
    this.onClose,
    this.scrimColor = const Color(0xB3000000),
    this.width,
    this.maxWidth = 400,
    this.padding = const EdgeInsets.all(24),
  });

  /// 是否可见。
  final bool visible;

  /// 弹窗内容。
  final Widget child;

  /// 点击遮罩时的回调。
  final VoidCallback? onClose;

  /// 遮罩颜色。
  final Color scrimColor;

  /// 卡片宽度。为 null 时按 [maxWidth] 自适应。
  final double? width;

  /// 卡片最大宽度。
  final double maxWidth;

  /// 卡片内边距。
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    if (!visible) return const SizedBox.shrink();

    return SizedBox.expand(
      child: GestureDetector(
        onTap: onClose,
        behavior: HitTestBehavior.opaque,
        child: ColoredBox(
          color: scrimColor,
          child: Center(
            // 拦截卡片内的点击，避免冒泡到遮罩导致关闭。
            child: GestureDetector(
              onTap: () {},
              child: Container(
                width: width,
                constraints: BoxConstraints(maxWidth: maxWidth),
                padding: padding,
                decoration: BoxDecoration(
                  color: AppColors.cardBackground,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 右侧滑出面板。
///
/// 对应原 TS 版 `SourceSelectionModal` / `EpisodeSelectionModal` /
/// `SpeedSelectionModal` 共用的 `modalContainer` + `modalContent` 结构。
///
/// 需要放在 [Stack] 中。
class AppSidePanel extends StatelessWidget {
  const AppSidePanel({
    super.key,
    required this.visible,
    required this.title,
    required this.child,
    this.width = 600,
    this.padding = const EdgeInsets.all(20),
    this.onClose,
    this.scrimColor = const Color(0x66000000),
  });

  final bool visible;
  final String title;
  final Widget child;
  final double width;
  final EdgeInsetsGeometry padding;

  /// 点击遮罩空白处时的回调（用于关闭面板）。
  final VoidCallback? onClose;

  /// 遮罩颜色。
  final Color scrimColor;

  @override
  Widget build(BuildContext context) {
    if (!visible) return const SizedBox.shrink();

    return SizedBox.expand(
      // 遮罩层：点击空白处关闭面板
      child: GestureDetector(
        onTap: onClose,
        behavior: HitTestBehavior.opaque,
        child: ColoredBox(
          color: scrimColor,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              // 拦截面板内点击，避免冒泡到遮罩导致关闭
              GestureDetector(
                onTap: () {},
                child: Container(
                  width: width,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.85),
                  ),
                  padding: padding,
                  child: Column(
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Expanded(child: child),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
