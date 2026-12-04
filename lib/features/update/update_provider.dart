import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'update_service.dart';

/// 更新相关存储键。
///
/// 与原 TS 版 `stores/updateStore.ts:33-36` 保持一致。
class UpdateStorageKeys {
  const UpdateStorageKeys._();

  static const String lastCheckTime = 'update_last_check_time';
  static const String skipVersion = 'update_skip_version';
}

/// 更新状态。
///
/// 对应原 TS 版 `stores/updateStore.ts` 的 `UpdateState`。
class UpdateState {
  const UpdateState({
    this.updateAvailable = false,
    this.currentVersion = '',
    this.remoteVersion = '',
    this.downloadUrl = '',
    this.downloading = false,
    this.downloadProgress = 0,
    this.downloadedPath,
    this.error,
    this.lastCheckTime = 0,
    this.skipVersion,
    this.showUpdateModal = false,
    this.isLatestVersion = false,
  });

  /// 是否有可用更新。
  final bool updateAvailable;

  /// 当前版本号。
  final String currentVersion;

  /// 远程版本号。
  final String remoteVersion;

  /// 下载地址。
  final String downloadUrl;

  /// 是否正在下载。
  final bool downloading;

  /// 下载进度（0~100）。
  final int downloadProgress;

  /// 已下载的 APK 路径。
  final String? downloadedPath;

  /// 错误信息。
  final String? error;

  /// 上次检查时间（毫秒时间戳）。
  final int lastCheckTime;

  /// 已被用户跳过的版本。
  final String? skipVersion;

  /// 是否显示更新弹窗。
  final bool showUpdateModal;

  /// 是否已是最新版本。
  final bool isLatestVersion;

  UpdateState copyWith({
    bool? updateAvailable,
    String? currentVersion,
    String? remoteVersion,
    String? downloadUrl,
    bool? downloading,
    int? downloadProgress,
    String? downloadedPath,
    bool clearDownloadedPath = false,
    String? error,
    bool clearError = false,
    int? lastCheckTime,
    String? skipVersion,
    bool clearSkipVersion = false,
    bool? showUpdateModal,
    bool? isLatestVersion,
  }) {
    return UpdateState(
      updateAvailable: updateAvailable ?? this.updateAvailable,
      currentVersion: currentVersion ?? this.currentVersion,
      remoteVersion: remoteVersion ?? this.remoteVersion,
      downloadUrl: downloadUrl ?? this.downloadUrl,
      downloading: downloading ?? this.downloading,
      downloadProgress: downloadProgress ?? this.downloadProgress,
      downloadedPath:
          clearDownloadedPath ? null : (downloadedPath ?? this.downloadedPath),
      error: clearError ? null : (error ?? this.error),
      lastCheckTime: lastCheckTime ?? this.lastCheckTime,
      skipVersion: clearSkipVersion ? null : (skipVersion ?? this.skipVersion),
      showUpdateModal: showUpdateModal ?? this.showUpdateModal,
      isLatestVersion: isLatestVersion ?? this.isLatestVersion,
    );
  }
}

/// 更新 Provider。
///
/// 对应原 TS 版 `useUpdateStore`。
final updateProvider =
    NotifierProvider<UpdateNotifier, UpdateState>(UpdateNotifier.new);

/// 更新控制器。
class UpdateNotifier extends Notifier<UpdateState> {
  @override
  UpdateState build() {
    // 读取真实版本号；失败时退回 pubspec 中的默认值。
    _loadCurrentVersion();
    return const UpdateState();
  }

  UpdateService get _service => ref.read(updateServiceProvider);

  Future<void> _loadCurrentVersion() async {
    var version = '0.0.0';
    try {
      final info = await PackageInfo.fromPlatform();
      version = info.version;
    } catch (_) {
      // Web 端或不支持的平台可能拿不到，退回默认值
    }

    _service.currentVersion = version;
    state = state.copyWith(currentVersion: version);
  }

  /// 载入持久化的检查时间与跳过版本。
  ///
  /// 对应原 TS 版 `initUpdateStore()`（`updateStore.ts:196-207`）。
  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final lastCheckTime =
          int.tryParse(prefs.getString(UpdateStorageKeys.lastCheckTime) ?? '');
      final skipVersion = prefs.getString(UpdateStorageKeys.skipVersion);

      state = state.copyWith(
        lastCheckTime: lastCheckTime ?? 0,
        skipVersion: skipVersion,
        clearSkipVersion: skipVersion == null,
      );
    } catch (_) {
      // 读取失败不影响更新功能
    }
  }

  /// 检查更新。
  ///
  /// 对应原 TS 版 `checkForUpdate()`（`updateStore.ts:54-103`）。
  ///
  /// [silent] 为 true 时不弹窗（自动检查场景）。
  Future<void> checkForUpdate({bool silent = false}) async {
    state = state.copyWith(clearError: true, isLatestVersion: false);

    try {
      final skipVersion = await _readSkipVersion();
      final versionInfo = await _service.checkVersion();
      final isUpdateAvailable = _service.isUpdateAvailable(versionInfo.version);

      final shouldShowUpdate =
          isUpdateAvailable && versionInfo.version != skipVersion;
      final isLatest = !isUpdateAvailable;

      state = state.copyWith(
        remoteVersion: versionInfo.version,
        downloadUrl: versionInfo.downloadUrl,
        updateAvailable: isUpdateAvailable,
        lastCheckTime: DateTime.now().millisecondsSinceEpoch,
        skipVersion: skipVersion,
        clearSkipVersion: skipVersion == null,
        showUpdateModal: shouldShowUpdate && !silent,
        isLatestVersion: isLatest,
      );

      await _writeLastCheckTime(DateTime.now().millisecondsSinceEpoch);
    } catch (error) {
      state = state.copyWith(
        error: error is Exception ? error.toString() : '检查更新失败',
        updateAvailable: false,
        isLatestVersion: false,
      );
    }
  }

  /// 开始下载 APK。
  ///
  /// 对应原 TS 版 `startDownload()`（`updateStore.ts:106-141`）。
  Future<void> startDownload() async {
    final url = state.downloadUrl;
    if (url.isEmpty) {
      state = state.copyWith(error: '下载地址无效');
      return;
    }

    state = state.copyWith(
      downloading: true,
      downloadProgress: 0,
      clearError: true,
    );

    try {
      final filePath = await _service.downloadApk(
        url,
        onProgress: (percent) {
          state = state.copyWith(downloadProgress: percent);
        },
      );

      state = state.copyWith(
        downloadedPath: filePath,
        downloading: false,
        downloadProgress: 100,
      );
    } catch (error) {
      state = state.copyWith(
        downloading: false,
        downloadProgress: 0,
        error: error is Exception ? error.toString() : '下载失败',
      );
    }
  }

  /// 安装已下载的 APK。
  ///
  /// 对应原 TS 版 `installUpdate()`（`updateStore.ts:144-162`）。
  Future<void> installUpdate() async {
    final path = state.downloadedPath;
    if (path == null) {
      state = state.copyWith(error: '安装文件不存在');
      return;
    }

    try {
      await _service.installApk(path);
      state = state.copyWith(showUpdateModal: false);
    } catch (error) {
      state = state.copyWith(
        error: error is Exception ? error.toString() : '安装失败',
      );
    }
  }

  void setShowUpdateModal(bool show) =>
      state = state.copyWith(showUpdateModal: show);

  /// 跳过此版本。
  ///
  /// 对应原 TS 版 `skipThisVersion()`（`updateStore.ts:170-180`）。
  Future<void> skipThisVersion() async {
    final remoteVersion = state.remoteVersion;
    if (remoteVersion.isEmpty) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(UpdateStorageKeys.skipVersion, remoteVersion);
    } catch (_) {
      // 持久化失败不影响本次会话
    }

    state = state.copyWith(
      skipVersion: remoteVersion,
      showUpdateModal: false,
    );
  }

  /// 重置状态。
  void reset() {
    state = state.copyWith(
      downloading: false,
      downloadProgress: 0,
      clearDownloadedPath: true,
      clearError: true,
      showUpdateModal: false,
      isLatestVersion: false,
    );
  }

  Future<String?> _readSkipVersion() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(UpdateStorageKeys.skipVersion);
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeLastCheckTime(int timestamp) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        UpdateStorageKeys.lastCheckTime,
        timestamp.toString(),
      );
    } catch (_) {
      // 持久化失败不影响检查流程
    }
  }
}

/// 更新服务 Provider。
final updateServiceProvider = Provider<UpdateService>((ref) {
  return UpdateService();
});
