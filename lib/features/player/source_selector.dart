import '../../../data/models/api_models.dart';

/// 换源候选。
///
/// 对应原 TS 版 `detailStore.ts` 中 `searchResults` 的元素 + `resolution` 字段。
/// 注意原 `SearchResult` 接口未声明 `resolution`，但换源逻辑实际依赖它
/// （`detailStore.ts:384` 读取 `a.resolution`），此处显式补上。
class SourceCandidate {
  const SourceCandidate({
    required this.source,
    required this.sourceName,
    required this.episodes,
    this.resolution = '',
  });

  final String source;
  final String sourceName;

  /// 剧集 URL 列表。
  final List<String> episodes;

  /// 分辨率标识（如 "1080p" / "720p"）。用于换源时优先选择高清晰度。
  final String resolution;

  factory SourceCandidate.fromSearchResult(SearchResult result) =>
      SourceCandidate(
        source: result.source,
        sourceName: result.sourceName,
        episodes: result.episodes,
        resolution: result.resolution ?? '',
      );

  /// 从 JSON 构造（`resolution` 为可选扩展字段）。
  factory SourceCandidate.fromJson(Map<String, dynamic> json) =>
      SourceCandidate(
        source: json['source'] as String? ?? '',
        sourceName: json['source_name'] as String? ?? '',
        episodes: (json['episodes'] as List<dynamic>? ?? [])
            .map((e) => e.toString())
            .toList(),
        resolution: json['resolution'] as String? ?? '',
      );
}

/// 换源决策器。
///
/// 对应原 TS 版 `detailStore.ts:358-403` 的 `getNextAvailableSource()`。
///
/// 语义（跨端行为契约，不可随意更改）：
/// 1. 排除当前源；
/// 2. 排除已失败的源；
/// 3. 排除剧集数不足（无法覆盖当前集）的源；
/// 4. 按分辨率优先级排序：1080 > 720 > 480 > 360 > 未知；
/// 5. 取第一个；无可用源则返回 null。
class SourceSelector {
  const SourceSelector._();

  /// 分辨率优先级。数值越大越优先。
  static int resolutionPriority(String resolution) {
    final res = resolution.toLowerCase();
    if (res.contains('1080')) return 4;
    if (res.contains('720')) return 3;
    if (res.contains('480')) return 2;
    if (res.contains('360')) return 1;
    return 0;
  }

  /// 选出下一个可用源。
  ///
  /// [episodeIndex] 为 0 基的当前集索引。
  static SourceCandidate? selectNextAvailable({
    required List<SourceCandidate> candidates,
    required String currentSource,
    required Set<String> failedSources,
    required int episodeIndex,
  }) {
    final available = candidates.where((result) {
      if (result.source == currentSource) return false;
      if (failedSources.contains(result.source)) return false;
      if (result.episodes.length <= episodeIndex) return false;
      return true;
    }).toList();

    if (available.isEmpty) return null;

    // 按分辨率优先级降序。保持稳定排序：同优先级时保留原有顺序，
    // 与原 JS `Array.prototype.sort`（ES2019 起保证稳定）行为一致。
    final indexed = available.asMap().entries.toList();
    indexed.sort((a, b) {
      final diff = resolutionPriority(b.value.resolution) -
          resolutionPriority(a.value.resolution);
      return diff != 0 ? diff : a.key.compareTo(b.key);
    });

    return indexed.first.value;
  }
}
