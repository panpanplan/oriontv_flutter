/// API 数据模型。
///
/// 对应原 TS 版 `services/api.ts` 中的接口定义（1:1 迁移）。
library;

/// 豆瓣榜单条目。
class DoubanItem {
  const DoubanItem({
    required this.title,
    required this.poster,
    this.rate,
  });

  final String title;
  final String poster;
  final String? rate;

  factory DoubanItem.fromJson(Map<String, dynamic> json) => DoubanItem(
        title: json['title'] as String? ?? '',
        poster: json['poster'] as String? ?? '',
        rate: json['rate'] as String?,
      );
}

/// 豆瓣榜单响应。
class DoubanResponse {
  const DoubanResponse({
    required this.code,
    required this.message,
    required this.list,
  });

  final int code;
  final String message;
  final List<DoubanItem> list;

  factory DoubanResponse.fromJson(Map<String, dynamic> json) => DoubanResponse(
        code: json['code'] as int? ?? 0,
        message: json['message'] as String? ?? '',
        list: (json['list'] as List<dynamic>? ?? [])
            .map((e) => DoubanItem.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

/// 视频详情。
class VideoDetail {
  const VideoDetail({
    required this.id,
    required this.title,
    required this.poster,
    required this.source,
    required this.sourceName,
    this.desc,
    this.type,
    this.year,
    this.area,
    this.director,
    this.actor,
    this.remarks,
  });

  final String id;
  final String title;
  final String poster;
  final String source;
  final String sourceName;
  final String? desc;
  final String? type;
  final String? year;
  final String? area;
  final String? director;
  final String? actor;
  final String? remarks;

  factory VideoDetail.fromJson(Map<String, dynamic> json) => VideoDetail(
        id: json['id']?.toString() ?? '',
        title: json['title'] as String? ?? '',
        poster: json['poster'] as String? ?? '',
        source: json['source'] as String? ?? '',
        sourceName: json['source_name'] as String? ?? '',
        desc: json['desc'] as String?,
        type: json['type'] as String?,
        year: json['year'] as String?,
        area: json['area'] as String?,
        director: json['director'] as String?,
        actor: json['actor'] as String?,
        remarks: json['remarks'] as String?,
      );
}

/// 搜索结果条目。
class SearchResult {
  const SearchResult({
    required this.id,
    required this.title,
    required this.poster,
    required this.episodes,
    required this.source,
    required this.sourceName,
    required this.year,
    this.class_,
    this.desc,
    this.typeName,
    this.resolution,
  });

  /// 视频 ID。
  ///
  /// 原 TS 版声明为 `number`，但服务端（LunaTV）实际返回字符串
  /// （如 `"48855"`），这里用 String 承接并兼容数字输入。
  final String id;
  final String title;
  final String poster;

  /// 剧集列表：每一项为可直接播放的 URL。
  final List<String> episodes;
  final String source;
  final String sourceName;

  /// 分类（API 字段名为 `class`，Dart 关键字冲突故重命名）。
  final String? class_;
  final String year;
  final String? desc;
  final String? typeName;

  /// 分辨率标识（如 "1080p"）。
  ///
  /// 原 TS 版 `SearchResult` 接口未声明此字段，但换源逻辑实际依赖它
  /// （`detailStore.ts:384` 读取 `result.resolution`），此处显式补齐。
  final String? resolution;

  factory SearchResult.fromJson(Map<String, dynamic> json) => SearchResult(
        id: json['id']?.toString() ?? '',
        title: json['title'] as String? ?? '',
        poster: json['poster'] as String? ?? '',
        episodes: (json['episodes'] as List<dynamic>? ?? [])
            .map((e) => e.toString())
            .toList(),
        source: json['source'] as String? ?? '',
        sourceName: json['source_name'] as String? ?? '',
        class_: json['class'] as String?,
        year: json['year'] as String? ?? '',
        desc: json['desc'] as String?,
        typeName: json['type_name'] as String?,
        resolution: json['resolution'] as String?,
      );

  /// 复制并覆盖指定字段。
  SearchResult copyWith({
    String? id,
    String? title,
    String? poster,
    List<String>? episodes,
    String? source,
    String? sourceName,
    String? class_,
    String? year,
    String? desc,
    String? typeName,
    String? resolution,
  }) {
    return SearchResult(
      id: id ?? this.id,
      title: title ?? this.title,
      poster: poster ?? this.poster,
      episodes: episodes ?? this.episodes,
      source: source ?? this.source,
      sourceName: sourceName ?? this.sourceName,
      class_: class_ ?? this.class_,
      year: year ?? this.year,
      desc: desc ?? this.desc,
      typeName: typeName ?? this.typeName,
      resolution: resolution ?? this.resolution,
    );
  }
}

/// 收藏条目。
class Favorite {
  const Favorite({
    required this.cover,
    required this.title,
    required this.sourceName,
    required this.totalEpisodes,
    required this.searchTitle,
    required this.year,
    this.saveTime,
  });

  final String cover;
  final String title;
  final String sourceName;
  final int totalEpisodes;
  final String searchTitle;
  final String year;
  final int? saveTime;

  factory Favorite.fromJson(Map<String, dynamic> json) => Favorite(
        cover: json['cover'] as String? ?? '',
        title: json['title'] as String? ?? '',
        sourceName: json['source_name'] as String? ?? '',
        totalEpisodes: json['total_episodes'] as int? ?? 0,
        searchTitle: json['search_title'] as String? ?? '',
        year: json['year'] as String? ?? '',
        saveTime: json['save_time'] as int?,
      );

  /// 转为提交给服务端的 JSON（不含 save_time，由服务端维护）。
  Map<String, dynamic> toApiJson() => {
        'cover': cover,
        'title': title,
        'source_name': sourceName,
        'total_episodes': totalEpisodes,
        'search_title': searchTitle,
        'year': year,
        if (saveTime != null) 'save_time': saveTime,
      };
}

/// 播放记录。
class PlayRecord {
  const PlayRecord({
    required this.title,
    required this.sourceName,
    required this.cover,
    required this.index,
    required this.totalEpisodes,
    required this.playTime,
    required this.totalTime,
    required this.saveTime,
    required this.year,
    this.introEndTime,
    this.outroStartTime,
  });

  final String title;
  final String sourceName;
  final String cover;

  /// 当前播放到第几集（0 基）。
  final int index;
  final int totalEpisodes;

  /// 已播放时长（秒）。
  final int playTime;

  /// 视频总时长（秒）。
  final int totalTime;

  /// 记录保存时间（毫秒时间戳）。
  final int saveTime;
  final String year;

  /// 片头结束时间（秒）。
  final int? introEndTime;

  /// 片尾开始时间（秒）。
  final int? outroStartTime;

  factory PlayRecord.fromJson(Map<String, dynamic> json) => PlayRecord(
        title: json['title'] as String? ?? '',
        sourceName: json['source_name'] as String? ?? '',
        cover: json['cover'] as String? ?? '',
        index: json['index'] as int? ?? 0,
        totalEpisodes: json['total_episodes'] as int? ?? 0,
        playTime: json['play_time'] as int? ?? 0,
        totalTime: json['total_time'] as int? ?? 0,
        saveTime: json['save_time'] as int? ?? 0,
        year: json['year'] as String? ?? '',
        introEndTime: json['introEndTime'] as int?,
        outroStartTime: json['outroStartTime'] as int?,
      );

  /// 转为提交给服务端的 JSON。
  ///
  /// 对应原 TS 版 `PlayRecordManager.save()`：片头/片尾时间不进服务端，
  /// 只保存在本地 `mytv_player_settings`。
  Map<String, dynamic> toApiJson() => {
        'title': title,
        'source_name': sourceName,
        'cover': cover,
        'index': index,
        'total_episodes': totalEpisodes,
        'play_time': playTime,
        'total_time': totalTime,
        'save_time': saveTime,
        'year': year,
      };

  /// 转为本地存储 JSON（供 `mytv_play_records` 使用）。
  Map<String, dynamic> toLocalJson() => {
        ...toApiJson(),
        if (introEndTime != null) 'introEndTime': introEndTime,
        if (outroStartTime != null) 'outroStartTime': outroStartTime,
      };
}

/// 视频源站点配置。
class ApiSite {
  const ApiSite({
    required this.key,
    required this.api,
    required this.name,
    this.detail,
  });

  final String key;
  final String api;
  final String name;
  final String? detail;

  factory ApiSite.fromJson(Map<String, dynamic> json) => ApiSite(
        key: json['key'] as String? ?? '',
        api: json['api'] as String? ?? '',
        name: json['name'] as String? ?? '',
        detail: json['detail'] as String?,
      );
}

/// 服务端配置。
class ServerConfig {
  const ServerConfig({
    required this.siteName,
    required this.storageType,
  });

  final String siteName;

  /// 存储类型：`localstorage` 表示免登录，`redis` 等表示需要账号。
  final String storageType;

  /// 是否为免登录模式。
  bool get isLocalStorage => storageType == 'localstorage';

  factory ServerConfig.fromJson(Map<String, dynamic> json) => ServerConfig(
        siteName: json['SiteName'] as String? ?? '',
        storageType: json['StorageType'] as String? ?? 'localstorage',
      );
}
