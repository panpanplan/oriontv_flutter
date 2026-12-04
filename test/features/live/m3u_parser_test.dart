import 'package:flutter_test/flutter_test.dart';
import 'package:oriontv_flutter/features/live/m3u8_resolver.dart';
import 'package:oriontv_flutter/features/live/m3u_parser.dart';

/// 特征测试：锁定 M3U / M3U8 解析行为。
///
/// 对应原 TS 版 `services/m3u.ts` 与 `services/m3u8.ts`。
void main() {
  group('M3uParser.parseM3U', () {
    test('解析标准 EXTINF 条目', () {
      const content = '''
#EXTM3U
#EXTINF:-1 tvg-id="cctv1" tvg-logo="http://example.com/logo.png" group-title="央视",CCTV-1 综合
http://example.com/cctv1.m3u8
#EXTINF:-1 group-title="卫视",湖南卫视
http://example.com/hunan.m3u8
''';

      final channels = M3uParser.parseM3U(content);
      expect(channels.length, 2);

      expect(channels[0].name, 'CCTV-1 综合');
      expect(channels[0].url, 'http://example.com/cctv1.m3u8');
      expect(channels[0].logo, 'http://example.com/logo.png');
      expect(channels[0].group, '央视');
      expect(channels[0].id, 'http://example.com/cctv1.m3u8');

      expect(channels[1].name, '湖南卫视');
      expect(channels[1].logo, '');
      expect(channels[1].group, '卫视');
    });

    test('频道名取最后一个逗号之后的内容', () {
      const content = '''
#EXTINF:-1 group-title="A,B",带逗号的频道名
http://example.com/x.m3u8
''';
      final channels = M3uParser.parseM3U(content);
      expect(channels[0].name, '带逗号的频道名');
      expect(channels[0].group, 'A,B');
    });

    test('缺少属性时使用默认值', () {
      const content = '''
#EXTINF:-1,普通频道
http://example.com/x.m3u8
''';
      final channels = M3uParser.parseM3U(content);
      expect(channels[0].name, '普通频道');
      expect(channels[0].logo, '');
      expect(channels[0].group, 'Default');
    });

    test('忽略不含协议的无效行', () {
      const content = '''
#EXTINF:-1,测试
not-a-url-line
#EXTINF:-1,有效
http://example.com/ok.m3u8
''';
      final channels = M3uParser.parseM3U(content);
      expect(channels.length, 1);
      expect(channels[0].name, '有效');
    });

    test('空输入返回空列表', () {
      expect(M3uParser.parseM3U(''), isEmpty);
    });
  });

  group('M3u8Resolver.parseHighestResolution', () {
    test('取多个码率中的最高分辨率', () {
      const playlist = '''
#EXTM3U
#EXT-X-STREAM-INF:BANDWIDTH=800000,RESOLUTION=640x360
low/index.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=2000000,RESOLUTION=1280x720
mid/index.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=4000000,RESOLUTION=1920x1080
high/index.m3u8
''';
      expect(M3u8Resolver.parseHighestResolution(playlist), '1080p');
    });

    test('单一码率', () {
      const playlist = '''
#EXT-X-STREAM-INF:BANDWIDTH=800000,RESOLUTION=640x360
low/index.m3u8
''';
      expect(M3u8Resolver.parseHighestResolution(playlist), '360p');
    });

    test('无 STREAM-INF 标签时返回 null', () {
      const playlist = '''
#EXTM3U
#EXTINF:10
segment1.ts
#EXTINF:10
segment2.ts
''';
      expect(M3u8Resolver.parseHighestResolution(playlist), isNull);
    });

    test('无 RESOLUTION 属性时返回 null', () {
      const playlist = '''
#EXT-X-STREAM-INF:BANDWIDTH=800000,CODECS="avc1.4d401f,mp4a.40.2"
index.m3u8
''';
      expect(M3u8Resolver.parseHighestResolution(playlist), isNull);
    });

    test('空播放列表返回 null', () {
      expect(M3u8Resolver.parseHighestResolution(''), isNull);
    });
  });
}
