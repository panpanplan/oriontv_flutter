import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'tv_focus_widgets.dart';

/// 统一的错误态展示：错误文案 + 可聚焦的「重试」按钮。
///
/// TV 友好：重试按钮用 [TvFocusCard] 包裹并默认 [autofocus]，保证遥控器
/// 一进入错误页就有确定的焦点落点，且中心键（`LogicalKeyboardKey.select`）
/// 能激活——裸 `ElevatedButton` / `TextButton` 在 d-pad 体系下中心键无效。
class AppErrorState extends StatelessWidget {
  const AppErrorState({
    super.key,
    required this.message,
    required this.onRetry,
    this.retryLabel = '重试',
    this.autofocus = true,
  });

  /// 错误提示文案。
  final String message;

  /// 点击重试的回调。
  final VoidCallback onRetry;

  /// 重试按钮文案，默认「重试」。
  final String retryLabel;

  /// 重试按钮是否自动聚焦。
  ///
  /// 错误页是页面唯一可交互元素时保持 true；若页面还有其它 autofocus
  /// 元素（如输入框），调用方应设为 false 避免焦点争抢。
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 16,
              ),
            ),
          ),
          const SizedBox(height: 16),
          TvFocusCard(
            autofocus: autofocus,
            style: const TvFocusStyle(scale: 1.05, borderWidth: 2),
            onSelect: onRetry,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppRadius.medium),
                border: Border.all(color: AppColors.primary),
              ),
              child: Text(
                retryLabel,
                style: const TextStyle(
                  color: AppColors.primary,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
