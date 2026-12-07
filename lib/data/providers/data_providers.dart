import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api/api_client.dart';
import '../../data/models/api_models.dart';
import '../../data/storage/managers.dart';
import '../../data/storage/storage_service.dart';

/// API 客户端 Provider。
///
/// 全局单例：Cookie 会话需在多处共享，因此不能随 Provider 重建。
final apiClientProvider = Provider<ApiClient>((ref) {
  final client = ApiClient();
  ref.onDispose(() => client.clearSession());
  return client;
});

/// 图片代理请求头（含会话 Cookie）。
///
/// 缓存为 [FutureProvider]：Cookie 只在登录 / 登出 / 切换 API 地址时变化。
/// 若每张海报每次 build 都直接 `api.imageProxyHeaders()` 新建 Future，
/// 其 `FutureBuilder` 会在重建瞬间丢失已解析的数据 → 海报闪烁，并对
/// CookieJar 重复发起异步读取。登录态 / 地址变化时由 auth_provider /
/// settings_provider 主动 invalidate 本 Provider 以刷新缓存。
final imageProxyHeadersProvider =
    FutureProvider<Map<String, String>>((ref) async {
  return ref.read(apiClientProvider).imageProxyHeaders();
});

/// 本地存储服务 Provider。
final storageServiceProvider = Provider<StorageService>((ref) {
  final service = StorageService();
  // 初始化是异步的；调用方应先 await storageInitializerProvider
  return service;
});

/// 存储初始化 Future。
///
/// 必须在首次访问 [storageServiceProvider] 前完成。
final storageInitializerProvider = FutureProvider<void>((ref) async {
  await ref.read(storageServiceProvider).init();
});

/// 服务端配置的 Provider。
///
/// 决定收藏 / 播放记录走本地还是服务端。
///
/// 关键差异：原 TS 版用一个模块级单例 `storageConfig` 保存 `StorageType`，
/// 由 `settingsStore.fetchServerConfig()` 写入。这里改为显式的
/// [NotifierProvider] —— 必须在 `ApiClient.setBaseUrl()` 之后调用
/// [ServerConfigNotifier.refresh] 才能拿到配置，
/// 避免「地址尚未设置就取配置」导致永远退回本地存储。
final serverConfigProvider =
    NotifierProvider<ServerConfigNotifier, ServerConfig?>(
  ServerConfigNotifier.new,
);

/// 服务端配置控制器。
class ServerConfigNotifier extends Notifier<ServerConfig?> {
  @override
  ServerConfig? build() => null;

  /// 拉取服务端配置。
  ///
  /// 未配置 API 地址或请求失败时返回 null（存储后端退回本地模式）。
  Future<ServerConfig?> refresh() async {
    final api = ref.read(apiClientProvider);
    if (api.baseUrl.isEmpty) {
      state = null;
      return null;
    }
    try {
      final config = await api.getServerConfig();
      state = config;
      return config;
    } catch (_) {
      // 服务端不可达时退回本地存储模式，保证应用仍可使用
      state = null;
      return null;
    }
  }
}

/// 当前存储后端类型。
final storageBackendProvider = Provider<StorageBackend>((ref) {
  final config = ref.watch(serverConfigProvider);
  if (config == null) return StorageBackend.localStorage;
  return config.isLocalStorage
      ? StorageBackend.localStorage
      : StorageBackend.server;
});

/// 收藏管理器 Provider。
final favoriteManagerProvider = Provider<FavoriteManager>((ref) {
  return FavoriteManager(
    storage: ref.watch(storageServiceProvider),
    api: ref.watch(apiClientProvider),
    getStorageType: () => ref.read(storageBackendProvider),
  );
});

/// 播放记录管理器 Provider。
final playRecordManagerProvider = Provider<PlayRecordManager>((ref) {
  return PlayRecordManager(
    storage: ref.watch(storageServiceProvider),
    api: ref.watch(apiClientProvider),
    getStorageType: () => ref.read(storageBackendProvider),
  );
});

/// 搜索历史管理器 Provider。
final searchHistoryManagerProvider = Provider<SearchHistoryManager>((ref) {
  return SearchHistoryManager(
    storage: ref.watch(storageServiceProvider),
    api: ref.watch(apiClientProvider),
    getStorageType: () => ref.read(storageBackendProvider),
  );
});
