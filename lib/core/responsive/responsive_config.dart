import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'device_type.dart';
import 'platform_capabilities.dart';

/// 响应式布局配置。
///
/// 对应原 TS 版 `hooks/useResponsiveLayout.ts` 的 `ResponsiveConfig`。
class ResponsiveConfig {
  const ResponsiveConfig({
    required this.deviceType,
    required this.columns,
    required this.cardWidth,
    required this.cardHeight,
    required this.spacing,
    required this.isPortrait,
    required this.screenWidth,
    required this.screenHeight,
  });

  final DeviceType deviceType;

  /// 网格列数。
  final int columns;

  /// 卡片宽度（逻辑像素）。
  final double cardWidth;

  /// 卡片高度（逻辑像素）。
  final double cardHeight;

  /// 基础间距。
  final double spacing;

  final bool isPortrait;
  final double screenWidth;
  final double screenHeight;

  /// 是否处于电视 / 大屏模式。
  bool get isTv => deviceType == DeviceType.tv;

  /// 是否处于移动端模式。
  bool get isMobile => deviceType == DeviceType.mobile;

  /// 是否处于平板模式。
  bool get isTablet => deviceType == DeviceType.tablet;
}

/// 平台能力 Provider。启动时探测一次。
final platformCapabilitiesProvider = FutureProvider<PlatformCapabilities>(
  (ref) => PlatformCapabilities.detect(),
);

/// 窗口尺寸变化通知器。
///
/// 桌面端拖拽窗口、手机端旋转都会触发 `didChangeMetrics`，
/// 用于让响应式布局跟随窗口尺寸实时更新（对应原版
/// `useResponsiveLayout.ts` 里的 `useWindowDimensions()`）。
class WindowMetricsNotifier extends ChangeNotifier
    with WidgetsBindingObserver {
  WindowMetricsNotifier() {
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeMetrics() => notifyListeners();

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

/// 窗口尺寸变化通知 Provider。
final windowMetricsProvider = Provider<WindowMetricsNotifier>((ref) {
  final notifier = WindowMetricsNotifier();
  ref.onDispose(notifier.dispose);
  return notifier;
});

/// 当前窗口尺寸（逻辑像素）。
final windowSizeProvider = Provider<Size>((ref) {
  // 依赖尺寸变化通知，窗口缩放 / 旋转时重新计算。
  ref.watch(windowMetricsProvider);

  final views = WidgetsBinding.instance.platformDispatcher.views;
  final view = views.isEmpty ? null : views.first;
  return (view?.physicalSize ?? const Size(1280, 720)) /
      (view?.devicePixelRatio ?? 1.0);
});

/// 响应式配置 Provider。
///
/// 宽度变化时自动重建；设备类型判定同时参考平台能力与宽度断点，
/// 修正了原实现中 `Platform.isTV` 被注释掉导致 iPad Pro 横屏误判为 TV 的缺陷。
final responsiveConfigProvider = Provider<ResponsiveConfig>((ref) {
  final capabilities = ref.watch(platformCapabilitiesProvider).value;

  // 通过 platformDispatcher 读取窗口尺寸：无需 BuildContext，
  // 且窗口/旋转变化时会自动触发重建。
  final size = ref.watch(windowSizeProvider);

  final isPortrait = size.height > size.width;

  final deviceType = Breakpoints.fromWidth(
    size.width,
    isTvPlatform: capabilities?.isAndroidTv ?? false,
    // 触屏能力探测失败时按无触摸处理（保守回退到宽度断点）。
    hasTouchscreen: capabilities?.hasTouchscreen ?? false,
  );

  return buildResponsiveConfig(
    deviceType: deviceType,
    width: size.width,
    height: size.height,
    isPortrait: isPortrait,
  );
});

/// 响应式计算的核心逻辑，与 Provider 解耦以便单元测试。
///
/// 对应原 TS 版 `getLayoutConfig()`。
ResponsiveConfig buildResponsiveConfig({
  required DeviceType deviceType,
  required double width,
  required double height,
  required bool isPortrait,
}) {
  final spacing = switch (deviceType) {
    DeviceType.mobile => 8.0,
    DeviceType.tablet => 12.0,
    DeviceType.tv => 16.0,
  };

  int columns;
  double cardWidth;
  double cardHeight;

  switch (deviceType) {
    case DeviceType.mobile:
      columns = isPortrait ? 3 : 4;
      // 使用 flex 布局，卡片可以更大一些来填充空间
      cardWidth = ((width - spacing) / columns) * 0.85;
      cardHeight = cardWidth * 1.2; // 5:6 宽高比
    case DeviceType.tablet:
      columns = isPortrait ? 3 : 4;
      cardWidth = ((width - spacing) / columns) * 0.85;
      cardHeight = cardWidth * 1.4;
    case DeviceType.tv:
      columns = 5;
      cardWidth = 160; // TV 端固定卡片宽度
      cardHeight = 240; // TV 端固定卡片高度
  }

  return ResponsiveConfig(
    deviceType: deviceType,
    columns: columns,
    cardWidth: cardWidth,
    cardHeight: cardHeight,
    spacing: spacing,
    isPortrait: isPortrait,
    screenWidth: width,
    screenHeight: height,
  );
}

/// 便捷 Provider：仅取设备类型。
final deviceTypeProvider = Provider<DeviceType>(
  (ref) => ref.watch(responsiveConfigProvider).deviceType,
);
