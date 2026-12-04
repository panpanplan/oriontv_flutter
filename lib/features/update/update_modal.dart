import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_modal.dart';
import '../../core/widgets/styled_button.dart';
import 'update_provider.dart';

/// 更新弹窗。
///
/// 对应原 TS 版 `components/UpdateModal.tsx`（201 行）。
class UpdateModal extends ConsumerWidget {
  const UpdateModal({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final update = ref.watch(updateProvider);
    final notifier = ref.read(updateProvider.notifier);

    final isDownloading = update.downloading && update.downloadedPath == null;
    final hasDownloaded = update.downloadedPath != null;

    return AppModal(
      visible: update.showUpdateModal,
      onClose: () => notifier.setShowUpdateModal(false),
      maxWidth: 500,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            '发现新版本',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: AppColors.darkText,
            ),
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '当前版本: v${update.currentVersion}',
                style: const TextStyle(
                  fontSize: 16,
                  color: AppColors.darkText,
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  '→',
                  style: TextStyle(fontSize: 18, color: AppColors.darkText),
                ),
              ),
              Text(
                '新版本: v${update.remoteVersion}',
                style: const TextStyle(
                  fontSize: 16,
                  color: AppColors.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          if (update.downloading) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: update.downloadProgress / 100,
                minHeight: 6,
                backgroundColor: AppColors.darkBorder,
                valueColor:
                    const AlwaysStoppedAnimation(AppColors.primary),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${update.downloadProgress}%',
              style: const TextStyle(fontSize: 14, color: AppColors.darkText),
            ),
            const SizedBox(height: 20),
          ],
          if (update.error != null) ...[
            Text(
              update.error!,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, color: Color(0xFFFF4444)),
            ),
            const SizedBox(height: 16),
          ],
          SizedBox(
            width: 260,
            child: StyledButton(
              variant: StyledButtonVariant.primary,
              onPressed: isDownloading
                  ? null
                  : () => _handleUpdate(context, ref, hasDownloaded),
              child: isDownloading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      _buttonText(update),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
            ),
          ),
          if (!update.downloading && !hasDownloaded) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: 260,
              child: StyledButton(
                variant: StyledButtonVariant.primary,
                onPressed: () =>
                    ref.read(updateProvider.notifier).setShowUpdateModal(false),
                child: const Text(
                  '稍后再说',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: 260,
              child: StyledButton(
                variant: StyledButtonVariant.primary,
                onPressed: () => ref.read(updateProvider.notifier).skipThisVersion(),
                child: const Text(
                  '跳过此版本',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// 主按钮文案。
  String _buttonText(UpdateState update) {
    if (update.downloading) return '下载中 ${update.downloadProgress}%';
    if (update.downloadedPath != null) return '立即安装';
    return '立即更新';
  }

  /// 下载 / 安装。
  Future<void> _handleUpdate(
    BuildContext context,
    WidgetRef ref,
    bool hasDownloaded,
  ) async {
    final notifier = ref.read(updateProvider.notifier);
    if (!hasDownloaded) {
      await notifier.startDownload();
    } else {
      await notifier.installUpdate();
    }
  }
}
