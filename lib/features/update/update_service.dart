import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

/// 更新配置。
///
/// 对应原 TS 版 `constants/UpdateConfig.ts`。
class UpdateConfig {
  const UpdateConfig._();

  /// 是否自动检查更新。
  static const bool autoCheck = true;

  /// 检查更新间隔（12 小时）。
  static const Duration checkInterval = Duration(hours: 12);

  /// 远程版本信息地址（读取仓库的 package.json）。
  static const String githubRawUrl =
      'https://ghfast.top/https://raw.githubusercontent.com/orion-lib/OrionTV/refs/heads/master/package.json';

  /// 是否允许跳过版本。
  static const bool allowSkipVersion = true;

  /// 下载超时（10 分钟）。
  static const Duration downloadTimeout = Duration(minutes: 10);

  /// 生成指定版本的下载链接。
  static String downloadUrl(String version) =>
      'https://ghfast.top/https://github.com/orion-lib/OrionTV/releases/download/v$version/orionTV.$version.apk';
}

/// 远程版本信息。
class VersionInfo {
  const VersionInfo({required this.version, required this.downloadUrl});

  final String version;
  final String downloadUrl;
}

/// 更新服务。
///
/// 对应原 TS 版 `services/updateService.ts`（248 行）。
///
/// ## 迁移要点
///
/// | 原实现 | Flutter 实现 |
/// |---|---|
/// | `expo-file-system` 下载 APK | `dio` 流式下载到应用文档目录 |
/// | `expo-intent-launcher` 启动安装 | `open_filex`（同样走 FileProvider + `ACTION_VIEW`） |
/// | `expo-file-system` 清理旧 APK | `dart:io` 直接遍历目录删除 |
/// | `fetch` + `AbortController` | `dio` + `CancelToken` |
///
/// 仅 Android 支持安装 APK；其余平台可检查版本但不能安装。
class UpdateService {
  UpdateService({Dio? dio}) : _dio = dio ?? Dio();

  final Dio _dio;

  /// 当前版本号。
  ///
  /// 由调用方注入（见 `update_provider.dart`），避免此层依赖平台通道。
  String currentVersion = '0.0.0';

  /// 检查远程版本。
  ///
  /// 对应原 TS 版 `checkVersion()`（`updateService.ts:35-70`）：
  /// 最多重试 3 次，每次失败后按 2s × 尝试次数 退避。
  Future<VersionInfo> checkVersion() async {
    const maxRetries = 3;
    Object? lastError;

    for (var attempt = 1; attempt <= maxRetries; attempt++) {
      try {
        final response = await _dio.get<Map<String, dynamic>>(
          UpdateConfig.githubRawUrl,
          options: Options(
            responseType: ResponseType.json,
            receiveTimeout: const Duration(seconds: 10),
          ),
        );

        final data = response.data;
        final version = data?['version'] as String?;
        if (version == null || version.isEmpty) {
          throw const FormatException('版本信息缺失');
        }

        return VersionInfo(
          version: version,
          downloadUrl: UpdateConfig.downloadUrl(version),
        );
      } catch (error) {
        lastError = error;
        if (attempt == maxRetries) break;
        await Future<void>.delayed(Duration(seconds: 2 * attempt));
      }
    }

    throw StateError('检查更新失败：$lastError');
  }

  /// 下载 APK。
  ///
  /// 对应原 TS 版 `downloadApk()`（`updateService.ts:110-164`）。
  ///
  /// 返回下载后的文件路径。
  Future<String> downloadApk(
    String url, {
    void Function(int percent)? onProgress,
  }) async {
    await _cleanOldApkFiles();

    const maxRetries = 3;
    Object? lastError;

    for (var attempt = 1; attempt <= maxRetries; attempt++) {
      try {
        final directory = await getApplicationDocumentsDirectory();
        final fileName = 'OrionTV_v${DateTime.now().millisecondsSinceEpoch}.apk';
        final filePath = '${directory.path}${Platform.pathSeparator}$fileName';

        await _dio.download(
          url,
          filePath,
          onReceiveProgress: (received, total) {
            if (onProgress == null || total <= 0) return;
            onProgress((received / total * 100).floor());
          },
          options: Options(receiveTimeout: UpdateConfig.downloadTimeout),
        );

        return filePath;
      } catch (error) {
        lastError = error;
        if (attempt == maxRetries) break;
        await Future<void>.delayed(Duration(seconds: 3 * attempt));
      }
    }

    throw StateError('下载失败：$lastError');
  }

  /// 安装 APK。
  ///
  /// 对应原 TS 版 `installApk()`（`updateService.ts:169-223`）。
  ///
  /// 仅 Android 可用；`open_filex` 会以 `application/vnd.android.package-archive`
  /// 类型拉起系统安装器，与原版 `IntentLauncher` 行为一致。
  Future<void> installApk(String filePath) async {
    if (kIsWeb) {
      throw UnsupportedError('Web 端不支持安装 APK');
    }
    if (!Platform.isAndroid) {
      throw UnsupportedError('当前平台不支持安装 APK');
    }

    final file = File(filePath);
    if (!await file.exists()) {
      throw StateError('安装文件不存在');
    }

    final result = await OpenFilex.open(
      filePath,
      type: 'application/vnd.android.package-archive',
    );

    if (result.type != ResultType.done) {
      throw StateError(result.message);
    }
  }

  /// 清理旧 APK 文件，仅保留最新的两个。
  ///
  /// 对应原 TS 版 `cleanOldApkFiles()`（`updateService.ts:75-105`）。
  Future<void> _cleanOldApkFiles() async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      final files = directory
          .listSync()
          .whereType<File>()
          .where(
            (file) =>
                file.path.split(Platform.pathSeparator).last.startsWith('OrionTV_v') &&
                file.path.endsWith('.apk'),
          )
          .toList();

      if (files.length <= 2) return;

      files.sort((a, b) => b.path.compareTo(a.path));

      for (final stale in files.skip(2)) {
        try {
          await stale.delete();
        } catch (_) {
          // 单个文件删除失败不影响整体
        }
      }
    } catch (_) {
      // 清理失败不影响下载流程
    }
  }

  /// 比较两个版本号。
  ///
  /// 对应原 TS 版 `compareVersions()`（`updateService.ts:228-237`）。
  /// 返回 >0 表示 v1 更新，<0 表示 v1 更旧，0 表示相同。
  static int compareVersions(String v1, String v2) {
    final p1 = v1.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final p2 = v2.split('.').map((e) => int.tryParse(e) ?? 0).toList();

    final length = p1.length > p2.length ? p1.length : p2.length;
    for (var i = 0; i < length; i++) {
      final n1 = i < p1.length ? p1[i] : 0;
      final n2 = i < p2.length ? p2[i] : 0;
      if (n1 > n2) return 1;
      if (n1 < n2) return -1;
    }
    return 0;
  }

  /// 是否有可用更新。
  ///
  /// 对应原 TS 版 `isUpdateAvailable()`（`updateService.ts:242-244`）。
  bool isUpdateAvailable(String remoteVersion) =>
      compareVersions(remoteVersion, currentVersion) > 0;
}
