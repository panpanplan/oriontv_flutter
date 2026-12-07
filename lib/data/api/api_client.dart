import 'dart:convert';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import '../models/api_models.dart';

/// API 异常。
///
/// 原 TS 版通过抛出 `Error("UNAUTHORIZED")` / `Error("API_URL_NOT_SET")` 区分，
/// 这里用类型化的异常替代，便于上层精确捕获。
class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode});

  /// 未配置 API 地址。
  static const String urlNotSet = 'API_URL_NOT_SET';

  /// 未授权 / 会话过期。
  static const String unauthorized = 'UNAUTHORIZED';

  final String message;
  final int? statusCode;

  /// 是否为未授权错误。
  bool get isUnauthorized => message == unauthorized;

  /// 是否为未配置地址错误。
  bool get isUrlNotSet => message == urlNotSet;

  @override
  String toString() =>
      'ApiException($message${statusCode != null ? ', status: $statusCode' : ''})';
}

/// 把任意异常转成面向用户的友好文案。
///
/// 网络层抛出的 [DioException]（超时 / 断网 / 5xx 等）已在
/// [ApiClient._request] 内转换成 [ApiException]；这里统一取可读文案，
/// 避免界面出现 `DioException [connection timeout]: ...` 这类原始输出。
String friendlyError(Object error) {
  if (error is ApiException) return _friendlyApiMessage(error);
  if (error is DioException) return _friendlyDioMessage(error);
  return '操作失败，请稍后重试';
}

String _friendlyApiMessage(ApiException e) {
  if (e.isUrlNotSet) return '请先在设置中配置 API 地址';
  if (e.isUnauthorized) return '登录已过期，请重新登录';
  final code = e.statusCode;
  if (code != null) {
    if (code == 404) return '请求的资源不存在（404）';
    if (code == 403) return '没有访问权限（403）';
    if (code >= 500) return '服务器开小差了，请稍后重试（$code）';
    return '请求失败（HTTP $code）';
  }
  return e.message;
}

String _friendlyDioMessage(DioException e) {
  switch (e.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.transformTimeout:
      return '网络连接超时，请检查网络后重试';
    case DioExceptionType.connectionError:
      return '无法连接服务器，请检查网络或 API 地址';
    case DioExceptionType.badCertificate:
      return '证书校验失败，请检查服务器证书或 API 地址';
    case DioExceptionType.badResponse:
      final code = e.response?.statusCode;
      if (code != null && code >= 500) return '服务器开小差了，请稍后重试';
      return '请求失败${code != null ? '（HTTP $code）' : ''}';
    case DioExceptionType.cancel:
      return '请求已取消';
    case DioExceptionType.unknown:
      return '网络请求失败，请检查网络后重试';
  }
}

/// 业务 API 客户端。
///
/// 对应原 TS 版 `services/api.ts`（263 行，18 个接口方法）。
///
/// 关键差异：原实现依赖 React Native 平台网络栈的隐式 Cookie 行为
/// （见原 `api.ts:103` 注释「框架默认会携带 cookie」），
/// 而 Dio / package:http 都不会自动持久化 Cookie。
/// 这里显式引入 `cookie_jar` + `dio_cookie_manager`，
/// 保证「杀进程重启后仍处于登录态」。
class ApiClient {
  ApiClient({Dio? dio, CookieJar? cookieJar})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 30),
                sendTimeout: const Duration(seconds: 15),
                // 非 2xx 不直接抛异常，交由 _request 统一处理以支持 401 重登
                validateStatus: (status) => status != null && status < 500,
              ),
            ),
        _cookieJar = cookieJar ?? _defaultCookieJar() {
    _dio.interceptors.add(CookieManager(_cookieJar));
  }

  /// 创建默认 CookieJar。
  ///
  /// Web 端 `PersistCookieJar` 无持久化后端，需退回 `CookieJar()`（内存态）；
  /// 原生端用 `PersistCookieJar` 保证杀进程重启后仍处于登录态。
  static CookieJar _defaultCookieJar() {
    if (kIsWeb) return CookieJar();
    return PersistCookieJar();
  }

  final Dio _dio;
  final CookieJar _cookieJar;

  String _baseUrl = '';

  /// 当前 API 地址。
  String get baseUrl => _baseUrl;

  /// 设置 API 地址。
  void setBaseUrl(String url) {
    _baseUrl = url;
  }

  /// 会话恢复回调（由 authStore 注册）。401 时自动重登并重试一次。
  Future<bool> Function()? sessionRestorer;

  /// 存储 Cookie 标志位的 key，与原 TS 版 `api.ts:141` 保持一致。
  static const String authCookiesKey = 'authCookies';

  /// 当前是否持有会话 Cookie。
  Future<bool> hasSession() async {
    if (_baseUrl.isEmpty) return false;
    final cookies = await _cookieJar.loadForRequest(Uri.parse(_baseUrl));
    return cookies.isNotEmpty;
  }

  /// 清除会话 Cookie。
  Future<void> clearSession() async {
    await _cookieJar.deleteAll();
  }

  /// 统一的请求入口：处理未配置地址、401 自动重登、非 2xx 抛错。
  Future<Response<dynamic>> _request(
    String path, {
    String method = 'GET',
    Object? body,
    Map<String, dynamic>? query,
    CancelToken? cancelToken,
  }) async {
    if (_baseUrl.isEmpty) {
      throw const ApiException(ApiException.urlNotSet);
    }

    final uri = Uri.parse('$_baseUrl$path').replace(
      queryParameters: query?.map((k, v) => MapEntry(k, v.toString())),
    );

    Future<Response<dynamic>> send() async {
      try {
        return await _dio.requestUri<dynamic>(
          uri,
          data: body == null ? null : jsonEncode(body),
          options: Options(
            method: method,
            headers: {'Content-Type': 'application/json'},
            contentType: 'application/json',
          ),
          cancelToken: cancelToken,
        );
      } on DioException catch (e) {
        // 超时 / 断网 / 5xx 等：转成带友好文案的 ApiException，避免上层
        // 直接展示原始 DioException 文本（5xx 因 validateStatus<500 也走这里）。
        throw ApiException(
          _friendlyDioMessage(e),
          statusCode: e.response?.statusCode,
        );
      }
    }

    var response = await send();

    if (response.statusCode == 401) {
      // 会话过期：自动重登后重试一次（登录接口本身除外，避免循环）
      final restorer = sessionRestorer;
      if (restorer != null && !path.startsWith('/api/login')) {
        final restored = await restorer();
        if (restored) {
          response = await send();
          if (response.statusCode == 401) {
            throw const ApiException(ApiException.unauthorized, statusCode: 401);
          }
          if (response.statusCode != null && response.statusCode! >= 400) {
            throw ApiException(
              'HTTP error! status: ${response.statusCode}',
              statusCode: response.statusCode,
            );
          }
          return response;
        }
      }
      throw const ApiException(ApiException.unauthorized, statusCode: 401);
    }

    if (response.statusCode != null && response.statusCode! >= 400) {
      throw ApiException(
        'HTTP error! status: ${response.statusCode}',
        statusCode: response.statusCode,
      );
    }

    return response;
  }

  dynamic _decode(Response<dynamic> response) {
    final data = response.data;
    if (data is String) {
      if (data.isEmpty) return null;
      return jsonDecode(data);
    }
    return data;
  }

  // --- 会话 ---

  /// 登录。
  Future<bool> login(String? username, String? password) async {
    final response = await _request(
      '/api/login',
      method: 'POST',
      body: {'username': username, 'password': password},
    );
    final decoded = _decode(response);
    return (decoded is Map<String, dynamic>) && (decoded['ok'] == true);
  }

  /// 登出。
  Future<bool> logout() async {
    final response = await _request('/api/logout', method: 'POST');
    await clearSession();
    final decoded = _decode(response);
    return (decoded is Map<String, dynamic>) && (decoded['ok'] == true);
  }

  /// 获取服务端配置。
  Future<ServerConfig> getServerConfig() async {
    final response = await _request('/api/server-config');
    return ServerConfig.fromJson(_decode(response) as Map<String, dynamic>);
  }

  // --- 收藏 ---

  /// 获取收藏列表，或指定 key 的单条收藏。
  Future<Map<String, Favorite>> getFavorites() async {
    final response = await _request('/api/favorites');
    final decoded = _decode(response) as Map<String, dynamic>;
    return decoded.map(
      (key, value) => MapEntry(
        key,
        Favorite.fromJson(value as Map<String, dynamic>),
      ),
    );
  }

  /// 获取单条收藏。
  Future<Favorite?> getFavorite(String key) async {
    final response = await _request(
      '/api/favorites',
      query: {'key': key},
    );
    final decoded = _decode(response);
    if (decoded == null) return null;
    return Favorite.fromJson(decoded as Map<String, dynamic>);
  }

  /// 添加收藏。
  Future<bool> addFavorite(String key, Favorite favorite) async {
    final response = await _request(
      '/api/favorites',
      method: 'POST',
      body: {'key': key, 'favorite': favorite.toApiJson()},
    );
    final decoded = _decode(response) as Map<String, dynamic>;
    return decoded['success'] == true;
  }

  /// 删除收藏（不传 key 则清空全部）。
  Future<bool> deleteFavorite([String? key]) async {
    final response = await _request(
      '/api/favorites',
      method: 'DELETE',
      query: key == null ? null : {'key': key},
    );
    final decoded = _decode(response) as Map<String, dynamic>;
    return decoded['success'] == true;
  }

  // --- 播放记录 ---

  /// 获取全部播放记录。
  Future<Map<String, PlayRecord>> getPlayRecords() async {
    final response = await _request('/api/playrecords');
    final decoded = _decode(response) as Map<String, dynamic>;
    return decoded.map(
      (key, value) => MapEntry(
        key,
        PlayRecord.fromJson(value as Map<String, dynamic>),
      ),
    );
  }

  /// 保存播放记录。
  Future<bool> savePlayRecord(String key, PlayRecord record) async {
    final response = await _request(
      '/api/playrecords',
      method: 'POST',
      body: {'key': key, 'record': record.toApiJson()},
    );
    final decoded = _decode(response) as Map<String, dynamic>;
    return decoded['success'] == true;
  }

  /// 删除播放记录（不传 key 则清空全部）。
  Future<bool> deletePlayRecord([String? key]) async {
    final response = await _request(
      '/api/playrecords',
      method: 'DELETE',
      query: key == null ? null : {'key': key},
    );
    final decoded = _decode(response) as Map<String, dynamic>;
    return decoded['success'] == true;
  }

  // --- 搜索历史 ---

  /// 获取搜索历史。
  Future<List<String>> getSearchHistory() async {
    final response = await _request('/api/searchhistory');
    final decoded = _decode(response) as List<dynamic>;
    return decoded.map((e) => e.toString()).toList();
  }

  /// 添加搜索历史。
  Future<List<String>> addSearchHistory(String keyword) async {
    final response = await _request(
      '/api/searchhistory',
      method: 'POST',
      body: {'keyword': keyword},
    );
    final decoded = _decode(response) as List<dynamic>;
    return decoded.map((e) => e.toString()).toList();
  }

  /// 删除搜索历史（不传 keyword 则清空全部）。
  Future<bool> deleteSearchHistory([String? keyword]) async {
    final response = await _request(
      '/api/searchhistory',
      method: 'DELETE',
      query: keyword == null ? null : {'keyword': keyword},
    );
    final decoded = _decode(response) as Map<String, dynamic>;
    return decoded['success'] == true;
  }

  // --- 内容 ---

  /// 图片代理地址（防止图片防盗链）。
  String getImageProxyUrl(String imageUrl) =>
      '$_baseUrl/api/image-proxy?url=${Uri.encodeComponent(imageUrl)}';

  /// 图片代理请求头（携带会话 Cookie）。
  ///
  /// RN 原版的 `Image` 走平台网络栈会自动带 Cookie；Flutter 的
  /// `CachedNetworkImage` 用独立 HTTP 客户端，不经过 Dio 的 CookieManager，
  /// 而服务端 `/api/image-proxy` 需要登录态（未带 Cookie 返回 401），
  /// 因此显式从 CookieJar 取出 Cookie 供图片组件的 `httpHeaders` 使用。
  Future<Map<String, String>> imageProxyHeaders() async {
    if (_baseUrl.isEmpty) return const {};
    final cookies = await _cookieJar.loadForRequest(Uri.parse(_baseUrl));
    if (cookies.isEmpty) return const {};
    return {'Cookie': cookies.map((c) => '${c.name}=${c.value}').join('; ')};
  }

  /// 获取豆瓣榜单数据。
  Future<DoubanResponse> getDoubanData({
    required String type,
    required String tag,
    int pageSize = 16,
    int pageStart = 0,
  }) async {
    final response = await _request(
      '/api/douban',
      query: {
        'type': type,
        'tag': tag,
        'pageSize': pageSize,
        'pageStart': pageStart,
      },
    );
    return DoubanResponse.fromJson(_decode(response) as Map<String, dynamic>);
  }

  /// 搜索视频。
  Future<List<SearchResult>> searchVideos(String query) async {
    final response = await _request(
      '/api/search',
      query: {'q': query},
    );
    final decoded = _decode(response) as Map<String, dynamic>;
    final results = decoded['results'] as List<dynamic>? ?? [];
    return results
        .map((e) => SearchResult.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// 在指定资源中搜索单个视频。
  ///
  /// 对应原 TS 版 `searchVideo()`：只保留标题完全匹配的结果。
  Future<List<SearchResult>> searchVideo(
    String query,
    String resourceId, {
    CancelToken? cancelToken,
  }) async {
    final response = await _request(
      '/api/search/one',
      method: 'GET',
      query: {'q': query, 'resourceId': resourceId},
      cancelToken: cancelToken,
    );
    final decoded = _decode(response) as Map<String, dynamic>;
    final results = decoded['results'] as List<dynamic>? ?? [];
    return results
        .map((e) => SearchResult.fromJson(e as Map<String, dynamic>))
        .where((item) => item.title == query)
        .toList();
  }

  /// 获取可用视频源列表。
  Future<List<ApiSite>> getResources({CancelToken? cancelToken}) async {
    final response = await _request(
      '/api/search/resources',
      cancelToken: cancelToken,
    );
    final decoded = _decode(response) as List<dynamic>;
    return decoded
        .map((e) => ApiSite.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// 获取视频详情。
  Future<VideoDetail> getVideoDetail(String source, String id) async {
    final response = await _request(
      '/api/detail',
      query: {'source': source, 'id': id},
    );
    return VideoDetail.fromJson(_decode(response) as Map<String, dynamic>);
  }
}
