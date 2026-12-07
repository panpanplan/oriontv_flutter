import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api/api_client.dart';
import '../../data/models/api_models.dart';
import '../../data/providers/data_providers.dart';
import '../../data/storage/managers.dart';
import '../auth/auth_provider.dart';
import '../bootstrap/bootstrap_provider.dart';

/// 首页内容条目。
///
/// 对应原 TS 版 `stores/homeStore.ts` 的 `RowItem`：
/// 搜索结果与播放记录的联合类型，额外带播放进度信息。
class HomeRowItem {
  const HomeRowItem({
    required this.id,
    required this.source,
    required this.title,
    required this.poster,
    this.progress,
    this.playTime,
    this.lastPlayed,
    this.episodeIndex,
    this.sourceName,
    this.totalEpisodes,
    this.year,
    this.rate,
  });

  final String id;
  final String source;
  final String title;
  final String poster;

  /// 播放进度（0.0 ~ 1.0）。
  final double? progress;

  /// 已播放时长（秒）。
  final int? playTime;

  /// 最后播放时间（毫秒时间戳）。
  final int? lastPlayed;

  /// 集索引（1 基）。
  final int? episodeIndex;
  final String? sourceName;
  final int? totalEpisodes;
  final String? year;
  final String? rate;

  /// 从播放记录构造。
  factory HomeRowItem.fromPlayRecord(
    String key,
    PlayRecord record, {
    int? totalTime,
  }) {
    // key 格式为 `source+id`
    final separatorIndex = key.indexOf('+');
    final source = separatorIndex > 0 ? key.substring(0, separatorIndex) : key;
    final id = separatorIndex > 0 ? key.substring(separatorIndex + 1) : key;

    final progress = (totalTime != null && totalTime > 0)
        ? (record.playTime / totalTime).clamp(0.0, 1.0)
        : null;

    return HomeRowItem(
      id: id,
      source: source,
      title: record.title,
      poster: record.cover,
      progress: progress,
      playTime: record.playTime,
      lastPlayed: record.saveTime,
      episodeIndex: record.index,
      sourceName: record.sourceName,
      totalEpisodes: record.totalEpisodes,
      year: record.year,
    );
  }

  /// 从搜索结果构造。
  factory HomeRowItem.fromSearchResult(SearchResult result, int index) {
    return HomeRowItem(
      id: result.id.toString(),
      source: result.source,
      title: result.title,
      poster: result.poster,
      sourceName: result.sourceName,
      totalEpisodes: result.episodes.length,
      year: result.year,
      rate: result.resolution,
    );
  }
}

/// 首页分类。
///
/// 对应原 TS 版 `stores/homeStore.ts` 的 `Category` 接口。
class HomeCategory {
  const HomeCategory({
    required this.title,
    this.type,
    this.tag,
    this.tags,
  });

  final String title;

  /// `movie` / `tv` / `record`。
  final String? type;

  /// 单标签（与 [tags] 二选一）。
  final String? tag;

  /// 多标签。
  final List<String>? tags;

  /// 是否为「最近播放」分类。
  bool get isRecord => type == 'record';

  /// 是否为单标签分类。
  bool get isSingleTag => tag != null;
}

/// 默认选中的分类（「最近播放」）。
const HomeCategory kDefaultCategory = HomeCategory(title: '最近播放', type: 'record');

/// 初始分类列表。
///
/// 与原 TS 版 `initialCategories`（`homeStore.ts:28-56`）逐条一致。
const List<HomeCategory> initialCategories = [
  kDefaultCategory,
  HomeCategory(title: '热门剧集', type: 'tv', tag: '热门'),
  HomeCategory(
    title: '电视剧',
    type: 'tv',
    tags: ['国产剧', '美剧', '英剧', '韩剧', '日剧', '港剧', '日本动画', '动画'],
  ),
  HomeCategory(
    title: '电影',
    type: 'movie',
    tags: [
      '热门',
      '最新',
      '经典',
      '豆瓣高分',
      '冷门佳片',
      '华语',
      '欧美',
      '韩国',
      '日本',
      '动作',
      '喜剧',
      '爱情',
      '科幻',
      '悬疑',
      '恐怖',
    ],
  ),
  HomeCategory(title: '综艺', type: 'tv', tag: '综艺'),
  HomeCategory(title: '豆瓣 Top250', type: 'movie', tag: 'top250'),
];

/// 首页状态。
class HomeState {
  const HomeState({
    this.categories = initialCategories,
    this.selectedCategory = kDefaultCategory,
    this.contentData = const [],
    this.loading = true,
    this.loadingMore = false,
    this.error,
    this.loadMoreError,
    this.pageStart = 0,
    this.hasMore = true,
  });

  final List<HomeCategory> categories;
  final HomeCategory selectedCategory;
  final List<HomeRowItem> contentData;
  final bool loading;
  final bool loadingMore;

  /// 首次加载失败的错误（此时列表为空，走全屏错误态）。
  final String? error;

  /// 分页加载失败的错误（列表已有内容，仅在底部提示并可重试）。
  ///
  /// 与 [error] 分离：分页失败不应清空已展示的列表。
  final String? loadMoreError;

  /// 已加载的条目数（分页偏移）。
  final int pageStart;

  /// 是否还有更多。
  final bool hasMore;

  HomeState copyWith({
    List<HomeCategory>? categories,
    HomeCategory? selectedCategory,
    List<HomeRowItem>? contentData,
    bool? loading,
    bool? loadingMore,
    String? error,
    bool clearError = false,
    String? loadMoreError,
    bool clearLoadMoreError = false,
    int? pageStart,
    bool? hasMore,
  }) {
    return HomeState(
      categories: categories ?? this.categories,
      selectedCategory: selectedCategory ?? this.selectedCategory,
      contentData: contentData ?? this.contentData,
      loading: loading ?? this.loading,
      loadingMore: loadingMore ?? this.loadingMore,
      error: clearError ? null : (error ?? this.error),
      loadMoreError: clearLoadMoreError
          ? null
          : (loadMoreError ?? this.loadMoreError),
      pageStart: pageStart ?? this.pageStart,
      hasMore: hasMore ?? this.hasMore,
    );
  }
}

/// 首页 Provider。
final homeProvider = NotifierProvider<HomeNotifier, HomeState>(HomeNotifier.new);

/// 首页控制器。
class HomeNotifier extends Notifier<HomeState> {
  @override
  HomeState build() {
    // 登录成功后重新拉取：启动时未登录读不到服务端的播放记录，
    // 等用户登录完必须刷新，否则「最近播放」会一直空着。
    ref.listen<bool>(authProvider.select((s) => s.isLoggedIn), (prev, next) {
      // 首次加载（state.loading 为 true）时已经在等待启动流程，
      // 不必重复触发。
      if (next && prev != true && !state.loading) {
        fetchInitialData();
      }
    });
    return const HomeState();
  }

  /// 首次加载数据。
  Future<void> fetchInitialData() async {
    state = state.copyWith(
      loading: true,
      contentData: const [],
      pageStart: 0,
      hasMore: true,
      clearError: true,
      clearLoadMoreError: true,
    );

    try {
      // 先等启动流程完成（对应原版 `fetchInitialData` 开头的
      // `await checkLoginStatus()`）：服务器配置决定存储后端，
      // 未登录时服务端记录读不到，此时加载只会拿到空数据。
      await ref.read(appBootstrapProvider.future);

      if (state.selectedCategory.isRecord) {
        await _loadRecords();
      } else {
        await _loadDouban(pageStart: 0);
      }
    } catch (error) {
      state = state.copyWith(
        loading: false,
        error: '加载失败：${friendlyError(error)}',
      );
    }
  }

  /// 加载更多。
  Future<void> loadMoreData() async {
    if (state.loadingMore || !state.hasMore || state.loading) return;

    state = state.copyWith(loadingMore: true);

    try {
      if (state.selectedCategory.isRecord) {
        // 播放记录是一次性加载，无分页
        state = state.copyWith(loadingMore: false, hasMore: false);
        return;
      }
      await _loadDouban(pageStart: state.pageStart);
    } catch (error) {
      // 分页失败：只标记 loadMoreError，保留已展示的列表，
      // 由 UI 在底部显示「重试」，而不是替换成全屏错误页。
      state = state.copyWith(
        loadingMore: false,
        loadMoreError: '加载失败：${friendlyError(error)}',
      );
    }
  }

  /// 加载播放记录。
  Future<void> _loadRecords() async {
    // 原版 `homeStore.loadMoreData()`：服务端存储模式下未登录时
    // 直接把列表置空，不报错——避免刚启动就弹出「加载失败」。
    final isServerBackend =
        ref.read(storageBackendProvider) == StorageBackend.server;
    if (isServerBackend && !ref.read(authProvider).isLoggedIn) {
      state = state.copyWith(
        contentData: const [],
        loading: false,
        loadingMore: false,
        hasMore: false,
      );
      return;
    }

    final playRecordManager = ref.read(playRecordManagerProvider);
    final records = await playRecordManager.getAll();

    final items = records.entries
        .map((entry) => HomeRowItem.fromPlayRecord(
              entry.key,
              entry.value,
              totalTime: entry.value.totalTime,
            ))
        .toList()
      // 按最后播放时间倒序
      ..sort((a, b) => (b.lastPlayed ?? 0).compareTo(a.lastPlayed ?? 0));

    state = state.copyWith(
      contentData: items,
      loading: false,
      loadingMore: false,
      hasMore: false,
    );
  }

  /// 加载豆瓣榜单数据。
  Future<void> _loadDouban({required int pageStart}) async {
    final api = ref.read(apiClientProvider);
    final category = state.selectedCategory;

    final type = category.type ?? 'movie';

    if (category.isSingleTag) {
      // 单标签分类：一次拉取全部
      final response = await api.getDoubanData(
        type: type,
        tag: category.tag!,
        pageSize: 100,
        pageStart: 0,
      );

      final items = response.list
          .asMap()
          .entries
          .map((entry) => HomeRowItem(
                id: '${category.tag}-${entry.key}',
                source: 'douban',
                title: entry.value.title,
                poster: entry.value.poster,
                rate: entry.value.rate,
                sourceName: category.title,
              ))
          .toList();

      state = state.copyWith(
        contentData: items,
        loading: false,
        loadingMore: false,
        hasMore: false,
        pageStart: items.length,
        clearLoadMoreError: true,
      );
      return;
    }

    // 多标签分类：逐个标签拉取并合并
    final tags = category.tags ?? const <String>[];
    final allItems = <HomeRowItem>[];

    for (final tag in tags) {
      try {
        final response = await api.getDoubanData(
          type: type,
          tag: tag,
          pageSize: 20,
          pageStart: pageStart,
        );
        allItems.addAll(
          response.list.asMap().entries.map(
                (entry) => HomeRowItem(
                  id: '$tag-${entry.key}',
                  source: 'douban',
                  title: entry.value.title,
                  poster: entry.value.poster,
                  rate: entry.value.rate,
                  sourceName: tag,
                ),
              ),
        );
      } catch (_) {
        // 单个标签失败不影响其他标签
        continue;
      }
    }

    state = state.copyWith(
      contentData: [...state.contentData, ...allItems],
      loading: false,
      loadingMore: false,
      hasMore: allItems.isNotEmpty,
      pageStart: pageStart + 1,
      clearLoadMoreError: true,
    );
  }

  /// 切换分类。
  Future<void> selectCategory(HomeCategory category) async {
    if (category.title == state.selectedCategory.title) return;
    state = state.copyWith(
      selectedCategory: category,
      contentData: const [],
      pageStart: 0,
      hasMore: true,
    );
    await fetchInitialData();
  }

  /// 刷新播放记录。
  Future<void> refreshPlayRecords() async {
    if (!state.selectedCategory.isRecord) return;
    await _loadRecords();
  }

  /// 清除错误。
  void clearError() {
    state = state.copyWith(clearError: true);
  }

  /// 清除分页加载错误。
  void clearLoadMoreError() {
    state = state.copyWith(clearLoadMoreError: true);
  }

  /// 重试分页加载（底部错误态的「重试」按钮调用）。
  Future<void> retryLoadMore() async {
    state = state.copyWith(clearLoadMoreError: true);
    await loadMoreData();
  }
}
