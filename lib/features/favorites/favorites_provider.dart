import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api/api_client.dart';
import '../../data/models/api_models.dart';
import '../../data/providers/data_providers.dart';

/// 收藏条目（含存储键）。
///
/// 对应原 TS 版 `stores/favoritesStore.ts` 的
/// `Favorite & { key: string }`。
class FavoriteItem {
  const FavoriteItem({required this.key, required this.favorite});

  /// 存储键，格式为 `source+id`。
  final String key;

  final Favorite favorite;

  /// 从存储键解析出源。
  String get source {
    final index = key.indexOf('+');
    return index > 0 ? key.substring(0, index) : key;
  }

  /// 从存储键解析出 ID。
  String get id {
    final index = key.indexOf('+');
    return index > 0 ? key.substring(index + 1) : key;
  }
}

/// 收藏页状态。
class FavoritesState {
  const FavoritesState({
    this.items = const [],
    this.loading = false,
    this.error,
  });

  final List<FavoriteItem> items;
  final bool loading;
  final String? error;

  FavoritesState copyWith({
    List<FavoriteItem>? items,
    bool? loading,
    String? error,
    bool clearError = false,
  }) {
    return FavoritesState(
      items: items ?? this.items,
      loading: loading ?? this.loading,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// 收藏 Provider。
///
/// 对应原 TS 版 `useFavoritesStore`。
final favoritesProvider =
    NotifierProvider<FavoritesNotifier, FavoritesState>(FavoritesNotifier.new);

/// 收藏控制器。
class FavoritesNotifier extends Notifier<FavoritesState> {
  @override
  FavoritesState build() => const FavoritesState();

  /// 拉取收藏列表。
  ///
  /// 对应原 TS 版 `fetchFavorites()`（`favoritesStore.ts:15-29`）。
  Future<void> fetchFavorites() async {
    state = state.copyWith(loading: true, clearError: true);

    try {
      final favorites = await ref.read(favoriteManagerProvider).getAll();
      final items = favorites.entries
          .map((entry) => FavoriteItem(key: entry.key, favorite: entry.value))
          .toList();

      state = state.copyWith(items: items, loading: false);
    } catch (error) {
      state = state.copyWith(
        loading: false,
        error: friendlyError(error),
      );
    }
  }
}
