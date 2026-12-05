import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers/data_providers.dart';
import '../auth/auth_provider.dart';
import '../settings/settings_provider.dart';

/// 应用启动流程。
///
/// 串起「本地存储就绪 → 载入设置（含服务器配置）→ 检查登录态」三步。
///
/// 页面在拉取服务端数据前必须等待本流程完成，否则会读到错误的数据：
/// - 存储后端（本地 / 服务端）由服务器配置决定，配置还没拿到时会退回
///   本地模式，于是读到的是另一份数据——播放记录会变成空的；
/// - 未登录时服务端接口返回 401，服务端播放记录同样读不到。
///
/// 原版 RN 的 `homeStore.fetchInitialData()` 也是先
/// `await checkLoginStatus()` 再加载数据，语义一致。
///
/// 该 Provider 会缓存 Future，多个调用方共享同一次初始化。
final appBootstrapProvider = FutureProvider<void>((ref) async {
  await ref.read(storageInitializerProvider.future);
  await ref.read(settingsProvider.notifier).loadSettings();

  final settings = ref.read(settingsProvider);
  if (settings.apiBaseUrl.isNotEmpty) {
    await ref.read(authProvider.notifier).checkLoginStatus();
  }
});
