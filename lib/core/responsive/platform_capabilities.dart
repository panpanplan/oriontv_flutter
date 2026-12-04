import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';

/// 平台能力探测结果。
class PlatformCapabilities {
  const PlatformCapabilities({
    required this.isAndroidTv,
    required this.isDesktop,
    required this.isWeb,
    required this.isAppleDevice,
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
  );

  /// 探测平台能力。探测失败时退回保守默认值。
  static Future<PlatformCapabilities> detect() async {
    if (kIsWeb) {
      return const PlatformCapabilities(
        isAndroidTv: false,
        isDesktop: false,
        isWeb: true,
        isAppleDevice: false,
      );
    }

    try {
      if (Platform.isAndroid) {
        final info = await DeviceInfoPlugin().androidInfo;
        // leanback 特性仅存在于 Android TV / Google TV 设备
        final isTv = info.systemFeatures.contains('android.software.leanback');
        return PlatformCapabilities(
          isAndroidTv: isTv,
          isDesktop: false,
          isWeb: false,
          isAppleDevice: false,
        );
      }

      if (Platform.isIOS) {
        return const PlatformCapabilities(
          isAndroidTv: false,
          isDesktop: false,
          isWeb: false,
          isAppleDevice: true,
        );
      }

      if (Platform.isMacOS) {
        return const PlatformCapabilities(
          isAndroidTv: false,
          isDesktop: true,
          isWeb: false,
          isAppleDevice: true,
        );
      }

      if (Platform.isWindows || Platform.isLinux) {
        return const PlatformCapabilities(
          isAndroidTv: false,
          isDesktop: true,
          isWeb: false,
          isAppleDevice: false,
        );
      }
    } catch (_) {
      // 探测异常不应阻断启动，退回未知能力
      return _unknown;
    }

    return _unknown;
  }
}
