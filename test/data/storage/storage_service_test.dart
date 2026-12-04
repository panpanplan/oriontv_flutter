import 'package:flutter_test/flutter_test.dart';
import 'package:oriontv_flutter/data/storage/storage_service.dart';

/// 特征测试：锁定存储键与 JSON 形状。
///
/// 对应原 TS 版 `services/storage.ts`。
/// 这些是与服务端数据互通的关键契约 —— key 格式与 JSON 字段名
/// 一旦变化，新旧客户端将无法共用同一份数据。
void main() {
  group('StorageService.generateKey', () {
    test('格式为 source+id', () {
      expect(StorageService.generateKey('moon', 'abc123'), 'moon+abc123');
    });

    test('包含分隔符的 source 与 id 仍能稳定拼接', () {
      expect(
        StorageService.generateKey('a+b', 'c+d'),
        'a+b+c+d',
      );
    });
  });

  group('StorageKeys', () {
    test('键名与服务端约定一致，不可随意变更', () {
      expect(StorageKeys.settings, 'mytv_settings');
      expect(StorageKeys.playerSettings, 'mytv_player_settings');
      expect(StorageKeys.favorites, 'mytv_favorites');
      expect(StorageKeys.playRecords, 'mytv_play_records');
      expect(StorageKeys.searchHistory, 'mytv_search_history');
      expect(StorageKeys.loginCredentials, 'mytv_login_credentials');
    });
  });

  group('PlayerSettings JSON 形状', () {
    test('空值字段不出现在 JSON 中', () {
      const settings = PlayerSettings();
      expect(settings.isEmpty, isTrue);
      expect(settings.toJson(), isEmpty);
    });

    test('序列化保留全部已设置字段', () {
      const settings = PlayerSettings(
        introEndTime: 90,
        outroStartTime: 1800,
        playbackRate: 1.5,
      );
      expect(settings.isEmpty, isFalse);
      expect(settings.toJson(), {
        'introEndTime': 90,
        'outroStartTime': 1800,
        'playbackRate': 1.5,
      });
    });

    test('反序列化兼容缺失字段', () {
      final settings = PlayerSettings.fromJson({'introEndTime': 30});
      expect(settings.introEndTime, 30);
      expect(settings.outroStartTime, isNull);
      expect(settings.playbackRate, isNull);
    });
  });

  group('AppSettings JSON 形状', () {
    test('默认值与原 TS 实现一致', () {
      const settings = AppSettings();
      expect(settings.apiBaseUrl, '');
      expect(settings.remoteInputEnabled, isTrue);
      expect(settings.videoSource.enabledAll, isTrue);
      expect(settings.videoSource.sources, isEmpty);
      expect(settings.m3uUrl, '');
    });

    test('序列化保留全部字段名', () {
      const settings = AppSettings(
        apiBaseUrl: 'https://example.com',
        remoteInputEnabled: false,
        videoSource: VideoSourceSettings(
          enabledAll: false,
          sources: {'moon': true},
        ),
        m3uUrl: 'https://example.com/live.m3u',
      );

      final json = settings.toJson();
      expect(json['apiBaseUrl'], 'https://example.com');
      expect(json['remoteInputEnabled'], isFalse);
      expect(json['m3uUrl'], 'https://example.com/live.m3u');
      expect((json['videoSource'] as Map)['enabledAll'], isFalse);
      expect((json['videoSource'] as Map)['sources'], {'moon': true});
    });
  });
}
