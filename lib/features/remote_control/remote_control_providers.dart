import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'remote_control_service.dart';

/// 远程控制服务 Provider。
final remoteControlServiceProvider = Provider<RemoteControlService>((ref) {
  final service = RemoteControlService();
  ref.onDispose(service.stop);
  return service;
});

/// 局域网 IP 地址 Provider。
///
/// 对应原 TS 版 `tcpHttpServer.ts:102-107`：用 NetInfo 判断当前是
/// wifi / ethernet 网络，再取该网络接口的 IP 地址。
///
/// Flutter 侧用 `dart:io` 的 `NetworkInterface.list()` 直接枚举网卡，
/// 优先选择 WiFi / 以太网接口；Web 端不可用。
final localIpAddressProvider = FutureProvider<String?>((ref) async {
  if (kIsWeb) return null;

  try {
    final interfaces = await NetworkInterface.list(
      includeLoopback: false,
      includeLinkLocal: false,
    );

    // 退化：取任意非回环 IPv4 地址。
    // 注：Dart 的 NetworkInterface 未暴露网卡类型（无 wifi/ethernet 区分），
    // 因此这里按地址族筛选。多数设备的默认路由网卡即为 WiFi 或以太网。
    for (final interface in interfaces) {
      for (final address in interface.addresses) {
        if (address.isLoopback) continue;
        if (address.type == InternetAddressType.IPv4) {
          return address.address;
        }
      }
    }
  } catch (_) {
    // 枚举失败不影响主流程
  }

  return null;
});

/// 网络类型 Provider。
///
/// 用于判断当前是否处于局域网（WiFi / 以太网）。
final networkTypeProvider = FutureProvider<ConnectivityResult>((ref) async {
  if (kIsWeb) return ConnectivityResult.none;
  try {
    final results = await Connectivity().checkConnectivity();
    return results.isEmpty ? ConnectivityResult.none : results.first;
  } catch (_) {
    return ConnectivityResult.none;
  }
});
