import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'tv_focus_widgets.dart';

/// 对话框按钮描述。
///
/// 用 [isDefault] 标记主按钮——它会获得 `autofocus`，保证遥控器一进入
/// 对话框就有确定的落点；[isDestructive] 用于删除等危险操作的红色强调。
class AppDialogAction {
  const AppDialogAction({
    required this.label,
    required this.onPressed,
    this.isDefault = false,
    this.isDestructive = false,
  });

  final String label;
  final VoidCallback onPressed;
  final bool isDefault;
  final bool isDestructive;
}

/// 弹出一个 TV 友好的对话框。
///
/// 与原生 `showDialog` 的区别：遮罩色统一为 [AppColors.scrim]，内容由
/// [AppDialog] 渲染——其按钮用 [TvFocusCard] 包裹，确保遥控器中心键
/// （`LogicalKeyboardKey.select`）能正确触发，而不是只能用键盘回车。
Future<T?> showAppDialog<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierColor: AppColors.scrim,
    builder: builder,
  );
}

/// TV 友好的对话框。
///
/// 原生 `AlertDialog` 的 `TextButton` 在 d-pad 体系下，遥控器中心键无法
/// 激活（Flutter 默认只把 enter/space 映射到 `ActivateIntent`，不含
/// `LogicalKeyboardKey.select`）。本组件的按钮统一用 [TvFocusCard] 包裹，
/// 走 d-pad 的 select 语义，TV 与桌面键盘行为一致。
class AppDialog extends StatelessWidget {
  const AppDialog({
    super.key,
    this.title,
    required this.content,
    required this.actions,
  });

  final Widget? title;
  final Widget content;
  final List<AppDialogAction> actions;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.cardBackground,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.large),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title != null) ...[
              DefaultTextStyle(
                style: const TextStyle(
                  color: AppColors.darkText,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
                child: title!,
              ),
              const SizedBox(height: 12),
            ],
            content,
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                for (int i = 0; i < actions.length; i++) ...[
                  _AppDialogButton(action: actions[i]),
                  if (i != actions.length - 1) const SizedBox(width: 12),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AppDialogButton extends StatelessWidget {
  const _AppDialogButton({required this.action});

  final AppDialogAction action;

  @override
  Widget build(BuildContext context) {
    final Color color = action.isDestructive
        ? const Color(0xFFFF5252)
        : action.isDefault
            ? AppColors.primary
            : AppColors.textSecondary;
    return TvFocusCard(
      // 主按钮自动聚焦，保证遥控器进入对话框即可直接按确认。
      // 若对话框内容含 autofocus 的 TextField（如编辑弹窗），调用方应
      // 避免把按钮标为 isDefault，防止两处争抢焦点。
      autofocus: action.isDefault,
      style: const TvFocusStyle(scale: 1.05, borderWidth: 2),
      onSelect: action.onPressed,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          color: action.isDefault
              ? AppColors.primary.withValues(alpha: 0.12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.medium),
        ),
        child: Text(
          action.label,
          style: TextStyle(
            color: color,
            fontSize: 16,
            fontWeight:
                action.isDefault ? FontWeight.w600 : FontWeight.normal,
          ),
        ),
      ),
    );
  }
}
