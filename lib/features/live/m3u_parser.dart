import 'dart:convert';

import 'package:dio/dio.dart';

/// 直播频道。
///
/// 对应原 TS 版 `services/m3u.ts` 的 `Channel` 接口。
class Channel {
  const Channel({
    required this.id,
    required this.name,
    required this.url,
    required this.logo,
    required this.group,
  });

  /// 频道 ID（使用 URL 作为 ID）。
  final String id;
  final String name;
  final String url;
  final String logo;

  /// 频道分组。
  final String group;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'url': url,
        'logo': logo,
        'group': group,
      };
}

/// M3U 解析器。
///
/// 对应原 TS 版 `services/m3u.ts` 的 `parseM3U()`（56 行）。
class M3uParser {
  const M3uParser._();

  /// 解析 M3U 文本为频道列表。
  ///
  /// 行为契约（与原实现一致）：
  /// - `#EXTINF:` 行开启一个新频道，频道名取**最后一个逗号之后**的内容；
  /// - 从属性区解析 `tvg-logo` 与 `group-title`；
  /// - 后续第一个含 `://` 且非注释的非空行即为该频道的 URL；
  /// - 缺省名称为 `Unknown`，缺省分组为 `Default`。
  static List<Channel> parseM3U(String m3uText) {
    final channels = <Channel>[];
    final lines = m3uText.split('\n');

    String? pendingName;
    String? pendingLogo;
    String? pendingGroup;

    for (final rawLine in lines) {
      final line = rawLine.trim();

      if (line.startsWith('#EXTINF:')) {
        pendingName = null;
        pendingLogo = null;
        pendingGroup = null;

        final commaIndex = line.lastIndexOf(',');
        if (commaIndex != -1) {
          pendingName = line.substring(commaIndex + 1).trim();
          final attributesPart = line.substring(8, commaIndex);

          final logoMatch =
              RegExp(r'tvg-logo="([^"]*)"', caseSensitive: false)
                  .firstMatch(attributesPart);
          if (logoMatch != null && logoMatch.group(1)!.isNotEmpty) {
            pendingLogo = logoMatch.group(1);
          }

          final groupMatch =
              RegExp(r'group-title="([^"]*)"', caseSensitive: false)
                  .firstMatch(attributesPart);
          if (groupMatch != null && groupMatch.group(1)!.isNotEmpty) {
            pendingGroup = groupMatch.group(1);
          }
        } else {
          pendingName = line.substring(8).trim();
        }
      } else if (pendingName != null &&
          line.isNotEmpty &&
          !line.startsWith('#') &&
          line.contains('://')) {
        // 使用 URL 作为频道 ID
        channels.add(
          Channel(
            id: line,
            name: pendingName.isEmpty ? 'Unknown' : pendingName,
            url: line,
            logo: pendingLogo ?? '',
            group: pendingGroup ?? 'Default',
          ),
        );
        // 重置，准备下一个频道
        pendingName = null;
        pendingLogo = null;
        pendingGroup = null;
      }
    }

    return channels;
  }

  /// 拉取并解析 M3U。失败时返回空列表。
  static Future<List<Channel>> fetchAndParse(
    String m3uUrl, {
    Dio? dio,
  }) async {
    try {
      final client = dio ?? Dio();
      final response = await client.get<List<int>>(
        m3uUrl,
        options: Options(responseType: ResponseType.bytes),
      );
      final data = response.data;
      if (data == null) return [];
      final text = utf8.decode(data, allowMalformed: true);
      return parseM3U(text);
    } catch (_) {
      // 与原实现一致：出错返回空数组而非抛出
      return [];
    }
  }
}
