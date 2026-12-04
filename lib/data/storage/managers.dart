import '../api/api_client.dart';
import '../models/api_models.dart';
import 'storage_service.dart';

/// 存储后端类型。
///
/// 对应原 TS 版 `services/storageConfig.ts` 的 `getStorageType()`。
enum StorageBackend {
  /// 本地存储，免登录。
  localStorage,

  /// 服务端存储（redis 等），需账号。
  server,
}

/// 收藏管理器。
///
/// 对应原 TS 版 `FavoriteManager`（`storage.ts:101-170`）。
/// 根据服务端配置的存储类型在本地与服务端之间切换。
class FavoriteManager {
  FavoriteManager({
    required StorageService storage,
    required ApiClient api,
    required StorageBackend Function() getStorageType,
  })  : _storage = storage,
        _api = api,
        _getStorageType = getStorageType;

  final StorageService _storage;
  final ApiClient _api;
  final StorageBackend Function() _getStorageType;

  bool get _isLocal => _getStorageType() == StorageBackend.localStorage;

  /// 获取全部收藏。
  Future<Map<String, Favorite>> getAll() async {
    if (_isLocal) return _storage.getAllLocalFavorites();
    return _api.getFavorites();
  }

  /// 保存收藏。
  Future<void> save(String source, String id, Favorite item) async {
    final key = StorageService.generateKey(source, id);
    if (_isLocal) {
      final all = await _storage.getAllLocalFavorites();
      all[key] = Favorite(
        cover: item.cover,
        title: item.title,
        sourceName: item.sourceName,
        totalEpisodes: item.totalEpisodes,
        searchTitle: item.searchTitle,
        year: item.year,
        saveTime: DateTime.now().millisecondsSinceEpoch,
      );
      await _storage.setAllLocalFavorites(all);
      return;
    }
    await _api.addFavorite(key, item);
  }

  /// 删除收藏。
  Future<void> remove(String source, String id) async {
    final key = StorageService.generateKey(source, id);
    if (_isLocal) {
      final all = await _storage.getAllLocalFavorites();
      all.remove(key);
      await _storage.setAllLocalFavorites(all);
      return;
    }
    await _api.deleteFavorite(key);
  }

  /// 是否已收藏。
  Future<bool> isFavorited(String source, String id) async {
    final key = StorageService.generateKey(source, id);
    if (_isLocal) {
      final all = await _storage.getAllLocalFavorites();
      return all.containsKey(key);
    }
    final favorite = await _api.getFavorite(key);
    return favorite != null;
  }

  /// 切换收藏状态，返回切换后的状态。
  Future<bool> toggle(String source, String id, Favorite item) async {
    final favorited = await isFavorited(source, id);
    if (favorited) {
      await remove(source, id);
      return false;
    }
    await save(source, id, item);
    return true;
  }

  /// 清空全部收藏。
  Future<void> clearAll() async {
    if (_isLocal) {
      await _storage.setAllLocalFavorites({});
      return;
    }
    await _api.deleteFavorite();
  }
}

/// 播放记录管理器。
///
/// 对应原 TS 版 `PlayRecordManager`（`storage.ts:172-271`）。
///
/// 关键语义：片头/片尾时间（introEndTime / outroStartTime）**始终只存本地**，
/// 服务端只保存播放进度本身。
class PlayRecordManager {
  PlayRecordManager({
    required StorageService storage,
    required ApiClient api,
    required StorageBackend Function() getStorageType,
  })  : _storage = storage,
        _api = api,
        _getStorageType = getStorageType;

  final StorageService _storage;
  final ApiClient _api;
  final StorageBackend Function() _getStorageType;

  bool get _isLocal => _getStorageType() == StorageBackend.localStorage;

  /// 获取全部播放记录，并合并本地的播放器设置。
  Future<Map<String, PlayRecord>> getAll() async {
    final Map<String, PlayRecord> records;
    if (_isLocal) {
      records = await _storage.getAllLocalPlayRecords();
    } else {
      records = await _api.getPlayRecords();
    }

    final localSettings = await _storage.getAllPlayerSettings();
    final merged = <String, PlayRecord>{};
    for (final entry in records.entries) {
      final record = entry.value;
      final settings = localSettings[entry.key];
      merged[entry.key] = PlayRecord(
        title: record.title,
        sourceName: record.sourceName,
        cover: record.cover,
        index: record.index,
        totalEpisodes: record.totalEpisodes,
        playTime: record.playTime,
        totalTime: record.totalTime,
        saveTime: record.saveTime,
        year: record.year,
        introEndTime: settings?.introEndTime,
        outroStartTime: settings?.outroStartTime,
      );
    }
    return merged;
  }

  /// 保存播放记录。
  Future<void> save(String source, String id, PlayRecord record) async {
    final key = StorageService.generateKey(source, id);

    // 播放器设置始终保存到本地
    await _storage.savePlayerSettings(
      source,
      id,
      PlayerSettings(
        introEndTime: record.introEndTime,
        outroStartTime: record.outroStartTime,
      ),
    );

    if (_isLocal) {
      final all = await _storage.getAllLocalPlayRecords();
      all[key] = PlayRecord(
        title: record.title,
        sourceName: record.sourceName,
        cover: record.cover,
        index: record.index,
        totalEpisodes: record.totalEpisodes,
        playTime: record.playTime,
        totalTime: record.totalTime,
        saveTime: record.saveTime,
        year: record.year,
      );
      await _storage.setAllLocalPlayRecords(all);
      return;
    }

    await _api.savePlayRecord(key, record);
  }

  /// 获取单条播放记录。
  Future<PlayRecord?> get(String source, String id) async {
    final records = await getAll();
    return records[StorageService.generateKey(source, id)];
  }

  /// 删除播放记录。
  Future<void> remove(String source, String id) async {
    await _storage.removePlayerSettings(source, id);

    final key = StorageService.generateKey(source, id);
    if (_isLocal) {
      final all = await _storage.getAllLocalPlayRecords();
      all.remove(key);
      await _storage.setAllLocalPlayRecords(all);
      return;
    }
    await _api.deletePlayRecord(key);
  }

  /// 清空全部播放记录。
  Future<void> clearAll() async {
    await _storage.clearAllPlayerSettings();
    if (_isLocal) {
      await _storage.setAllLocalPlayRecords({});
      return;
    }
    await _api.deletePlayRecord();
  }
}

/// 搜索历史管理器。
///
/// 对应原 TS 版 `SearchHistoryManager`（`storage.ts:273-312`）。
class SearchHistoryManager {
  SearchHistoryManager({
    required StorageService storage,
    required ApiClient api,
    required StorageBackend Function() getStorageType,
  })  : _storage = storage,
        _api = api,
        _getStorageType = getStorageType;

  final StorageService _storage;
  final ApiClient _api;
  final StorageBackend Function() _getStorageType;

  bool get _isLocal => _getStorageType() == StorageBackend.localStorage;

  /// 搜索历史上限，与原实现一致。
  static const int maxHistoryCount = 20;

  /// 获取搜索历史。
  Future<List<String>> get() async {
    if (_isLocal) return _storage.getLocalSearchHistory();
    return _api.getSearchHistory();
  }

  /// 添加搜索历史（去重并置顶）。
  Future<void> add(String keyword) async {
    final trimmed = keyword.trim();
    if (trimmed.isEmpty) return;

    if (_isLocal) {
      var history = await _storage.getLocalSearchHistory();
      history = [
        trimmed,
        ...history.where((k) => k != trimmed),
      ].take(maxHistoryCount).toList();
      await _storage.setLocalSearchHistory(history);
      return;
    }
    await _api.addSearchHistory(trimmed);
  }

  /// 删除搜索历史（不传 keyword 则清空全部）。
  Future<void> remove([String? keyword]) async {
    if (_isLocal) {
      if (keyword == null) {
        await _storage.setLocalSearchHistory([]);
        return;
      }
      final history = await _storage.getLocalSearchHistory();
      await _storage.setLocalSearchHistory(
        history.where((k) => k != keyword).toList(),
      );
      return;
    }
    await _api.deleteSearchHistory(keyword);
  }
}
