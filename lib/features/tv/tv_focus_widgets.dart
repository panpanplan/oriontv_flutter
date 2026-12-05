import 'package:dpad/dpad.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// TV 焦点效果配置。
///
/// 对应原 TS 版 `components/VideoCard.tv.tsx:83-100` 的焦点缩放动画
/// （spring 动画到 1.05）与 `hooks/useAnimation.ts` 的统一焦点样式。
class TvFocusStyle {
  const TvFocusStyle({
    this.scale = 1.05,
    this.borderWidth = 2.5,
    this.borderColor = AppColors.focusRing,
    this.duration = const Duration(milliseconds: 120),
    this.curve = Curves.easeOutCubic,
  });

  /// 聚焦时的放大倍率。
  final double scale;

  /// 聚焦描边宽度。
  final double borderWidth;

  /// 聚焦描边颜色。
  final Color borderColor;

  /// 动画时长。
  final Duration duration;

  /// 动画曲线。
  final Curve curve;
}

/// TV 风格的可聚焦卡片。
///
/// 替代原 TS 版中手写的 `onFocus` / `onBlur` + `Animated` 缩放逻辑。
/// 聚焦效果由 [DpadFocusable] 的 [DpadScaleEffect] 与 [DpadBorderEffect] 提供。
class TvFocusCard extends StatelessWidget {
  const TvFocusCard({
    super.key,
    required this.child,
    this.onSelect,
    this.onLongSelect,
    this.style = const TvFocusStyle(),
    this.autofocus = false,
    this.entry = false,
    this.padding = EdgeInsets.zero,
    this.onFocusChange,
    this.debugLabel,
  });

  final Widget child;
  final VoidCallback? onSelect;
  final VoidCallback? onLongSelect;
  final TvFocusStyle style;
  final bool autofocus;

  /// 是否为区域的进入焦点目标。
  final bool entry;

  final EdgeInsetsGeometry padding;

  /// 获得 / 失去焦点时的回调。
  ///
  /// 参数为 true 表示获得焦点。对应原 TS 版里手写的
  /// `onFocus` / `onBlur`。
  final ValueChanged<bool>? onFocusChange;

  /// 焦点节点的调试标签（用于测试与调试输出）。
  final String? debugLabel;

  @override
  Widget build(BuildContext context) {
    return DpadFocusable(
      autofocus: autofocus,
      entry: entry,
      onSelect: onSelect,
      onLongSelect: onLongSelect,
      onFocusChange: onFocusChange,
      debugLabel: debugLabel,
      effects: [
        DpadScaleEffect(
          scale: style.scale,
          duration: style.duration,
          curve: style.curve,
        ),
        DpadBorderEffect(
          color: style.borderColor,
          width: style.borderWidth,
          borderRadius: const BorderRadius.all(
            Radius.circular(AppRadius.medium),
          ),
          duration: style.duration,
        ),
      ],
      child: Padding(padding: padding, child: child),
    );
  }
}

/// TV 风格的焦点区域。
///
/// 对应原 TS 版中 `DpadRegion` 的使用场景：把屏幕划分为互不干扰的导航区，
/// 区域内焦点先在内部循环，越界后才流向外部。
class TvFocusRegion extends StatelessWidget {
  const TvFocusRegion({
    super.key,
    required this.child,
    this.memoryKey,
    this.verticalEdge = DpadEdgeBehavior.leave,
    this.horizontalEdge = DpadEdgeBehavior.leave,
  });

  final Widget child;

  /// 稳定的记忆键。用于在子树重建（如标签切换）后保留焦点位置。
  final String? memoryKey;

  final DpadEdgeBehavior verticalEdge;
  final DpadEdgeBehavior horizontalEdge;

  @override
  Widget build(BuildContext context) {
    return DpadRegion(
      memoryKey: memoryKey,
      verticalEdge: verticalEdge,
      horizontalEdge: horizontalEdge,
      child: child,
    );
  }
}
