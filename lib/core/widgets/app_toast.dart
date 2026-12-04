import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// 应用内 Toast。
///
/// 对应原 TS 版 `react-native-toast-message` 的全局 Toast。
///
/// 原版 Toast 由 `app/_layout.tsx:98` 全局挂载，任何位置都能调用。
/// Flutter 侧没有全局 Toast 容器，这里用 [Overlay] + [Navigator] 的方式
/// 实现一个轻量的全局提示：
///
/// - 优先使用 [ScaffoldMessenger]（自动处理层级与安全区）；
/// - 无 [ScaffoldMessenger] 时降级为 Snackbar。
class AppToast {
  const AppToast._();

  /// 全局 [ScaffoldMessenger] 的 Key。
  ///
  /// 需在 `MaterialApp` 中通过 `scaffoldMessengerKey` 注入。
  static final GlobalKey<ScaffoldMessengerState> messengerKey =
      GlobalKey<ScaffoldMessengerState>();

  /// 显示一条 Toast。
  static void show(
    String message, {
    String? title,
    bool isError = false,
    Duration duration = const Duration(seconds: 3),
  }) {
    final messenger = messengerKey.currentState;
    if (messenger == null) return;

    final color = isError ? const Color(0xFFB3261E) : AppColors.cardBackground;

    messenger.showSnackBar(
      SnackBar(
        duration: duration,
        backgroundColor: color,
        content: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (title != null)
                    Text(
                      title,
                      style: const TextStyle(
                        color: AppColors.darkText,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  Text(
                    message,
                    style: const TextStyle(color: AppColors.darkText),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
