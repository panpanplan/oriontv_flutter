import 'package:flutter_test/flutter_test.dart';
import 'package:oriontv_flutter/features/player/playback_error_classifier.dart';
import 'package:oriontv_flutter/features/player/source_selector.dart';

/// 特征测试：锁定换源容错链路。
///
/// 这是整个迁移中风险最高的部分 —— 原实现依赖 Android 异常类名字符串，
/// 迁移后必须保证「SSL 失败自动换源」等核心容错行为不退化。
void main() {
  group('PlaybackErrorClassifier.classify', () {
    test('SSL 证书错误识别为 ssl 类型', () {
      // 原实现匹配的关键词必须继续被识别
      expect(
        PlaybackErrorClassifier.classify(
          'javax.net.ssl.SSLHandshakeException: Trust anchor for certification path not found',
        ),
        PlaybackErrorType.ssl,
      );
      expect(
        PlaybackErrorClassifier.classify(
          'sun.security.validator.CertPathValidatorException: No trusted certificate',
        ),
        PlaybackErrorType.ssl,
      );
      expect(
        PlaybackErrorClassifier.classify(
          'SSL error: unable to get local issuer certificate',
        ),
        PlaybackErrorType.ssl,
      );
      expect(
        PlaybackErrorClassifier.classify(
          'certificate verify failed: self signed certificate',
        ),
        PlaybackErrorType.ssl,
      );
    });

    test('网络错误识别为 network 类型', () {
      expect(
        PlaybackErrorClassifier.classify(
          'android.media.MediaDataSourceException: HttpDataSourceException',
        ),
        PlaybackErrorType.network,
      );
      expect(
        PlaybackErrorClassifier.classify('java.io.IOException: broken pipe'),
        PlaybackErrorType.network,
      );
      expect(
        PlaybackErrorClassifier.classify('SocketTimeoutException: timeout'),
        PlaybackErrorType.network,
      );
      expect(
        PlaybackErrorClassifier.classify('SocketException: Connection refused'),
        PlaybackErrorType.network,
      );
      expect(
        PlaybackErrorClassifier.classify('Failed host lookup: api.example.com'),
        PlaybackErrorType.network,
      );
    });

    test('SSL 判定优先于网络判定', () {
      // 某些 SSL 错误信息里同时含有 IO 关键词，必须优先归为 ssl
      expect(
        PlaybackErrorClassifier.classify(
          'SSLHandshakeException: java.io.IOException: trust anchor not found',
        ),
        PlaybackErrorType.ssl,
      );
    });

    test('未知错误归为 other', () {
      expect(
        PlaybackErrorClassifier.classify('Failed to decode frame'),
        PlaybackErrorType.other,
      );
      expect(
        PlaybackErrorClassifier.classify('unsupported codec'),
        PlaybackErrorType.other,
      );
    });

    test('HTTP 状态码参与判定：403 按网络错误处理', () {
      expect(
        PlaybackErrorClassifier.classify(
          'HTTP 403',
          httpStatusCode: 403,
        ),
        PlaybackErrorType.network,
      );
      expect(
        PlaybackErrorClassifier.classify(
          'HTTP 401',
          httpStatusCode: 401,
        ),
        PlaybackErrorType.network,
      );
    });

    test('HTTP 状态码不能覆盖 SSL 判定', () {
      expect(
        PlaybackErrorClassifier.classify(
          'SSL error: certificate verify failed',
          httpStatusCode: 403,
        ),
        PlaybackErrorType.ssl,
      );
    });

    test('fvp / FFmpeg 风格错误能被正确归类', () {
      // fvp 基于 FFmpeg，错误文本与 ExoPlayer 完全不同
      expect(
        PlaybackErrorClassifier.classify(
          'Failed to open https://example.com/live.m3u8: 404 Not Found',
        ),
        PlaybackErrorType.other,
      );
      expect(
        PlaybackErrorClassifier.classify(
          'moov atom not found',
        ),
        PlaybackErrorType.other,
      );
      expect(
        PlaybackErrorClassifier.classify(
          'Connection reset by peer',
        ),
        PlaybackErrorType.network,
      );
    });
  });

  group('PlaybackErrorClassifier.userMessage', () {
    test('每种错误类型都有对应的用户提示', () {
      expect(
        PlaybackErrorClassifier.userMessage(PlaybackErrorType.ssl),
        contains('SSL'),
      );
      expect(
        PlaybackErrorClassifier.userMessage(PlaybackErrorType.network),
        contains('网络'),
      );
      expect(
        PlaybackErrorClassifier.userMessage(PlaybackErrorType.other),
        contains('播放失败'),
      );
    });
  });

  group('SourceSelector.selectNextAvailable', () {
    SourceCandidate candidate(
      String source,
      int episodeCount, {
      String resolution = '',
    }) =>
        SourceCandidate(
          source: source,
          sourceName: source,
          episodes: List.generate(episodeCount, (i) => 'https://x/$i.m3u8'),
          resolution: resolution,
        );

    test('排除当前源', () {
      final result = SourceSelector.selectNextAvailable(
        candidates: [candidate('a', 5), candidate('b', 5)],
        currentSource: 'a',
        failedSources: {},
        episodeIndex: 0,
      );
      expect(result?.source, 'b');
    });

    test('排除已失败的源', () {
      final result = SourceSelector.selectNextAvailable(
        candidates: [candidate('a', 5), candidate('b', 5)],
        currentSource: 'a',
        failedSources: {'b'},
        episodeIndex: 0,
      );
      expect(result, isNull);
    });

    test('排除剧集数不足的源', () {
      final result = SourceSelector.selectNextAvailable(
        candidates: [candidate('a', 5), candidate('short', 1)],
        currentSource: 'a',
        failedSources: {},
        episodeIndex: 3,
      );
      expect(result, isNull);
    });

    test('按分辨率优先级选择：1080 > 720 > 480 > 360', () {
      final result = SourceSelector.selectNextAvailable(
        candidates: [
          candidate('low', 5, resolution: '360p'),
          candidate('high', 5, resolution: '1080p'),
          candidate('mid', 5, resolution: '720p'),
        ],
        currentSource: 'current',
        failedSources: {},
        episodeIndex: 0,
      );
      expect(result?.source, 'high');
    });

    test('分辨率相同时保持原有顺序（稳定排序）', () {
      final result = SourceSelector.selectNextAvailable(
        candidates: [
          candidate('first', 5, resolution: '1080p'),
          candidate('second', 5, resolution: '1080p'),
        ],
        currentSource: 'current',
        failedSources: {},
        episodeIndex: 0,
      );
      expect(result?.source, 'first');
    });

    test('无可用源时返回 null', () {
      final result = SourceSelector.selectNextAvailable(
        candidates: [],
        currentSource: 'a',
        failedSources: {},
        episodeIndex: 0,
      );
      expect(result, isNull);
    });

    test('所有源都失败时不返回任何源', () {
      final result = SourceSelector.selectNextAvailable(
        candidates: [candidate('a', 5), candidate('b', 5)],
        currentSource: 'a',
        failedSources: {'a', 'b'},
        episodeIndex: 0,
      );
      expect(result, isNull);
    });
  });

  group('SourceSelector.resolutionPriority', () {
    test('分辨率优先级数值符合约定', () {
      expect(SourceSelector.resolutionPriority('1080p'), 4);
      expect(SourceSelector.resolutionPriority('720p'), 3);
      expect(SourceSelector.resolutionPriority('480p'), 2);
      expect(SourceSelector.resolutionPriority('360p'), 1);
      expect(SourceSelector.resolutionPriority(''), 0);
      expect(SourceSelector.resolutionPriority('unknown'), 0);
    });
  });
}
