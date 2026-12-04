import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../../features/tv/tv_focus_widgets.dart';

/// 按钮样式变体。
///
/// 对应原 TS 版 `components/StyledButton.tsx` 的 `variant`。
enum StyledButtonVariant {
  /// 默认：灰底。
  defaultStyle,

  /// 主要：透明底，聚焦时填充主色。
  primary,

  /// 幽灵：完全透明，仅聚焦时显示浅色底。
  ghost,
}

/// 统一样式按钮。
///
/// 对应原 TS 版 `components/StyledButton.tsx`（145 行）。
///
/// 焦点效果由 [TvFocusCard]（dpad）提供，替代原版手写的
/// `onFocus` / `onBlur` + `Animated` 缩放。
class StyledButton extends StatelessWidget {
  const StyledButton({
    super.key,
    this.text,
    this.child,
    this.onPressed,
    this.variant = StyledButtonVariant.defaultStyle,
    this.isSelected = false,
    this.autofocus = false,
    this.entry = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    this.style,
    this.textStyle,
  });

  /// 按钮文字。与 [child] 二选一。
  final String? text;

  /// 自定义内容（图标等）。优先于 [text]。
  final Widget? child;

  final VoidCallback? onPressed;
  final StyledButtonVariant variant;

  /// 是否为选中态。
  final bool isSelected;

  /// 是否自动获得焦点（TV 端）。
  final bool autofocus;

  /// 是否为区域的进入焦点目标。
  final bool entry;

  final EdgeInsetsGeometry padding;
  final TextStyle? textStyle;

  /// 覆盖内边距与最小尺寸。
  final BoxConstraints? style;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;

    final button = Container(
      padding: padding,
      constraints: style,
      decoration: BoxDecoration(
        color: _backgroundColor,
        borderRadius: BorderRadius.circular(AppRadius.medium),
        border: Border.all(color: _borderColor, width: 2),
      ),
      child: Center(
        child: child ??
            Text(
              text ?? '',
              style: textStyle ??
                  TextStyle(
                    color: _textColor,
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
            ),
      ),
    );

    return TvFocusCard(
      onSelect: enabled ? onPressed : null,
      autofocus: autofocus,
      entry: entry,
      style: const TvFocusStyle(scale: 1.0),
      child: Opacity(opacity: enabled ? 1 : 0.5, child: button),
    );
  }

  Color get _backgroundColor {
    if (isSelected) return AppColors.primary;
    switch (variant) {
      case StyledButtonVariant.defaultStyle:
        return AppColors.darkBorder;
      case StyledButtonVariant.primary:
      case StyledButtonVariant.ghost:
        return Colors.transparent;
    }
  }

  Color get _borderColor {
    if (isSelected) return AppColors.primary;
    return Colors.transparent;
  }

  Color get _textColor {
    if (isSelected) return AppColors.darkBackground;
    return AppColors.darkText;
  }
}
