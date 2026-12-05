import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oriontv_flutter/data/api/api_client.dart';
import 'package:oriontv_flutter/data/models/api_models.dart';
import 'package:oriontv_flutter/data/providers/data_providers.dart';
import 'package:oriontv_flutter/data/storage/managers.dart';
import 'package:oriontv_flutter/data/storage/storage_service.dart';
import 'package:oriontv_flutter/features/bootstrap/bootstrap_provider.dart';
import 'package:oriontv_flutter/features/home/home_provider.dart';

/// 假播放记录管理器：直接返回预置记录，不碰真实存储与服务端。
class _FakePlayRecordManager extends PlayRecordManager {
  _FakePlayRecordManager(this.records)
    : super(
        storage: StorageService(),
        api: ApiClient(),
        getStorageType: () => StorageBackend.localStorage,
      );

  final Map<String, PlayRecord> records;

  /// 被调用的次数。
  int callCount = 0;

  @override
  Future<Map<String, PlayRecord>> getAll() async {
    callCount++;
    return records;
  }
}

const PlayRecord _record = PlayRecord(
  title: '测试影片',
  sourceName: '测试源',
  cover: '',
  index: 0,
  totalEpisodes: 1,
  playTime: 60,
  totalTime: 100,
  saveTime: 1000,
  year: '2026',
);

/// 特征测试：锁定首页「最近播放」的加载时机与登录态处理。
///
/// 原版 RN 的 `homeStore.fetchInitialData()` 会先
/// `await checkLoginStatus()` 再加载数据：不这样做的话，存储后端尚未判定
/// （会退回本地模式读到另一份空数据）、未登录时服务端记录也读不到，
/// 于是刚打开软件「最近播放」永远是空的。
void main() {
  test('加载播放记录前会等待启动流程完成', () async {
    final manager = _FakePlayRecordManager({'douban+1': _record});
    final bootstrap = Completer<void>();

    final container = ProviderContainer(
      overrides: [
        // 启动流程由测试手动控制完成时机。
        appBootstrapProvider.overrideWith((ref) => bootstrap.future),
        playRecordManagerProvider.overrideWithValue(manager),
      ],
    );
    addTearDown(container.dispose);

    final notifier = container.read(homeProvider.notifier);
    final pending = notifier.fetchInitialData();

    // 启动流程尚未完成时不应该去拉记录。
    await Future<void>.delayed(Duration.zero);
    expect(manager.callCount, 0);

    bootstrap.complete();
    await pending;

    expect(manager.callCount, 1);
    expect(container.read(homeProvider).contentData, hasLength(1));
  });

  test('服务端存储模式下未登录时列表为空且不报错', () async {
    final manager = _FakePlayRecordManager({'douban+1': _record});

    final container = ProviderContainer(
      overrides: [
        appBootstrapProvider.overrideWith((ref) async {}),
        playRecordManagerProvider.overrideWithValue(manager),
        storageBackendProvider.overrideWithValue(StorageBackend.server),
      ],
    );
    addTearDown(container.dispose);

    await container.read(homeProvider.notifier).fetchInitialData();

    final state = container.read(homeProvider);
    expect(state.error, isNull);
    expect(state.contentData, isEmpty);
    // 未登录时根本不该发起请求。
    expect(manager.callCount, 0);
  });
}
