import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/api_models.dart';

/// 存储键。
///
/// 与原 TS 版 `services/storage.ts:9-16` 完全一致，
/// 保证迁移后新旧客户端可共用同一份服务端数据。
class StorageKeys {
  const StorageKeys._();

  static const String settings = 'mytv_settings';
  static const String playerSettings = 'mytv_player_settings';
  static const String favorites = 'mytv_favorites';
  static const String playRecords = 'mytv_play_records';
  static const String searchHistory = 'mytv_search_history';
  static const String loginCredentials = 'mytv_login_credentials';
}

/// 播放器设置（每部剧独立）。
class PlayerSettings {
  const PlayerSettings({
    this.introEndTime,
    this.outroStartTime,
    this.playbackRate,
  });

  /// 片头结束时间（秒）。
  final int? introEndTime;

  /// 片尾开始时间（秒）。
  final int? outroStartTime;

  /// 播放倍速。
  final double? playbackRate;

  /// 是否为空（无可保存的内容）。
  bool get isEmpty =>
      introEndTime == null && outroStartTime == null && playbackRate == null;

  Map<String, dynamic> toJson() => {
        if (introEndTime != null) 'introEndTime': introEndTime,
        if (outroStartTime != null) 'outroStartTime': outroStartTime,
        if (playbackRate != null) 'playbackRate': playbackRate,
      };

  factory PlayerSettings.fromJson(Map<String, dynamic> json) => PlayerSettings(
        introEndTime: json['introEndTime'] as int?,
        outroStartTime: json['outroStartTime'] as int?,
        playbackRate: (json['playbackRate'] as num?)?.toDouble(),
      );
}

/// 应用设置。
class AppSettings {
  const AppSettings({
    this.apiBaseUrl = '',
    this.remoteInputEnabled = true,
    this.videoSource = const VideoSourceSettings(),
    this.m3uUrl = '',
  });

  final String apiBaseUrl;
  final bool remoteInputEnabled;
  final VideoSourceSettings videoSource;
  final String m3uUrl;

  factory AppSettings.fromJson(Map<String, dynamic> json) => AppSettings(
        apiBaseUrl: json['apiBaseUrl'] as String? ?? '',
        remoteInputEnabled: json['remoteInputEnabled'] as bool? ?? true,
        videoSource: VideoSourceSettings.fromJson(
          json['videoSource'] as Map<String, dynamic>? ?? const {},
        ),
        m3uUrl: json['m3uUrl'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'apiBaseUrl': apiBaseUrl,
        'remoteInputEnabled': remoteInputEnabled,
        'videoSource': videoSource.toJson(),
        'm3uUrl': m3uUrl,
      };
}

/// 视频源开关设置。
class VideoSourceSettings {
  const VideoSourceSettings({
    this.enabledAll = true,
    this.sources = const {},
  });

  /// 是否启用全部源。
  final bool enabledAll;

  /// 各源单独开关。
  final Map<String, bool> sources;

  factory VideoSourceSettings.fromJson(Map<String, dynamic> json) =>
      VideoSourceSettings(
        enabledAll: json['enabledAll'] as bool? ?? true,
        sources: (json['sources'] as Map<String, dynamic>? ?? {})
            .map((key, value) => MapEntry(key, value == true)),
      );

  Map<String, dynamic> toJson() => {
        'enabledAll': enabledAll,
        'sources': sources,
      };
}

/// 登录凭据。
class LoginCredentials {
  const LoginCredentials({required this.username, required this.password});

  final String username;
  final String password;
}

/// 本地存储服务。
///
/// 对应原 TS 版 `services/storage.ts`（373 行）。
///
/// 关键差异：原 `LoginCredentialsManager`（`storage.ts:358-363`）把账号密码
/// **明文**写入 AsyncStorage。这里改用 `flutter_secure_storage`
/// （Keychain / Android Keystore），消除明文落盘。
class StorageService {
  StorageService({
    SharedPreferences? preferences,
    FlutterSecureStorage? secureStorage,
  })  : _secureStorage = secureStorage ??
            const FlutterSecureStorage(
              // flutter_secure_storage 9+ 默认即使用 AES-GCM + RSA 包装，
              // 无需再显式开启 encryptedSharedPreferences。
              aOptions: AndroidOptions(),
              // macOS：默认的 data protection keychain 需要
              // keychain-access-groups entitlement，而本工程使用 ad-hoc
              // 签名（无开发证书），会导致 errSecMissingEntitlement(-34018)，
              // 进而使登录凭据保存失败。改用传统 Keychain，无需该 entitlement。
              mOptions: MacOsOptions(usesDataProtectionKeychain: false),
            ),
        _preferences = preferences;

  final FlutterSecureStorage _secureStorage;
  SharedPreferences? _preferences;

  /// 初始化 Future（幂等）。
  Future<void>? _initFuture;

  /// 初始化本地存储。
  ///
  /// 幂等：重复调用返回同一个 Future。所有存储读写方法内部也会
  /// 自动等待初始化完成，因此调用方即使漏掉显式调用也不会抛错。
  Future<void> init() => _initFuture ??= _doInit();

  Future<void> _doInit() async {
    _preferences ??= await SharedPreferences.getInstance();
  }

  SharedPreferences get _prefs {
    final prefs = _preferences;
    if (prefs == null) {
      throw StateError('StorageService.init() 尚未调用');
    }
    return prefs;
  }

  /// 生成业务键。
  ///
  /// 对应原 TS 版 `generateKey()`（`storage.ts:50`）：格式为 `source+id`。
  /// 这是跨端必须保持一致的契约，勿改。
  static String generateKey(String source, String id) => '$source+$id';

  // --- 播放器设置（始终本地存储）---

  Future<Map<String, PlayerSettings>> getAllPlayerSettings() async {
    await init();
    final data = _prefs.getString(StorageKeys.playerSettings);
    if (data == null || data.isEmpty) return {};
    try {
      final decoded = jsonDecode(data) as Map<String, dynamic>;
      return decoded.map(
        (key, value) => MapEntry(
          key,
          PlayerSettings.fromJson(value as Map<String, dynamic>),
        ),
      );
    } catch (_) {
      return {};
    }
  }

  Future<PlayerSettings?> getPlayerSettings(String source, String id) async {
    await init();
    final all = await getAllPlayerSettings();
    return all[generateKey(source, id)];
  }

  Future<void> savePlayerSettings(
    String source,
    String id,
    PlayerSettings settings,
  ) async {
    await init();
    final all = await getAllPlayerSettings();
    final key = generateKey(source, id);
    if (settings.isEmpty) {
      all.remove(key);
    } else {
      final merged = PlayerSettings.fromJson({
        ...all[key]?.toJson() ?? const <String, dynamic>{},
        ...settings.toJson(),
      });
      all[key] = merged;
    }
    await _prefs.setString(
      StorageKeys.playerSettings,
      jsonEncode(all.map((k, v) => MapEntry(k, v.toJson()))),
    );
  }

  Future<void> removePlayerSettings(String source, String id) async {
    await init();
    final all = await getAllPlayerSettings();
    all.remove(generateKey(source, id));
    await _prefs.setString(
      StorageKeys.playerSettings,
      jsonEncode(all.map((k, v) => MapEntry(k, v.toJson()))),
    );
  }

  Future<void> clearAllPlayerSettings() async {
    await init();
    await _prefs.remove(StorageKeys.playerSettings);
  }

  // --- 应用设置 ---

  Future<AppSettings> getSettings() async {
    await init();
    const defaults = AppSettings();
    final data = _prefs.getString(StorageKeys.settings);
    if (data == null || data.isEmpty) return defaults;
    try {
      return AppSettings.fromJson(jsonDecode(data) as Map<String, dynamic>);
    } catch (_) {
      return defaults;
    }
  }

  Future<void> saveSettings(AppSettings settings) async {
    await init();
    await _prefs.setString(StorageKeys.settings, jsonEncode(settings.toJson()));
  }

  Future<void> resetSettings() async {
    await init();
    await _prefs.remove(StorageKeys.settings);
  }

  // --- 收藏（本地后端）---

  Future<Map<String, Favorite>> getAllLocalFavorites() async {
    await init();
    final data = _prefs.getString(StorageKeys.favorites);
    if (data == null || data.isEmpty) return {};
    try {
      final decoded = jsonDecode(data) as Map<String, dynamic>;
      return decoded.map(
        (key, value) => MapEntry(
          key,
          Favorite.fromJson(value as Map<String, dynamic>),
        ),
      );
    } catch (_) {
      return {};
    }
  }

  Future<void> setAllLocalFavorites(Map<String, Favorite> favorites) async {
    await init();
    await _prefs.setString(
      StorageKeys.favorites,
      jsonEncode(
        favorites.map((key, value) => MapEntry(key, value.toApiJson())),
      ),
    );
  }

  // --- 播放记录（本地后端）---

  Future<Map<String, PlayRecord>> getAllLocalPlayRecords() async {
    await init();
    final data = _prefs.getString(StorageKeys.playRecords);
    if (data == null || data.isEmpty) return {};
    try {
      final decoded = jsonDecode(data) as Map<String, dynamic>;
      return decoded.map(
        (key, value) => MapEntry(
          key,
          PlayRecord.fromJson(value as Map<String, dynamic>),
        ),
      );
    } catch (_) {
      return {};
    }
  }

  Future<void> setAllLocalPlayRecords(Map<String, PlayRecord> records) async {
    await init();
    await _prefs.setString(
      StorageKeys.playRecords,
      jsonEncode(
        records.map((key, value) => MapEntry(key, value.toLocalJson())),
      ),
    );
  }

  // --- 搜索历史（本地后端）---

  Future<List<String>> getLocalSearchHistory() async {
    await init();
    final data = _prefs.getString(StorageKeys.searchHistory);
    if (data == null || data.isEmpty) return [];
    try {
      final decoded = jsonDecode(data) as List<dynamic>;
      return decoded.map((e) => e.toString()).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> setLocalSearchHistory(List<String> history) async {
    await init();
    await _prefs.setString(StorageKeys.searchHistory, jsonEncode(history));
  }

  // --- 登录凭据（安全存储，不再明文落盘）---

  Future<LoginCredentials?> getLoginCredentials() async {
    await init();
    try {
      final username = await _secureStorage.read(key: StorageKeys.loginCredentials);
      if (username == null || username.isEmpty) return null;
      final password =
          await _secureStorage.read(key: '${StorageKeys.loginCredentials}_password');
      if (password == null) return null;
      return LoginCredentials(username: username, password: password);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveLoginCredentials(LoginCredentials credentials) async {
    await init();
    await _secureStorage.write(
      key: StorageKeys.loginCredentials,
      value: credentials.username,
    );
    await _secureStorage.write(
      key: '${StorageKeys.loginCredentials}_password',
      value: credentials.password,
    );
  }

  Future<void> clearLoginCredentials() async {
    await init();
    await _secureStorage.delete(key: StorageKeys.loginCredentials);
    await _secureStorage.delete(key: '${StorageKeys.loginCredentials}_password');
  }
}
