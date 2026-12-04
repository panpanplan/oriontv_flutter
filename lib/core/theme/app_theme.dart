import 'package:flutter/material.dart';

/// 应用配色。
///
/// 对应原 TS 版 `constants/Colors.ts`，并补充了原 `utils/ResponsiveStyles.ts`
/// 中散落的硬编码色值（#1c1c1e / #2c2c2e / #ccc / #fff）。
class AppColors {
  const AppColors._();

  // --- 亮色模式 ---
  static const Color lightText = Color(0xFF11181C);
  static const Color lightBackground = Color(0xFFFFFFFF);
  static const Color lightIcon = Color(0xFF687076);
  static const Color lightBorder = Color(0xFFE5E5E5);

  // --- 暗色模式（原项目 userInterfaceStyle: "dark"，为主视觉）---
  static const Color darkText = Color(0xFFECEDEE);
  static const Color darkBackground = Color(0xFF151718);
  static const Color darkIcon = Color(0xFF9BA1A6);
  static const Color darkBorder = Color(0xFF333333);

  /// 品牌主色（深色模式下的 primary）。
  static const Color primary = Color(0xFF00BB5E);

  /// 链接 / 强调色。
  static const Color link = Color(0xFF0A7EA4);

  /// 卡片背景（对应 ResponsiveStyles 的 #1c1c1e）。
  static const Color cardBackground = Color(0xFF1C1C1E);

  /// 输入框背景（对应 ResponsiveStyles 的 #2c2c2e）。
  static const Color inputBackground = Color(0xFF2C2C2E);

  /// 次要文字（对应 ResponsiveStyles 的 #ccc）。
  static const Color textSecondary = Color(0xFFCCCCCC);

  /// 遮罩层背景。
  static const Color scrim = Color(0xCC000000);

  /// 焦点描边色。
  static const Color focusRing = primary;
}

/// 圆角尺寸。
class AppRadius {
  const AppRadius._();

  static const double small = 6;
  static const double medium = 10;
  static const double large = 12;
}

/// 应用主题。
class AppTheme {
  const AppTheme._();

  static ThemeData get dark {
    final base = ThemeData.dark(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: AppColors.darkBackground,
      colorScheme: base.colorScheme.copyWith(
        primary: AppColors.primary,
        surface: AppColors.cardBackground,
        onSurface: AppColors.darkText,
        secondary: AppColors.link,
      ),
      textTheme: _textTheme(AppColors.darkText),
      dividerColor: AppColors.darkBorder,
      splashFactory: InkRipple.splashFactory,
      focusColor: AppColors.primary.withValues(alpha: 0.12),
      highlightColor: AppColors.primary.withValues(alpha: 0.08),
      pageTransitionsTheme: _pageTransitions,
    );
  }

  static ThemeData get light {
    final base = ThemeData.light(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: AppColors.lightBackground,
      colorScheme: base.colorScheme.copyWith(
        primary: AppColors.primary,
        surface: AppColors.lightBackground,
        onSurface: AppColors.lightText,
        secondary: AppColors.link,
      ),
      textTheme: _textTheme(AppColors.lightText),
      dividerColor: AppColors.lightBorder,
      splashFactory: InkRipple.splashFactory,
      focusColor: AppColors.primary.withValues(alpha: 0.12),
      highlightColor: AppColors.primary.withValues(alpha: 0.08),
      pageTransitionsTheme: _pageTransitions,
    );
  }

  /// 页面切换动画：淡入淡出。
  ///
  /// 默认主题在 macOS / Android 上使用 ZoomPageTransitionsBuilder
  /// （整页缩放 + 大幅横向滑动），TV / 桌面场景动静过大；
  /// 统一改为短促的淡入淡出，与原 RN 版 Stack 导航的观感一致。
  static const PageTransitionsTheme _pageTransitions = PageTransitionsTheme(
    builders: {
      TargetPlatform.android: _FadePageTransitionsBuilder(),
      TargetPlatform.iOS: _FadePageTransitionsBuilder(),
      TargetPlatform.macOS: _FadePageTransitionsBuilder(),
      TargetPlatform.windows: _FadePageTransitionsBuilder(),
      TargetPlatform.linux: _FadePageTransitionsBuilder(),
      TargetPlatform.fuchsia: _FadePageTransitionsBuilder(),
    },
  );

  /// 文本样式。
  ///
  /// 对应原 TS 版 `constants/TextStyles.ts` 的 `textStyles(scale, linkColor)`。
  /// 原实现通过 `scale` 缩放字号，这里由调用方按设备类型传入。
  static TextTheme _textTheme(Color textColor) => TextTheme(
        bodyLarge: TextStyle(fontSize: 16, height: 1.5, color: textColor),
        bodyMedium: TextStyle(fontSize: 14, height: 1.5, color: textColor),
        titleLarge: TextStyle(
          fontSize: 32,
          fontWeight: FontWeight.bold,
          height: 1.0,
          color: textColor,
        ),
        titleMedium: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.bold,
          height: 1.0,
          color: textColor,
        ),
        labelLarge: TextStyle(fontSize: 16, height: 1.875, color: textColor),
      );
}

/// 纯淡入淡出的页面切换（无位移、无缩放）。
class _FadePageTransitionsBuilder extends PageTransitionsBuilder {
  const _FadePageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
      child: child,
    );
  }

  @override
  Duration get transitionDuration => const Duration(milliseconds: 180);
}
