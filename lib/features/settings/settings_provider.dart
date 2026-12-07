import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api/api_client.dart';
import '../../data/providers/data_providers.dart';
import '../../data/storage/storage_service.dart';

/// 规范化 API 地址。
///
/// 对应原 TS 版 `stores/settingsStore.ts:100-119` 的地址处理逻辑：
/// 1. 去掉首尾空白；
/// 2. 去掉结尾的 `/`；
/// 3. 未带协议时：IP 或带端口 → `http://`，否则 → `https://`。
///
/// 抽成纯函数以便单元测试。
String normalizeApiBaseUrl(String raw) {
  var url = raw.trim();
  if (url.endsWith('/')) {
    url = url.substring(0, url.length - 1);
  }

  if (RegExp(r'^https?://', caseSensitive: false).hasMatch(url)) {
    return url;
  }

  final hostPart = url.split('/').first;
  final isIpAddress =
      RegExp(r'^((\d{1,3}\.){3}\d{1,3})(:\d+)?$').hasMatch(hostPart);
  final hasPort = RegExp(r':\d+').hasMatch(hostPart);

  return (isIpAddress || hasPort) ? 'http://$url' : 'https://$url';
}

/// 设置状态。
///
/// 对应原 TS 版 `stores/settingsStore.ts` 的 `SettingsState`。
class SettingsState {
  const SettingsState({
    this.apiBaseUrl = '',
    this.m3uUrl = '',
    this.remoteInputEnabled = true,
    this.videoSource = const VideoSourceSettings(),
    this.isLoadingServerConfig = false,
    this.isSaving = false,
  });

  /// API 服务器地址。
  final String apiBaseUrl;

  /// M3U 直播源地址。
  final String m3uUrl;

  /// 是否启用远程输入（手机扫码输入）。
  final bool remoteInputEnabled;

  /// 视频源开关。
  final VideoSourceSettings videoSource;

  /// 是否正在拉取服务端配置。
  final bool isLoadingServerConfig;

  /// 是否正在保存设置。
  final bool isSaving;

  SettingsState copyWith({
    String? apiBaseUrl,
    String? m3uUrl,
    bool? remoteInputEnabled,
    VideoSourceSettings? videoSource,
    bool? isLoadingServerConfig,
    bool? isSaving,
  }) {
    return SettingsState(
      apiBaseUrl: apiBaseUrl ?? this.apiBaseUrl,
      m3uUrl: m3uUrl ?? this.m3uUrl,
      remoteInputEnabled: remoteInputEnabled ?? this.remoteInputEnabled,
      videoSource: videoSource ?? this.videoSource,
      isLoadingServerConfig: isLoadingServerConfig ?? this.isLoadingServerConfig,
      isSaving: isSaving ?? this.isSaving,
    );
  }
}

/// 设置 Provider。
///
/// 对应原 TS 版 `useSettingsStore`。
final settingsProvider =
    NotifierProvider<SettingsNotifier, SettingsState>(SettingsNotifier.new);

/// 设置控制器。
class SettingsNotifier extends Notifier<SettingsState> {
  @override
  SettingsState build() => const SettingsState();

  ApiClient get _api => ref.read(apiClientProvider);
  StorageService get _storage => ref.read(storageServiceProvider);

  /// 载入已保存的设置。
  ///
  /// 对应原 TS 版 `loadSettings()`（`settingsStore.ts:58-72`）。
  Future<void> loadSettings() async {
    final settings = await _storage.getSettings();

    state = state.copyWith(
      apiBaseUrl: settings.apiBaseUrl,
      m3uUrl: settings.m3uUrl,
      remoteInputEnabled: settings.remoteInputEnabled,
      videoSource: settings.videoSource,
    );

    if (settings.apiBaseUrl.isNotEmpty) {
      _api.setBaseUrl(settings.apiBaseUrl);
      await fetchServerConfig();
    }
  }

  /// 拉取服务端配置。
  ///
  /// 对应原 TS 版 `fetchServerConfig()`（`settingsStore.ts:74-92`）。
  /// 成功后 [serverConfigProvider] 会同步更新，存储后端随之切换。
  Future<void> fetchServerConfig() async {
    state = state.copyWith(isLoadingServerConfig: true);
    try {
      await ref.read(serverConfigProvider.notifier).refresh();
    } finally {
      state = state.copyWith(isLoadingServerConfig: false);
    }
  }

  void setApiBaseUrl(String url) {
    state = state.copyWith(apiBaseUrl: url);
    // 切换 API 地址后 Cookie 来源变化，刷新图片代理头缓存。
    ref.invalidate(imageProxyHeadersProvider);
  }

  void setM3uUrl(String url) => state = state.copyWith(m3uUrl: url);

  void setRemoteInputEnabled(bool enabled) =>
      state = state.copyWith(remoteInputEnabled: enabled);

  void setVideoSource(VideoSourceSettings config) =>
      state = state.copyWith(videoSource: config);

  /// 切换单个视频源的启用状态。
  ///
  /// 对应原 TS 版 `stores/sourceStore.ts` 的 `toggleResourceEnabled()`。
  void toggleResourceEnabled(String resourceKey) {
    final sources = Map<String, bool>.from(state.videoSource.sources);
    sources[resourceKey] = !(sources[resourceKey] ?? false);

    state = state.copyWith(
      videoSource: VideoSourceSettings(
        enabledAll: sources.values.every((enabled) => enabled),
        sources: sources,
      ),
    );
  }

  /// 保存设置。
  ///
  /// 对应原 TS 版 `saveSettings()`（`settingsStore.ts:97-133`）。
  ///
  /// 关键语义：地址发生变化时清空会话 Cookie（原版清 `authCookies`），
  /// 因为旧地址的会话对新地址无效。
  Future<void> saveSettings() async {
    state = state.copyWith(isSaving: true);

    try {
      final current = await _storage.getSettings();
      final processedApiBaseUrl = normalizeApiBaseUrl(state.apiBaseUrl);

      await _storage.saveSettings(
        AppSettings(
          apiBaseUrl: processedApiBaseUrl,
          remoteInputEnabled: state.remoteInputEnabled,
          videoSource: state.videoSource,
          m3uUrl: state.m3uUrl,
        ),
      );

      if (current.apiBaseUrl != processedApiBaseUrl) {
        await _api.clearSession();
      }

      _api.setBaseUrl(processedApiBaseUrl);
      state = state.copyWith(apiBaseUrl: processedApiBaseUrl);

      await fetchServerConfig();
    } finally {
      state = state.copyWith(isSaving: false);
    }
  }
}
