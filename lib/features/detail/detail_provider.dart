import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api/api_client.dart';
import '../../data/models/api_models.dart';
import '../../data/providers/data_providers.dart';
import '../live/m3u8_resolver.dart';
import '../player/source_selector.dart';
import '../settings/settings_provider.dart';

/// 视频源摘要。
///
/// 对应原 TS 版 `detailStore.ts:15` 的 `sources` 数组元素。
class SourceSummary {
  const SourceSummary({
    required this.source,
    required this.sourceName,
    this.resolution,
  });

  final String source;
  final String sourceName;
  final String? resolution;
}

/// 详情页状态。
///
/// 对应原 TS 版 `stores/detailStore.ts`（409 行）。
class DetailState {
  const DetailState({
    this.q,
    this.searchResults = const [],
    this.sources = const [],
    this.detail,
    this.loading = true,
    this.error,
    this.allSourcesLoaded = false,
    this.isFavorited = false,
    this.failedSources = const {},
    this.currentEpisodeIndex,
  });

  /// 搜索关键词。
  final String? q;

  /// 搜索到的所有源（每个源含各自的剧集列表）。
  final List<SearchResult> searchResults;

  /// 源摘要列表。
  final List<SourceSummary> sources;

  /// 当前选中的源。
  final SearchResult? detail;

  final bool loading;
  final String? error;

  /// 是否已加载全部源。
  final bool allSourcesLoaded;

  final bool isFavorited;

  /// 已失败的源集合。换源时排除。
  final Set<String> failedSources;

  /// 用户在详情页选中并进入播放的剧集索引。
  ///
  /// 用于剧集列表高亮当前集；切换源（[setDetail]）时重置。
  final int? currentEpisodeIndex;

  DetailState copyWith({
    String? q,
    List<SearchResult>? searchResults,
    List<SourceSummary>? sources,
    SearchResult? detail,
    bool clearDetail = false,
    bool? loading,
    String? error,
    bool clearError = false,
    bool? allSourcesLoaded,
    bool? isFavorited,
    Set<String>? failedSources,
    int? currentEpisodeIndex,
    bool clearCurrentEpisodeIndex = false,
  }) {
    return DetailState(
      q: q ?? this.q,
      searchResults: searchResults ?? this.searchResults,
      sources: sources ?? this.sources,
      detail: clearDetail ? null : (detail ?? this.detail),
      loading: loading ?? this.loading,
      error: clearError ? null : (error ?? this.error),
      allSourcesLoaded: allSourcesLoaded ?? this.allSourcesLoaded,
      isFavorited: isFavorited ?? this.isFavorited,
      failedSources: failedSources ?? this.failedSources,
      currentEpisodeIndex: clearCurrentEpisodeIndex
          ? null
          : (currentEpisodeIndex ?? this.currentEpisodeIndex),
    );
  }
}

/// 详情页 Provider。
///
/// 对应原 TS 版 `useDetailStore`。
final detailProvider =
    NotifierProvider<DetailNotifier, DetailState>(DetailNotifier.new);

/// 详情页控制器。
class DetailNotifier extends Notifier<DetailState> {
  /// 取消上一次搜索的请求控制器。
  CancelToken? _controller;

  @override
  DetailState build() {
    ref.onDispose(() => _controller?.cancel());
    return const DetailState();
  }

  ApiClient get _api => ref.read(apiClientProvider);
  M3u8Resolver get _resolver => ref.read(m3u8ResolverProvider);

  /// 初始化：按关键词搜索视频源。
  ///
  /// [preferredSource] 与 [id] 用于从收藏页跳转时优先定位到指定源。
  ///
  /// ## 与原 TS 版的对应关系
  ///
  /// 对应原 TS 版 `stores/detailStore.ts` 的 `init()`（409 行）。
  /// 标准路径是「先取资源列表 → 按 `videoSource` 开关过滤 → 对每个启用的源
  /// 并发调用 `searchVideo`」，而不是一次性全量搜索 ——
  /// 否则设置里的「视频源开关」将完全失效。
  Future<void> init(String q, {String? preferredSource, String? id}) async {
    _controller?.cancel();
    final controller = CancelToken();
    _controller = controller;

    state = state.copyWith(
      q: q,
      loading: true,
      searchResults: const [],
      clearDetail: true,
      clearError: true,
      allSourcesLoaded: false,
    );

    try {
      // 1. 优先搜索指定源
      if (preferredSource != null && id != null && id.isNotEmpty) {
        var preferredResults = const <SearchResult>[];
        Object? preferredError;

        try {
          preferredResults = await _api.searchVideo(
            q,
            preferredSource,
            cancelToken: controller,
          );
        } catch (error) {
          preferredError = error;
        }

        if (controller.isCancelled) return;

        if (preferredResults.isNotEmpty) {
          // 命中首选源：先展示它，再后台补搜其余源。
          await _processAndSetResults(preferredResults, controller);
          state = state.copyWith(loading: false);
          await _refreshFavoriteStatus();

          // 后台搜索：补齐其他源（失败不影响已展示的首选源）
          unawaited(_backgroundSearch(q, controller));
          return;
        }

        // 降级策略：首选源失败时立即尝试全量搜索
        if (preferredError != null) {
          // 记录并继续走全量搜索
        }
        await _fallbackSearch(q, controller);
        return;
      }

      // 2. 标准路径：按资源列表逐源搜索
      await _searchAllSources(q, controller);
    } catch (error) {
      if (controller.isCancelled) return;
      state = state.copyWith(
        error: '搜索失败：${_errorMessage(error)}',
        loading: false,
      );
    }
  }

  /// 首选源失败后的降级搜索：全量搜索 + 标题精确匹配。
  ///
  /// 对应原 TS 版 `detailStore.ts:152-185`。
  Future<void> _fallbackSearch(String q, CancelToken controller) async {
    try {
      final allResults = await _api.searchVideos(q);
      if (controller.isCancelled) return;

      final filtered = allResults.where((item) => item.title == q).toList();

      if (filtered.isNotEmpty) {
        await _processAndSetResults(filtered, controller);
        state = state.copyWith(loading: false);
        await _refreshFavoriteStatus();
      } else {
        state = state.copyWith(
          error: '未找到 "$q" 的播放源，请检查标题或稍后重试',
          loading: false,
        );
      }
    } catch (error) {
      if (controller.isCancelled) return;
      state = state.copyWith(
        error: '搜索失败：${_errorMessage(error)}',
        loading: false,
      );
    }
  }

  /// 后台补搜其余源。
  ///
  /// 对应原 TS 版 `detailStore.ts:188-200`：首选源命中后，
  /// 后台再全量搜索一次，把其他源补进列表。
  Future<void> _backgroundSearch(String q, CancelToken controller) async {
    try {
      final allResults = await _api.searchVideos(q);
      if (controller.isCancelled) return;
      final filtered = allResults.where((item) => item.title == q).toList();
      if (filtered.isEmpty) return;
      await _processAndSetResults(filtered, controller);
    } catch (_) {
      // 后台搜索失败不影响已展示的首选源
    }
  }

  /// 遍历所有启用的视频源进行搜索。
  ///
  /// 对应原 TS 版 `detailStore.ts:195-270` 的标准搜索分支。
  Future<void> _searchAllSources(String q, CancelToken controller) async {
    final List<ApiSite> resources;
    try {
      resources = await _api.getResources(cancelToken: controller);
    } catch (error) {
      if (controller.isCancelled) return;
      state = state.copyWith(
        error: '获取视频源失败：${_errorMessage(error)}',
        loading: false,
      );
      return;
    }

    if (controller.isCancelled) return;

    // 按设置里的「视频源开关」过滤
    final videoSource = ref.read(settingsProvider).videoSource;
    final enabledResources = videoSource.enabledAll
        ? resources
        : resources.where((r) => videoSource.sources[r.key] ?? false).toList();

    if (enabledResources.isEmpty) {
      state = state.copyWith(
        error: '没有可用的视频源，请检查设置或联系管理员',
        loading: false,
      );
      return;
    }

    var totalResults = 0;
    var firstResultFound = false;

    // 并发搜索所有启用的源；每个源内部按标题精确匹配。
    final results = await Future.wait(
      enabledResources.map((resource) async {
        try {
          final items = await _api.searchVideo(
            q,
            resource.key,
            cancelToken: controller,
          );
          return items;
        } catch (_) {
          // 单个源失败不影响其他源
          return const <SearchResult>[];
        }
      }),
    );

    if (controller.isCancelled) return;

    for (final items in results) {
      if (items.isEmpty) continue;
      totalResults += items.length;
      await _processAndSetResults(items, controller);
      if (!firstResultFound) {
        // 找到首个结果即停止 loading 指示
        state = state.copyWith(loading: false);
        firstResultFound = true;
      }
    }

    if (controller.isCancelled) return;

    if (totalResults == 0) {
      state = state.copyWith(
        error: '未找到 "$q" 的播放源，请尝试其他关键词或稍后重试',
        loading: false,
      );
      return;
    }

    state = state.copyWith(allSourcesLoaded: true);

    // 补齐收藏状态
    await _refreshFavoriteStatus();
  }

  /// 查询当前选中源的收藏状态。
  ///
  /// 对应原 TS 版 `detailStore.ts:271-292` 的收藏状态检查。
  Future<void> _refreshFavoriteStatus() async {
    final detail = state.detail;
    if (detail == null) return;

    final favoriteManager = ref.read(favoriteManagerProvider);
    try {
      final favorited = await favoriteManager.isFavorited(
        detail.source,
        detail.id.toString(),
      );
      state = state.copyWith(isFavorited: favorited);
    } catch (_) {
      // 收藏状态查询失败不阻塞
    }
  }

  /// 探测各源的分辨率并写入状态。
  ///
  /// 对应原 TS 版 `processAndSetResults()`（`detailStore.ts:67-110`）。
  Future<void> _processAndSetResults(
    List<SearchResult> results,
    CancelToken controller,
  ) async {
    final resultsWithResolution = await Future.wait(
      results.map((searchResult) async {
        String? resolution;
        if (searchResult.episodes.isNotEmpty) {
          try {
            resolution = await _resolver.getResolution(
              searchResult.episodes.first,
              cancelToken: controller,
            );
          } catch (_) {
            // 分辨率探测失败不影响主流程
          }
        }
        return searchResult.copyWith(resolution: resolution);
      }),
    );

    if (controller.isCancelled) return;

    final existingSources = state.searchResults.map((r) => r.source).toSet();
    final newResults =
        resultsWithResolution.where((r) => !existingSources.contains(r.source));
    final finalResults = [...state.searchResults, ...newResults];

    state = state.copyWith(
      searchResults: finalResults,
      sources: finalResults
          .map((r) => SourceSummary(
                source: r.source,
                sourceName: r.sourceName,
                resolution: r.resolution,
              ))
          .toList(),
      detail: state.detail ?? (finalResults.isNotEmpty ? finalResults.first : null),
    );
  }

  /// 切换当前播放源。
  ///
  /// 对应原 TS 版 `setDetail()`。
  Future<void> setDetail(SearchResult detail) async {
    // 切换源：剧集列表已变化，重置当前集高亮。
    state = state.copyWith(detail: detail, clearCurrentEpisodeIndex: true);

    final favoriteManager = ref.read(favoriteManagerProvider);
    try {
      final favorited = await favoriteManager.isFavorited(
        detail.source,
        detail.id.toString(),
      );
      state = state.copyWith(isFavorited: favorited);
    } catch (_) {
      // 收藏状态查询失败不阻塞
    }
  }

  /// 记录当前选中的剧集索引（用于剧集列表高亮当前集）。
  void setCurrentEpisode(int index) {
    state = state.copyWith(currentEpisodeIndex: index);
  }

  /// 中止当前搜索。
  void abort() {
    _controller?.cancel();
    _controller = null;
  }

  /// 切换收藏状态。
  ///
  /// 对应原 TS 版 `toggleFavorite()`（`detailStore.ts:343`）。
  Future<void> toggleFavorite() async {
    final detail = state.detail;
    if (detail == null) return;

    final favoriteManager = ref.read(favoriteManagerProvider);
    final item = Favorite(
      cover: detail.poster,
      title: detail.title,
      sourceName: detail.sourceName,
      totalEpisodes: detail.episodes.length,
      searchTitle: detail.title,
      year: detail.year,
    );

    final favorited = await favoriteManager.toggle(
      detail.source,
      detail.id.toString(),
      item,
    );
    state = state.copyWith(isFavorited: favorited);
  }

  /// 标记源为失败。
  ///
  /// 对应原 TS 版 `markSourceAsFailed()`（`detailStore.ts:347`）。
  void markSourceAsFailed(String source, String reason) {
    state = state.copyWith(
      failedSources: {...state.failedSources, source},
    );
  }

  /// 选出下一个可用源。
  ///
  /// 对应原 TS 版 `getNextAvailableSource()`（`detailStore.ts:358`）。
  SourceCandidate? getNextAvailableSource(
    String currentSource,
    int episodeIndex,
  ) {
    return SourceSelector.selectNextAvailable(
      candidates: state.searchResults
          .map(SourceCandidate.fromSearchResult)
          .toList(),
      currentSource: currentSource,
      failedSources: state.failedSources,
      episodeIndex: episodeIndex,
    );
  }

  /// 取指定源的剧集列表。
  ///
  /// 对应原 TS 版 `episodesSelectorBySource()`（`detailStore.ts:408`）。
  List<String> episodesBySource(String source) {
    final result = state.searchResults.firstWhere(
      (r) => r.source == source,
      orElse: () => const SearchResult(
        id: '',
        title: '',
        poster: '',
        episodes: [],
        source: '',
        sourceName: '',
        year: '',
      ),
    );
    return result.episodes;
  }

  String _errorMessage(Object error) {
    final text = friendlyError(error);
    return text.length > 120 ? '${text.substring(0, 120)}...' : text;
  }
}

/// M3U8 分辨率探测器 Provider。
final m3u8ResolverProvider = Provider<M3u8Resolver>((ref) {
  final resolver = M3u8Resolver();
  ref.onDispose(resolver.clearCache);
  return resolver;
});
