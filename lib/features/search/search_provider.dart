import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/api_models.dart';
import '../../data/providers/data_providers.dart';

/// 搜索页状态。
///
/// 对应原 TS 版 `app/search.tsx` 中的
/// `keyword` / `results` / `loading` / `error` 四个 `useState`。
class SearchState {
  const SearchState({
    this.keyword = '',
    this.results = const [],
    this.loading = false,
    this.error,
  });

  /// 当前关键词。
  final String keyword;

  /// 搜索结果。
  final List<SearchResult> results;

  /// 是否正在搜索。
  final bool loading;

  /// 错误信息。
  final String? error;

  SearchState copyWith({
    String? keyword,
    List<SearchResult>? results,
    bool? loading,
    String? error,
    bool clearError = false,
  }) {
    return SearchState(
      keyword: keyword ?? this.keyword,
      results: results ?? this.results,
      loading: loading ?? this.loading,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// 搜索状态 Provider。
///
/// 对应原 TS 版 `app/search.tsx` 的组件内状态。
final searchProvider = NotifierProvider<SearchNotifier, SearchState>(
  SearchNotifier.new,
);

/// 搜索控制器。
class SearchNotifier extends Notifier<SearchState> {
  @override
  SearchState build() => const SearchState();

  /// 执行搜索。
  ///
  /// 对应原 TS 版 `handleSearch()`（`search.tsx:57-79`）。
  ///
  /// 原版在关键词为空时收起键盘直接返回，这里同样忽略空关键词。
  Future<void> search(String term) async {
    final trimmed = term.trim();
    if (trimmed.isEmpty) return;

    state = state.copyWith(
      keyword: trimmed,
      loading: true,
      clearError: true,
    );

    try {
      final results = await ref.read(apiClientProvider).searchVideos(trimmed);
      if (results.isEmpty) {
        state = state.copyWith(
          results: const [],
          loading: false,
          error: '没有找到相关内容',
        );
        return;
      }
      state = state.copyWith(
        results: results,
        loading: false,
        clearError: true,
      );
    } catch (_) {
      state = state.copyWith(
        loading: false,
        error: '搜索失败，请稍后重试。',
      );
    }
  }

  /// 清空搜索结果。
  void clear() {
    state = const SearchState();
  }
}
