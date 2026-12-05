import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';

/// 是否为原生桌面平台（macOS / Windows / Linux）。
///
/// [window_manager] 只实现了这三个桌面平台，Android / iOS 上调用其方法
/// 会抛 `MissingPluginException`。因此凡是用到窗口全屏能力的调用点，
/// 都必须先用本判断过滤，否则会中断启动流程或抛未捕获异常。
bool get isDesktopPlatform {
  if (kIsWeb) return false;
  return const [
    TargetPlatform.macOS,
    TargetPlatform.windows,
    TargetPlatform.linux,
  ].contains(defaultTargetPlatform);
}

/// 平台能力探测结果。
class PlatformCapabilities {
  const PlatformCapabilities({
    required this.isAndroidTv,
    required this.isDesktop,
    required this.isWeb,
    required this.isAppleDevice,
    required this.hasTouchscreen,
  });

  /// 是否为 Android TV / Google TV 设备。
  ///
  /// 通过系统特性 `android.software.leanback` 判定 —— 这是 Android TV 的官方标志。
  final bool isAndroidTv;

  /// 是否为桌面平台（Windows / macOS / Linux）。
  final bool isDesktop;

  /// 是否为 Web。
  final bool isWeb;

  /// 是否为 Apple 生态设备（iOS / macOS）。
  final bool isAppleDevice;

  /// 是否具备触摸屏（以触摸作为主要输入方式）。
  ///
  /// Android 通过系统特性 `android.hardware.touchscreen` 判定；iOS 设备一律有触摸；
  /// 桌面端与 Web 视为无触摸（鼠标 + 键盘为主）。
  ///
  /// 该标记用于区分「同为大屏，但输入方式不同」：
  /// 带触摸的平板横屏时应当提供可触摸的导航（侧边栏），
  /// 而不是套用只能靠遥控器操作的 TV 布局。
  final bool hasTouchscreen;

  /// 是否应使用遥控器优先的交互模式。
  ///
  /// 仅 Android TV 走遥控器模式。桌面端虽然也是大屏，
  /// 但以鼠标 + 键盘为主，因此仍按宽屏布局渲染、交互沿用焦点体系。
  bool get prefersRemoteControl => isAndroidTv;

  static const PlatformCapabilities _unknown = PlatformCapabilities(
    isAndroidTv: false,
    isDesktop: false,
    isWeb: false,
    isAppleDevice: false,
    hasTouchscreen: false,
  );

  /// 探测平台能力。探测失败时退回保守默认值。
  static Future<PlatformCapabilities> detect() async {
    if (kIsWeb) {
      return const PlatformCapabilities(
        isAndroidTv: false,
        isDesktop: false,
        isWeb: true,
        isAppleDevice: false,
        hasTouchscreen: false,
      );
    }

    try {
      if (Platform.isAndroid) {
        final info = await DeviceInfoPlugin().androidInfo;
        // leanback 特性仅存在于 Android TV / Google TV 设备
        final isTv = info.systemFeatures.contains('android.software.leanback');
        // touchscreen 特性表示设备具备真实触摸屏（与 faketouch 区分，
        // 后者仅表示「能模拟触摸」，电视盒子等无屏设备也会有）。
        final hasTouch = info.systemFeatures.contains(
          'android.hardware.touchscreen',
        );
        return PlatformCapabilities(
          isAndroidTv: isTv,
          isDesktop: false,
          isWeb: false,
          isAppleDevice: false,
          hasTouchscreen: hasTouch,
        );
      }

      if (Platform.isIOS) {
        return const PlatformCapabilities(
          isAndroidTv: false,
          isDesktop: false,
          isWeb: false,
          isAppleDevice: true,
          hasTouchscreen: true,
        );
      }

      if (Platform.isMacOS) {
        return const PlatformCapabilities(
          isAndroidTv: false,
          isDesktop: true,
          isWeb: false,
          isAppleDevice: true,
          hasTouchscreen: false,
        );
      }

      if (Platform.isWindows || Platform.isLinux) {
        return const PlatformCapabilities(
          isAndroidTv: false,
          isDesktop: true,
          isWeb: false,
          isAppleDevice: false,
          hasTouchscreen: false,
        );
      }
    } catch (_) {
      // 探测异常不应阻断启动，退回未知能力
      return _unknown;
    }

    return _unknown;
  }
}
