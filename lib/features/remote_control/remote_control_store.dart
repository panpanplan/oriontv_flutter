import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../remote_control/remote_control_service.dart';
import 'remote_control_providers.dart';

/// 远程控制状态。
///
/// 对应原 TS 版 `stores/remoteControlStore.ts` 的 `RemoteControlState`。
class RemoteControlState {
  const RemoteControlState({
    this.isServerRunning = false,
    this.serverUrl,
    this.error,
    this.isModalVisible = false,
    this.lastMessage,
    this.targetPage,
  });

  /// 服务是否正在运行。
  final bool isServerRunning;

  /// 手机可访问的地址。
  final String? serverUrl;

  /// 启动失败时的错误信息。
  final String? error;

  /// 是否显示二维码弹窗。
  final bool isModalVisible;

  /// 最近一次收到的远程输入。
  final String? lastMessage;

  /// 远程输入的目标页面标识（如 `search`）。
  final String? targetPage;

  RemoteControlState copyWith({
    bool? isServerRunning,
    String? serverUrl,
    bool clearServerUrl = false,
    String? error,
    bool clearError = false,
    bool? isModalVisible,
    String? lastMessage,
    bool clearLastMessage = false,
    String? targetPage,
    bool clearTargetPage = false,
  }) {
    return RemoteControlState(
      isServerRunning: isServerRunning ?? this.isServerRunning,
      serverUrl: clearServerUrl ? null : (serverUrl ?? this.serverUrl),
      error: clearError ? null : (error ?? this.error),
      isModalVisible: isModalVisible ?? this.isModalVisible,
      lastMessage:
          clearLastMessage ? null : (lastMessage ?? this.lastMessage),
      targetPage: clearTargetPage ? null : (targetPage ?? this.targetPage),
    );
  }
}

/// 远程控制 Provider。
///
/// 对应原 TS 版 `useRemoteControlStore`。
final remoteControlStoreProvider =
    NotifierProvider<RemoteControlStoreNotifier, RemoteControlState>(
  RemoteControlStoreNotifier.new,
);

/// 远程控制控制器。
class RemoteControlStoreNotifier extends Notifier<RemoteControlState> {
  @override
  RemoteControlState build() {
    final service = ref.read(remoteControlServiceProvider);

    service.onMessage = _handleMessage;
    service.onHandshake = _handleHandshake;

    return const RemoteControlState();
  }

  RemoteControlService get _service => ref.read(remoteControlServiceProvider);

  /// 处理手机端发来的文本消息。
  ///
  /// 对应原 TS 版 `remoteControlStore.ts:36-39`。
  void _handleMessage(String message) {
    state = state.copyWith(
      lastMessage: message,
      targetPage: state.targetPage,
    );
  }

  /// 处理握手请求（手机端已连接，关闭二维码弹窗）。
  ///
  /// 对应原 TS 版 `remoteControlStore.ts:40-43`。
  void _handleHandshake() {
    state = state.copyWith(isModalVisible: false);
  }

  /// 启动远程控制服务。
  ///
  /// 对应原 TS 版 `startServer()`（`remoteControlStore.ts:30-49`）。
  ///
  /// 展示地址使用局域网 IP（原版 `tcpHttpServer.ts:102-110`），
  /// 否则手机扫码后无法访问 `0.0.0.0`。
  Future<void> startServer() async {
    if (state.isServerRunning) return;

    try {
      final ip = await ref.read(localIpAddressProvider.future);
      final url = await _service.start(advertisedHost: ip);
      state = state.copyWith(
        isServerRunning: true,
        serverUrl: url,
        clearError: true,
      );
    } catch (error) {
      // 区分端口占用与其它失败，给出可操作的提示（避免让用户盲目重启）。
      final msg = error.toString();
      final isPortInUse = msg.contains('Address already in use') ||
          msg.contains('EADDRINUSE') ||
          msg.contains('errno = 48');
      state = state.copyWith(
        error: kIsWeb
            ? '远程输入在 Web 端不可用（受浏览器沙箱限制）'
            : isPortInUse
                ? '端口 ${RemoteControlService.port} 被占用，远程输入无法启动。'
                    '请关闭占用该端口的应用后重试。'
                : '启动失败，请强制退应用后重试。',
      );
    }
  }

  /// 停止远程控制服务。
  ///
  /// 对应原 TS 版 `stopServer()`（`remoteControlStore.ts:57-63`）。
  void stopServer() {
    if (!state.isServerRunning) return;
    _service.stop();
    state = state.copyWith(
      isServerRunning: false,
      clearServerUrl: true,
    );
  }

  /// 显示二维码弹窗。
  void showModal([String? targetPage]) {
    state = state.copyWith(isModalVisible: true, targetPage: targetPage);
  }

  /// 隐藏二维码弹窗。
  void hideModal() {
    state = state.copyWith(isModalVisible: false, clearTargetPage: true);
  }

  /// 主动写入一条远程输入消息。
  ///
  /// 对应原 TS 版 `setMessage()`（`remoteControlStore.ts:67-69`）。
  void setMessage(String message, [String? targetPage]) {
    state = state.copyWith(lastMessage: message, targetPage: targetPage);
  }

  /// 清空远程输入消息。
  ///
  /// 对应原 TS 版 `clearMessage()`（`remoteControlStore.ts:71-73`）。
  void clearMessage() {
    state = state.copyWith(clearLastMessage: true, clearTargetPage: true);
  }
}
