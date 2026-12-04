import 'package:flutter_test/flutter_test.dart';
import 'package:oriontv_flutter/core/responsive/responsive_config.dart';
import 'package:oriontv_flutter/core/responsive/device_type.dart';

/// 特征测试：锁定响应式布局计算。
///
/// 对应原 TS 版 `utils/__tests__/ResponsiveStyles.test.ts`（236 行）。
void main() {
  group('buildResponsiveConfig', () {
    test('移动端竖屏：3 列，卡片宽高比 1.2', () {
      final config = buildResponsiveConfig(
        deviceType: DeviceType.mobile,
        width: 390,
        height: 844,
        isPortrait: true,
      );

      expect(config.columns, 3);
      expect(config.spacing, 8);
      // ((390 - 8) / 3) * 0.85 = 108.2333...
      expect(config.cardWidth, closeTo(108.2333, 0.001));
      expect(config.cardHeight, closeTo(108.2333 * 1.2, 0.001));
      expect(config.isPortrait, isTrue);
    });

    test('移动端横屏：4 列', () {
      final config = buildResponsiveConfig(
        deviceType: DeviceType.mobile,
        width: 844,
        height: 390,
        isPortrait: false,
      );

      expect(config.columns, 4);
    });

    test('平板端：间距 12', () {
      final config = buildResponsiveConfig(
        deviceType: DeviceType.tablet,
        width: 900,
        height: 1200,
        isPortrait: true,
      );

      expect(config.columns, 3);
      expect(config.spacing, 12);
      expect(config.cardHeight, closeTo(config.cardWidth * 1.4, 0.01));
    });

    test('TV 端：固定 5 列 / 160x240 卡片 / 间距 16', () {
      final config = buildResponsiveConfig(
        deviceType: DeviceType.tv,
        width: 1920,
        height: 1080,
        isPortrait: false,
      );

      expect(config.columns, 5);
      expect(config.cardWidth, 160);
      expect(config.cardHeight, 240);
      expect(config.spacing, 16);
      expect(config.isTv, isTrue);
    });

    test('TV 端卡片尺寸不随屏幕宽度变化', () {
      final small = buildResponsiveConfig(
        deviceType: DeviceType.tv,
        width: 1280,
        height: 720,
        isPortrait: false,
      );
      final large = buildResponsiveConfig(
        deviceType: DeviceType.tv,
        width: 3840,
        height: 2160,
        isPortrait: false,
      );

      expect(small.cardWidth, large.cardWidth);
      expect(small.cardHeight, large.cardHeight);
    });
  });
}
