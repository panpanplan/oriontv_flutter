import 'package:dpad/dpad.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// TV 焦点效果配置。
///
/// 对应原 TS 版 `components/VideoCard.tv.tsx:83-100` 的焦点缩放动画
/// （spring 动画到 1.05）与 `hooks/useAnimation.ts` 的统一焦点样式。
///
/// 桌面端（无触摸 + 大屏，会被判定为 `DeviceType.tv`）也走这套效果：
/// 此时 [TvFocusCard] 还会响应鼠标 hover，给出与聚焦一致的高亮反馈，
/// 避免桌面用户移动鼠标时看不到任何反馈。
class TvFocusStyle {
  const TvFocusStyle({
    this.scale = 1.08,
    this.borderWidth = 3.0,
    this.borderColor = AppColors.focusRing,
    this.glow = true,
    this.glowBlurRadius = 18.0,
    this.glowSpreadRadius = 2.0,
    this.glowOpacity = 0.5,
    this.duration = const Duration(milliseconds: 150),
    this.curve = Curves.easeOutCubic,
  });

  /// 聚焦 / hover 时的放大倍率。
  final double scale;

  /// 聚焦描边宽度。
  final double borderWidth;

  /// 聚焦描边颜色。
  final Color borderColor;

  /// 是否在聚焦 / hover 时绘制外发光。
  final bool glow;

  /// 外发光模糊半径。
  final double glowBlurRadius;

  /// 外发光扩散半径。
  final double glowSpreadRadius;

  /// 外发光峰值透明度（0.0 – 1.0）。
  final double glowOpacity;

  /// 动画时长。
  final Duration duration;

  /// 动画曲线。
  final Curve curve;
}

/// TV 风格的可聚焦卡片。
///
/// 替代原 TS 版中手写的 `onFocus` / `onBlur` + `Animated` 缩放逻辑。
/// 聚焦效果通过 [DpadFocusable.builder] 自定义渲染，叠加缩放、描边与外发光；
/// 同时监听鼠标 hover，让桌面端在鼠标移入时也获得同样的高亮反馈。
class TvFocusCard extends StatefulWidget {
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
  /// 参数为 true 表示获得焦点。对应原 TS 版里手写的 `onFocus` / `onBlur`。
  final ValueChanged<bool>? onFocusChange;

  /// 焦点节点的调试标签（用于测试与调试输出）。
  final String? debugLabel;

  @override
  State<TvFocusCard> createState() => _TvFocusCardState();
}

class _TvFocusCardState extends State<TvFocusCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) {
        if (!_hovered) setState(() => _hovered = true);
      },
      onExit: (_) {
        if (_hovered) setState(() => _hovered = false);
      },
      child: DpadFocusable(
        autofocus: widget.autofocus,
        entry: widget.entry,
        onSelect: widget.onSelect,
        onLongSelect: widget.onLongSelect,
        onFocusChange: widget.onFocusChange,
        debugLabel: widget.debugLabel,
        builder: (BuildContext context, DpadFocusState state, Widget child) {
          // 聚焦或鼠标 hover 都视为高亮；按下态（pressed）保留给中心键按住时的
          // "压下"反馈，优先于 hover。
          final bool active = state.focused || _hovered;
          final TvFocusStyle s = widget.style;
          final double targetScale = state.pressed
              ? (1.0 + (s.scale - 1.0) * 0.5)
              : active
                  ? s.scale
                  : 1.0;
          const BorderRadius radius = BorderRadius.all(
            Radius.circular(AppRadius.medium),
          );
          final int borderAlpha = active ? 255 : 0;
          return AnimatedScale(
            scale: targetScale,
            duration: s.duration,
            curve: s.curve,
            child: AnimatedContainer(
              duration: s.duration,
              curve: s.curve,
              decoration: BoxDecoration(
                borderRadius: radius,
                boxShadow: (active && s.glow)
                    ? <BoxShadow>[
                        BoxShadow(
                          color: s.borderColor.withAlpha(
                            (s.glowOpacity.clamp(0.0, 1.0) * 255).round(),
                          ),
                          blurRadius: s.glowBlurRadius,
                          spreadRadius: s.glowSpreadRadius,
                        ),
                      ]
                    : const <BoxShadow>[],
              ),
              foregroundDecoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(
                  color: s.borderColor.withAlpha(borderAlpha),
                  width: s.borderWidth,
                ),
              ),
              child: Padding(padding: widget.padding, child: child),
            ),
          );
        },
        child: widget.child,
      ),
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
