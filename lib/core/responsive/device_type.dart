/// 设备类型定义。
///
/// 对应原 TS 版 `utils/DeviceUtils.ts` 与 `hooks/useResponsiveLayout.ts`。
library;

enum DeviceType {
  /// 手机（触摸交互为主）
  mobile,

  /// 平板（触摸 + 键盘，横竖屏自适应）
  tablet,

  /// 电视 / 桌面大屏（遥控器或鼠标指针交互，10 英尺体验）
  tv,
}

/// 响应式断点。与原 TS 版 `BREAKPOINTS` 保持一致。
class Breakpoints {
  const Breakpoints._();

  static const int tabletMin = 768;
  static const int tvMin = 1024;

  /// 按宽度推断设备类型。
  ///
  /// [isTvPlatform] 为 true 时强制判定为 [DeviceType.tv]。
  ///
  /// 与原实现的关键差异：原 `DeviceUtils.getDeviceType()` 把 `Platform.isTV`
  /// 注释掉了、纯靠宽度判断，导致 1366pt 宽的 iPad Pro 横屏被误判为 TV；
  /// 而 `useResponsiveLayout.ts` 又保留了 `Platform.isTV`，两套判断互相矛盾。
  /// 这里改为「平台能力探测 + 宽度断点」双重判断：
  /// 真正的 TV 平台一定是 tv；宽屏桌面（≥1024）按 tv 处理以获得大屏布局；
  /// 其余按宽度落到 tablet / mobile。
  static DeviceType fromWidth(double width, {required bool isTvPlatform}) {
    if (isTvPlatform) return DeviceType.tv;
    if (width >= tvMin) return DeviceType.tv;
    if (width >= tabletMin) return DeviceType.tablet;
    return DeviceType.mobile;
  }
}

/// 尺寸与比例相关的工具集。
///
/// 对应原 TS 版 `utils/DeviceUtils.ts`（138 行）。
class DeviceUtils {
  const DeviceUtils._();

  /// 最小可点击目标尺寸。
  static double minTouchTargetSize(DeviceType deviceType) {
    switch (deviceType) {
      case DeviceType.mobile:
        return 44; // iOS HIG 最小值
      case DeviceType.tablet:
        return 48; // Material Design 最小值
      case DeviceType.tv:
        return 60; // TV 优化
    }
  }

  /// 按设备类型缩放字号。
  static double optimalFontSize(DeviceType deviceType, double baseSize) {
    final scaleFactor = switch (deviceType) {
      DeviceType.mobile => 1.0,
      DeviceType.tablet => 1.1,
      DeviceType.tv => 1.25,
    };
    return (baseSize * scaleFactor).roundToDouble();
  }

  /// 按设备类型缩放间距。
  static double optimalSpacing(DeviceType deviceType, double baseSpacing) {
    final scaleFactor = switch (deviceType) {
      DeviceType.mobile => 0.8,
      DeviceType.tablet => 1.0,
      DeviceType.tv => 1.5,
    };
    return (baseSpacing * scaleFactor).roundToDouble();
  }

  /// 按设备类型缩放动画时长。TV 端稍慢，更贴合 10 英尺体验。
  static Duration animationDuration(DeviceType deviceType, Duration baseDuration) {
    final scaleFactor = switch (deviceType) {
      DeviceType.mobile => 1.0,
      DeviceType.tablet => 1.0,
      DeviceType.tv => 1.2,
    };
    return Duration(
      milliseconds: (baseDuration.inMilliseconds * scaleFactor).round(),
    );
  }

  /// 计算网格的安全列数：不超过 [preferredColumns]，且保证卡片不小于最小宽度。
  static int safeColumnCount(
    DeviceType deviceType,
    double screenWidth,
    int preferredColumns,
  ) {
    final minCardWidth = switch (deviceType) {
      DeviceType.mobile => 120.0,
      DeviceType.tablet => 140.0,
      DeviceType.tv => 160.0,
    };
    final maxColumns = (screenWidth / minCardWidth).floor();
    return preferredColumns < maxColumns ? preferredColumns : maxColumns;
  }

  /// 是否支持触摸交互。
  static bool supportsTouchInteraction(DeviceType deviceType) =>
      deviceType != DeviceType.tv;

  /// 是否支持遥控器交互。
  static bool supportsRemoteControlInteraction(DeviceType deviceType) =>
      deviceType == DeviceType.tv;
}
