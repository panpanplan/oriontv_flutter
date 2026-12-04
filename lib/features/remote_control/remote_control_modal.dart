import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_modal.dart';
import '../../core/widgets/styled_button.dart';
import 'remote_control_store.dart';

/// 手机扫码弹窗。
///
/// 对应原 TS 版 `components/RemoteControlModal.tsx`（82 行）。
class RemoteControlModal extends ConsumerWidget {
  const RemoteControlModal({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final remote = ref.watch(remoteControlStoreProvider);

    return AppModal(
      visible: remote.isModalVisible,
      onClose: () => ref.read(remoteControlStoreProvider.notifier).hideModal(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            '手机扫码',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            width: 220,
            height: 220,
            margin: const EdgeInsets.only(bottom: 20),
            decoration: BoxDecoration(
              color: const Color(0xFFF0F0F0),
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.center,
            child: remote.serverUrl != null
                ? QrImageView(
                    data: remote.serverUrl!,
                    version: QrVersions.auto,
                    size: 200,
                    backgroundColor: Colors.white,
                  )
                : Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      remote.error != null
                          ? '错误: ${remote.error}'
                          : '正在生成二维码...',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 16),
                    ),
                  ),
          ),
          Text(
            '使用手机扫描上方二维码，即可在浏览器中向 TV 发送消息。或者访问${remote.serverUrl ?? ''}',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 16,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 24),
          StyledButton(
            text: '关闭',
            variant: StyledButtonVariant.primary,
            onPressed: () =>
                ref.read(remoteControlStoreProvider.notifier).hideModal(),
          ),
        ],
      ),
    );
  }
}
