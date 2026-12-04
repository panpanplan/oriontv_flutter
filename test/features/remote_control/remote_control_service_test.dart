@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:oriontv_flutter/features/remote_control/remote_control_service.dart';

/// 集成测试：验证远程控制服务的三条路由契约。
///
/// 对应原 TS 版 `services/remoteControlService.ts` 的路由定义。
/// 这些是手机端与电视端之间的跨设备协议，改动会破坏两端兼容性。
void main() {
  late RemoteControlService service;
  late String baseUrl;
  late List<String> receivedMessages;
  var handshakeCount = 0;

  setUp(() async {
    // 端口传 0 由系统分配随机空闲端口，避免测试间冲突
    service = RemoteControlService(bindPort: 0);
    receivedMessages = [];
    handshakeCount = 0;

    service.onMessage = receivedMessages.add;
    service.onHandshake = () => handshakeCount++;

    baseUrl = (await service.start()).replaceFirst('0.0.0.0', '127.0.0.1');
  });

  tearDown(() {
    service.stop();
  });

  test('服务启动后报告运行状态与地址', () {
    expect(service.isRunning, isTrue);
    expect(service.url, isNotNull);
    expect(baseUrl, contains('127.0.0.1'));
  });

  test('重复启动返回同一地址且不抛异常', () async {
    final first = await service.start();
    final second = await service.start();
    expect(first, second);
  });

  test('停止后运行状态为 false', () {
    expect(service.isRunning, isTrue);
    service.stop();
    expect(service.isRunning, isFalse);
  });

  test('GET / 返回 HTML 遥控页', () async {
    final client = HttpClient();
    final request = await client.getUrl(Uri.parse('$baseUrl/'));
    final response = await request.close();

    expect(response.statusCode, 200);
    expect(response.headers.contentType?.mimeType, 'text/html');

    final body = await response.transform(utf8.decoder).join();
    expect(body, contains('OrionTV Remote'));
    expect(body, contains('/message'));
    expect(body, contains('/handshake'));

    client.close();
  });

  test('POST /message 触发消息回调', () async {
    final client = HttpClient();
    final request = await client.postUrl(Uri.parse('$baseUrl/message'));
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode({'message': 'hello world'}));
    final response = await request.close();

    expect(response.statusCode, 200);
    expect(receivedMessages, ['hello world']);

    client.close();
  });

  test('POST /message 收到非法 JSON 返回 400', () async {
    final client = HttpClient();
    final request = await client.postUrl(Uri.parse('$baseUrl/message'));
    request.headers.contentType = ContentType.json;
    request.write('{invalid json');
    final response = await request.close();

    expect(response.statusCode, 400);

    client.close();
  });

  test('POST /handshake 触发握手回调', () async {
    final client = HttpClient();
    final request = await client.postUrl(Uri.parse('$baseUrl/handshake'));
    final response = await request.close();

    expect(response.statusCode, 200);
    expect(handshakeCount, 1);

    client.close();
  });

  test('未知路径返回 404', () async {
    final client = HttpClient();
    final request = await client.getUrl(Uri.parse('$baseUrl/unknown'));
    final response = await request.close();

    expect(response.statusCode, 404);

    client.close();
  });

  test('未知方法返回 404', () async {
    final client = HttpClient();
    final request = await client.putUrl(Uri.parse('$baseUrl/message'));
    final response = await request.close();

    expect(response.statusCode, 404);

    client.close();
  });

  test('远程页面 HTML 不引用未定义的 logger 对象', () {
    // 原实现的内联脚本调用了 logger.info，浏览器环境不存在该对象，
    // fetch 失败时会抛 ReferenceError 掩盖真实错误。
    expect(remotePageHtml, isNot(contains('logger.info')));
    expect(remotePageHtml, contains('console.error'));
  });
}
