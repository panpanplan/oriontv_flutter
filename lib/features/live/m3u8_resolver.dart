import 'dart:async';

import 'package:dio/dio.dart';

/// 缓存条目。
class _CacheEntry {
  const _CacheEntry(this.resolution, this.timestamp);

  final String? resolution;
  final int timestamp;
}

/// M3U8 分辨率探测器。
///
/// 对应原 TS 版 `services/m3u8.ts`（80 行）。
///
/// 从 `#EXT-X-STREAM-INF` 标签中解析 `RESOLUTION=WxH`，取最高分辨率，
/// 结果形如 `"1080p"`。带 5 分钟内存缓存，避免重复请求。
class M3u8Resolver {
  M3u8Resolver({Dio? dio}) : _dio = dio ?? Dio();

  final Dio _dio;

  final Map<String, _CacheEntry> _cache = {};

  /// 缓存有效期：5 分钟。
  static const Duration cacheDuration = Duration(minutes: 5);

  /// 探测 m3u8 播放列表中的最高分辨率。
  ///
  /// 返回 `"1080p"` 形式；非 m3u8 或探测失败时返回 null。
  Future<String?> getResolution(String url, {CancelToken? cancelToken}) async {
    // 1. 命中缓存直接返回
    final cached = _cache[url];
    if (cached != null &&
        DateTime.now().millisecondsSinceEpoch - cached.timestamp <
            cacheDuration.inMilliseconds) {
      return cached.resolution;
    }

    if (!url.toLowerCase().endsWith('.m3u8')) {
      return null;
    }

    try {
      final response = await _dio.get<List<int>>(
        url,
        cancelToken: cancelToken,
        options: Options(responseType: ResponseType.bytes),
      );

      final data = response.data;
      if (data == null) return null;

      final playlist = String.fromCharCodes(data);
      final resolution = parseHighestResolution(playlist);

      // 2. 写入缓存
      _cache[url] = _CacheEntry(
        resolution,
        DateTime.now().millisecondsSinceEpoch,
      );

      return resolution;
    } catch (_) {
      // 探测失败不影响主流程，返回 null
      return null;
    }
  }

  /// 从 m3u8 播放列表文本中解析最高分辨率。
  ///
  /// 与原实现一致：逐行查找 `#EXT-X-STREAM-INF`，用正则提取 `RESOLUTION=(\d+)x(\d+)`，
  /// 取高度最大者，返回 `"<高度>p"`。
  static String? parseHighestResolution(String playlist) {
    var highestResolution = 0;
    String? resolutionString;

    final resolutionPattern = RegExp(r'RESOLUTION=(\d+)x(\d+)');

    for (final line in playlist.split('\n')) {
      if (!line.startsWith('#EXT-X-STREAM-INF')) continue;

      final match = resolutionPattern.firstMatch(line);
      if (match == null) continue;

      final height = int.tryParse(match.group(2) ?? '') ?? 0;
      if (height > highestResolution) {
        highestResolution = height;
        resolutionString = '${height}p';
      }
    }

    return resolutionString;
  }

  /// 清空缓存。
  void clearCache() => _cache.clear();
}
