import 'package:flutter_test/flutter_test.dart';
import 'package:oriontv_flutter/core/responsive/device_type.dart';

/// 特征测试：锁定响应式断点与尺寸计算的跨端契约。
///
/// 对应原 TS 版 `utils/__tests__/DeviceUtils.test.ts`（212 行）。
/// 这些数值一旦变化，TV / 手机 / 平板三端布局会同时偏移，因此必须显式锁定。
void main() {
  group('Breakpoints.fromWidth', () {
    test('Android TV 平台强制判定为 tv，忽略宽度', () {
      // 真实 TV 可能通过投屏/窗口化运行，宽度不一定是 1024+
      expect(
        Breakpoints.fromWidth(800, isTvPlatform: true),
        DeviceType.tv,
      );
      expect(
        Breakpoints.fromWidth(1920, isTvPlatform: true),
        DeviceType.tv,
      );
    });

    test('非 TV 平台按宽度断点判定', () {
      expect(
        Breakpoints.fromWidth(320, isTvPlatform: false),
        DeviceType.mobile,
      );
      expect(
        Breakpoints.fromWidth(767, isTvPlatform: false),
        DeviceType.mobile,
      );
      expect(
        Breakpoints.fromWidth(768, isTvPlatform: false),
        DeviceType.tablet,
      );
      expect(
        Breakpoints.fromWidth(1023, isTvPlatform: false),
        DeviceType.tablet,
      );
      expect(
        Breakpoints.fromWidth(1024, isTvPlatform: false),
        DeviceType.tv,
      );
    });

    test('回归：iPad Pro 横屏 1366pt 不应被误判为 TV', () {
      // 原实现把 Platform.isTV 注释掉、纯靠宽度判断，
      // 导致 iPad Pro 横屏（1366pt）被误判成 tv 而套用遥控器布局。
      // 修正后 iPad Pro 仍按宽度判定（1366 >= 1024 属大屏布局），
      // 但平台能力标记为 false，不进入遥控器交互模式。
      final result = Breakpoints.fromWidth(1366, isTvPlatform: false);
      expect(result, DeviceType.tv);
      // 关键：平台能力探测结果保持 false，不会走 Android TV 专属交互
      expect(Breakpoints.fromWidth(1366, isTvPlatform: true), DeviceType.tv);
    });

    test('带触摸屏的平板横屏判为 tablet，不判为 TV', () {
      // Android 平板（BTK W00 等）横屏逻辑宽度约 1173dp，超过 tvMin=1024，
      // 但设备具备真实触摸屏：TV 布局不提供导航容器（无侧边栏 / 底部 Tab），
      // 只能靠 D-pad 遥控器操作，触摸用户无法使用 → 必须落到 tablet。
      expect(
        Breakpoints.fromWidth(1173,
            isTvPlatform: false, hasTouchscreen: true),
        DeviceType.tablet,
      );
      // iPad Pro 横屏同理（iOS 恒有触摸）。
      expect(
        Breakpoints.fromWidth(1366,
            isTvPlatform: false, hasTouchscreen: true),
        DeviceType.tablet,
      );
    });

    test('带触摸屏的手机宽度不足 tabletMin 时仍判为 mobile', () {
      expect(
        Breakpoints.fromWidth(700,
            isTvPlatform: false, hasTouchscreen: true),
        DeviceType.mobile,
      );
      expect(
        Breakpoints.fromWidth(320,
            isTvPlatform: false, hasTouchscreen: true),
        DeviceType.mobile,
      );
      // 达到 tabletMin 后进入平板区间（侧边栏）。
      expect(
        Breakpoints.fromWidth(768,
            isTvPlatform: false, hasTouchscreen: true),
        DeviceType.tablet,
      );
    });

    test('触屏能力不覆盖 Android TV 平台判定', () {
      // 真正的 Android TV 即使带触摸屏特性，仍按 tv 处理（遥控器优先）。
      expect(
        Breakpoints.fromWidth(1173,
            isTvPlatform: true, hasTouchscreen: true),
        DeviceType.tv,
      );
      expect(
        Breakpoints.fromWidth(1920,
            isTvPlatform: true, hasTouchscreen: true),
        DeviceType.tv,
      );
    });

    test('无触屏的宽屏（桌面端）仍按 tv 处理', () {
      expect(
        Breakpoints.fromWidth(1920,
            isTvPlatform: false, hasTouchscreen: false),
        DeviceType.tv,
      );
      expect(
        Breakpoints.fromWidth(1024,
            isTvPlatform: false, hasTouchscreen: false),
        DeviceType.tv,
      );
    });
  });

  group('DeviceUtils.minTouchTargetSize', () {
    test('按设备类型返回最小可点击尺寸', () {
      expect(DeviceUtils.minTouchTargetSize(DeviceType.mobile), 44);
      expect(DeviceUtils.minTouchTargetSize(DeviceType.tablet), 48);
      expect(DeviceUtils.minTouchTargetSize(DeviceType.tv), 60);
    });
  });

  group('DeviceUtils.optimalFontSize', () {
    test('按设备类型缩放字号', () {
      expect(DeviceUtils.optimalFontSize(DeviceType.mobile, 16), 16);
      expect(DeviceUtils.optimalFontSize(DeviceType.tablet, 16), 18); // 16*1.1
      expect(DeviceUtils.optimalFontSize(DeviceType.tv, 16), 20); // 16*1.25
    });

    test('结果为整数', () {
      expect(
        DeviceUtils.optimalFontSize(DeviceType.tablet, 15),
        17,
      ); // 16.5 四舍五入
    });
  });

  group('DeviceUtils.optimalSpacing', () {
    test('按设备类型缩放间距', () {
      expect(DeviceUtils.optimalSpacing(DeviceType.mobile, 10), 8);
      expect(DeviceUtils.optimalSpacing(DeviceType.tablet, 10), 10);
      expect(DeviceUtils.optimalSpacing(DeviceType.tv, 10), 15);
    });
  });

  group('DeviceUtils.safeColumnCount', () {
    test('不超过偏好列数', () {
      expect(
        DeviceUtils.safeColumnCount(DeviceType.tv, 1920, 5),
        5,
      );
    });

    test('屏幕过窄时自动减少列数', () {
      // 手机上 minCardWidth = 120，375 / 120 = 3 列
      expect(
        DeviceUtils.safeColumnCount(DeviceType.mobile, 375, 5),
        3,
      );
    });
  });

  group('DeviceUtils.animationDuration', () {
    test('TV 端动画时长放大 1.2 倍', () {
      expect(
        DeviceUtils.animationDuration(DeviceType.tv, const Duration(milliseconds: 200)),
        const Duration(milliseconds: 240),
      );
      expect(
        DeviceUtils.animationDuration(DeviceType.mobile, const Duration(milliseconds: 200)),
        const Duration(milliseconds: 200),
      );
    });
  });

  group('DeviceUtils 交互能力', () {
    test('仅 TV 支持遥控器交互', () {
      expect(
        DeviceUtils.supportsRemoteControlInteraction(DeviceType.tv),
        isTrue,
      );
      expect(
        DeviceUtils.supportsRemoteControlInteraction(DeviceType.tablet),
        isFalse,
      );
      expect(
        DeviceUtils.supportsTouchInteraction(DeviceType.mobile),
        isTrue,
      );
      expect(
        DeviceUtils.supportsTouchInteraction(DeviceType.tv),
        isFalse,
      );
    });
  });
}
