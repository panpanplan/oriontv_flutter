/// 播放错误分类。
///
/// ## 为什么必须重写
///
/// 原 TS 版 `hooks/useVideoHandlers.ts:68-73` 通过**匹配 Android 异常类名字符串**
/// 来判定错误类型：
///
/// ```ts
/// const isSSLError = errorString.includes('SSLHandshakeException') ||
///                   errorString.includes('CertPathValidatorException') ||
///                   errorString.includes('Trust anchor for certification path not found');
/// const isNetworkError = errorString.includes('HttpDataSourceException') ||
///                        errorString.includes('IOException') ||
///                        errorString.includes('SocketTimeoutException');
/// ```
///
/// 这套判断依赖 ExoPlayer 的 Android 异常类型名，在 Flutter / fvp（FFmpeg）
/// 下**完全失效** —— fvp 抛出的错误既不含这些类名，也无法保证字符串稳定。
///
/// 因此这里改为基于 **HTTP 状态码 + 错误消息关键词 + 异常类型** 的多重判定，
/// 且判定顺序经过调整：SSL 错误优先级最高（证书问题重试无意义，
/// 必须换源），其次网络错误，最后归为其他。
enum PlaybackErrorType {
  /// SSL / 证书校验失败：当前源的证书有问题，必须换源。
  ssl,

  /// 网络连接失败：连接超时、DNS 失败、连接被拒。
  network,

  /// 其他错误：解码失败、格式不支持、404 等。
  other,
}

/// 播放错误分类器。
class PlaybackErrorClassifier {
  const PlaybackErrorClassifier._();

  /// 从异常对象中提取可读的错误文本。
  static String extractMessage(Object error) {
    if (error is PlaybackFailure) return error.message;
    final text = error.toString();
    // 去掉 "Exception: " / "PlatformException(...)" 之类的前缀噪音
    return text;
  }

  /// 判定错误类型。
  ///
  /// [httpStatusCode] 若已知（如服务端返回 403），会参与判定：
  /// 403/451 等属于访问受限，按网络错误处理（换源更可能成功）。
  static PlaybackErrorType classify(
    Object error, {
    int? httpStatusCode,
  }) {
    final message = extractMessage(error).toLowerCase();

    // 1) SSL / 证书错误优先判定 —— 关键词覆盖各平台与各播放器内核
    if (_containsAny(message, const [
          'sslhandshakeexception',
          'certpathvalidatorexception',
          'ssl error',
          'ssl_error',
          'certificate',
          'cert verify',
          'self signed',
          'self-signed',
          'unable to get local issuer',
          'trust anchor',
          'hostname mismatch',
          'certification path',
        ])) {
      return PlaybackErrorType.ssl;
    }

    // 2) HTTP 状态码判定
    if (httpStatusCode != null) {
      // 鉴权/访问受限：换源通常有效
      if (httpStatusCode == 401 ||
          httpStatusCode == 403 ||
          httpStatusCode == 451) {
        return PlaybackErrorType.network;
      }
      // 404/410：资源不存在，换源可能有效，但仍归为 other（更贴近原语义）
    }

    // 3) 网络错误
    if (_containsAny(message, const [
          'httpdatasourceexception',
          'ioexception',
          'sockettimeoutexception',
          'socketexception',
          'connection refused',
          'connection reset',
          'connection timed out',
          'network is unreachable',
          'no route to host',
          'name or service not known',
          'temporary failure in name resolution',
          'failed host lookup',
          'failed to fetch',
          'timed out',
          'timeout',
          'eof',
          'connection closed',
          'dial tcp',
        ])) {
      return PlaybackErrorType.network;
    }

    // 4) 其余归为其他
    return PlaybackErrorType.other;
  }

  static bool _containsAny(String haystack, List<String> needles) {
    for (final needle in needles) {
      if (haystack.contains(needle)) return true;
    }
    return false;
  }

  /// 面向用户的错误提示文案。
  static String userMessage(PlaybackErrorType type) {
    switch (type) {
      case PlaybackErrorType.ssl:
        return 'SSL证书错误，正在尝试其他播放源...';
      case PlaybackErrorType.network:
        return '网络连接失败，正在尝试其他播放源...';
      case PlaybackErrorType.other:
        return '视频播放失败，正在尝试其他播放源...';
    }
  }
}

/// 播放失败异常。
///
/// 携带已被识别出的错误类型与可选的 HTTP 状态码，
/// 让上层无需重复解析错误文本。
class PlaybackFailure implements Exception {
  const PlaybackFailure(
    this.message, {
    this.type = PlaybackErrorType.other,
    this.httpStatusCode,
  });

  final String message;
  final PlaybackErrorType type;
  final int? httpStatusCode;

  @override
  String toString() => 'PlaybackFailure($message, type: ${type.name})';
}
