import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;

/// 远程控制服务。
///
/// 对应原 TS 版 `services/remoteControlService.ts`（146 行）
/// + `services/tcpHttpServer.ts`（201 行）。
///
/// ## 迁移要点
///
/// 原实现因 React Native 没有内置 HTTP Server，被迫手写 201 行
/// HTTP/1.1 报文解析器（按 `\r\n` 切行解析首行与 header、
/// 不读 `Content-Length`、缓冲区出现 `\r\n\r\n` 即认为请求完整）。
///
/// Flutter 侧可直接用 `dart:io` 的 `HttpServer`，报文解析、并发、
/// keep-alive 全部由框架处理，代码量从 347 行降到 ~180 行，
/// 且更健壮。
///
/// ## 路由契约（跨端行为不变）
///
/// | 方法 | 路径 | 说明 |
/// |---|---|---|
/// | GET | `/` | 返回内嵌 HTML 遥控页 |
/// | POST | `/message` | 发送文本消息，body 为 `{"message": "..."}` |
/// | POST | `/handshake` | 握手，触发关闭二维码弹窗 |
/// | 其他 | — | 404 Not Found |
///
/// ## 平台限制
///
/// `dart:io` 在 Web 端不可用，因此本服务**仅在原生平台**（Android / iOS /
/// 桌面端）可用。Web 端需降级为不可用状态。
///
/// ## 安全说明
///
/// 服务绑定 `0.0.0.0` 且 `/message` 接口无鉴权，与原 TS 版行为一致，
/// 仅设计用于**可信局域网**（家庭电视 + 手机）场景。请勿在公共 /
/// 不可信网络下开启远程输入，否则同网段任意设备可向应用注入文本。
class RemoteControlService {
  RemoteControlService({this.bindPort = port});

  /// 服务监听端口。与原实现一致（`tcpHttpServer.ts:7`）。
  static const int port = 12346;

  /// 实际绑定端口。测试可传入 0 以使用随机空闲端口。
  final int bindPort;

  HttpServer? _server;

  /// 对外展示的地址主机名。
  ///
  /// 监听地址固定为 `0.0.0.0`（否则局域网内设备无法访问），
  /// 但展示给手机扫码的地址必须是局域网 IP —— 原 TS 版
  /// `tcpHttpServer.ts:102-110` 就是取 NetInfo 的 `ipAddress`。
  String? _advertisedHost;

  /// 收到文本消息时回调。
  void Function(String message)? onMessage;

  /// 收到握手请求时回调（用于关闭二维码弹窗）。
  void Function()? onHandshake;

  /// 服务是否正在运行。
  bool get isRunning => _server != null;

  /// 当前监听地址（未运行时为 null）。
  String? get url {
    final server = _server;
    if (server == null) return null;
    return 'http://${server.address.host}:${server.port}';
  }

  /// 供手机访问的地址。
  ///
  /// 优先使用局域网 IP；若未设置（例如未探测到局域网地址），
  /// 则退回绑定地址。
  String? get advertisedUrl {
    final server = _server;
    if (server == null) return null;
    final host = _advertisedHost ?? server.address.host;
    return 'http://$host:${server.port}';
  }

  /// 启动服务。
  ///
  /// 返回可供手机访问的地址。Web 端直接抛出 [UnsupportedError]。
  ///
  /// [advertisedHost] 为局域网 IP，仅影响返回的展示地址。
  Future<String> start({String? advertisedHost}) async {
    if (kIsWeb) {
      throw UnsupportedError('远程控制服务在 Web 端不可用（dart:io 限制）');
    }
    if (_server != null) {
      return advertisedUrl!;
    }

    if (advertisedHost != null) {
      _advertisedHost = advertisedHost;
    }

    // 绑定 0.0.0.0，与原实现一致，使局域网内设备可访问
    final server = await HttpServer.bind(
      InternetAddress.anyIPv4,
      bindPort,
      shared: false,
    );

    _server = server;
    server.listen(_handleRequest);
    return advertisedUrl!;
  }

  /// 停止服务。
  void stop() {
    final server = _server;
    if (server == null) return;
    _server = null;
    _advertisedHost = null;
    server.close(force: true);
  }

  /// 处理单个 HTTP 请求。
  Future<void> _handleRequest(HttpRequest request) async {
    final response = request.response;

    try {
      final path = request.uri.path;
      final method = request.method;

      if (method == 'GET' && path == '/') {
        response.statusCode = HttpStatus.ok;
        response.headers.contentType = ContentType.html;
        response.write(remotePageHtml);
        await response.close();
        return;
      }

      if (method == 'POST' && path == '/message') {
        final body = await utf8.decoder.bind(request).join();
        try {
          final parsed = jsonDecode(body.isEmpty ? '{}' : body);
          if (parsed is Map<String, dynamic>) {
            final message = parsed['message'];
            if (message is String && message.isNotEmpty) {
              onMessage?.call(message);
            }
          }
        } catch (_) {
          // JSON 解析失败：返回 400，与原实现一致
          response.statusCode = HttpStatus.badRequest;
          response.headers.contentType = ContentType.json;
          response.write(jsonEncode({'error': 'Invalid JSON'}));
          await response.close();
          return;
        }

        response.statusCode = HttpStatus.ok;
        response.headers.contentType = ContentType.json;
        response.write(jsonEncode({'status': 'ok'}));
        await response.close();
        return;
      }

      if (method == 'POST' && path == '/handshake') {
        onHandshake?.call();
        response.statusCode = HttpStatus.ok;
        response.headers.contentType = ContentType.json;
        response.write(jsonEncode({'status': 'ok'}));
        await response.close();
        return;
      }

      response.statusCode = HttpStatus.notFound;
      response.headers.contentType = ContentType.text;
      response.write('Not Found');
      await response.close();
    } catch (_) {
      // 处理异常：返回 500，与原实现一致
      try {
        response.statusCode = HttpStatus.internalServerError;
        response.headers.contentType = ContentType.json;
        response.write(jsonEncode({'error': 'Internal Server Error'}));
        await response.close();
      } catch (_) {
        // 响应可能已关闭，忽略
      }
    }
  }
}

/// 远程控制页面 HTML。
///
/// 对应原 TS 版 `remoteControlService.ts:6-50` 的 `getRemotePageHTML()`。
///
/// 与原实现的一处修正：原 HTML 的内联脚本里调用了 `logger.info(...)`，
/// 但浏览器环境并不存在 `logger` 对象，一旦 `fetch` 失败就会抛
/// `ReferenceError`。这里改为 `console.error`，避免掩盖真实错误。
const String remotePageHtml = '''
<!DOCTYPE html>
<html>
<head>
  <title>OrionTV Remote</title>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0, user-scalable=no">
  <style>
    body { font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, "Helvetica Neue", Arial, sans-serif; display: flex; flex-direction: column; align-items: center; justify-content: center; height: 100vh; margin: 0; background-color: #121212; color: white; }
    h3 { color: #eee; }
    #container { display: flex; flex-direction: column; align-items: center; width: 90%; max-width: 400px; }
    #text { width: 100%; padding: 15px; font-size: 16px; border-radius: 8px; border: 1px solid #333; background-color: #2a2a2a; color: white; margin-bottom: 20px; box-sizing: border-box; }
    button { width: 100%; padding: 15px; font-size: 18px; font-weight: bold; border: none; border-radius: 8px; background-color: #007AFF; color: white; cursor: pointer; }
    button:active { background-color: #0056b3; }
  </style>
</head>
<body>
  <div id="container">
    <h3>向电视发送文本</h3>
    <input id="text" placeholder="请输入..." />
    <button onclick="send()">发送</button>
  </div>
  <script>
    window.addEventListener('DOMContentLoaded', () => {
      fetch('/handshake', { method: 'POST' }).catch(err => console.error('Handshake failed:', err));
    });
    function send() {
      const input = document.getElementById("text");
      const value = input.value;
      if (value) {
        fetch("/message", {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ message: value })
        })
        .catch(err => console.error('Message send failed:', err));
        input.value = '';
      }
    }
  </script>
</body>
</html>
''';
