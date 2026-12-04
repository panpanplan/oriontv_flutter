import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../settings/settings_provider.dart';
import 'm3u_parser.dart';

/// 直播页状态。
///
/// 对应原 TS 版 `app/live.tsx` 中的组件状态。
class LiveState {
  const LiveState({
    this.channels = const [],
    this.groupedChannels = const {},
    this.channelGroups = const [],
    this.selectedGroup = '',
    this.currentChannelIndex = 0,
    this.loading = false,
    this.channelListVisible = false,
    this.channelTitle,
  });

  /// 全部频道（扁平列表，保留原始顺序）。
  final List<Channel> channels;

  /// 按分组归类的频道。
  final Map<String, List<Channel>> groupedChannels;

  /// 分组名列表（保持插入顺序）。
  final List<String> channelGroups;

  /// 当前选中的分组。
  final String selectedGroup;

  /// 当前播放频道在 [channels] 中的下标。
  final int currentChannelIndex;

  /// 是否正在加载频道列表。
  final bool loading;

  /// 是否显示频道选择面板。
  final bool channelListVisible;

  /// 当前频道名浮层（3 秒后自动消失）。
  final String? channelTitle;

  /// 当前播放的频道。
  Channel? get currentChannel {
    if (channels.isEmpty) return null;
    if (currentChannelIndex < 0 || currentChannelIndex >= channels.length) {
      return channels.first;
    }
    return channels[currentChannelIndex];
  }

  /// 当前分组下的频道。
  List<Channel> get currentGroupChannels =>
      groupedChannels[selectedGroup] ?? const [];

  LiveState copyWith({
    List<Channel>? channels,
    Map<String, List<Channel>>? groupedChannels,
    List<String>? channelGroups,
    String? selectedGroup,
    int? currentChannelIndex,
    bool? loading,
    bool? channelListVisible,
    String? channelTitle,
    bool clearChannelTitle = false,
  }) {
    return LiveState(
      channels: channels ?? this.channels,
      groupedChannels: groupedChannels ?? this.groupedChannels,
      channelGroups: channelGroups ?? this.channelGroups,
      selectedGroup: selectedGroup ?? this.selectedGroup,
      currentChannelIndex: currentChannelIndex ?? this.currentChannelIndex,
      loading: loading ?? this.loading,
      channelListVisible: channelListVisible ?? this.channelListVisible,
      channelTitle: clearChannelTitle
          ? null
          : (channelTitle ?? this.channelTitle),
    );
  }
}

/// 直播状态 Provider。
final liveProvider = NotifierProvider<LiveNotifier, LiveState>(
  LiveNotifier.new,
);

/// 直播控制器。
class LiveNotifier extends Notifier<LiveState> {
  /// 频道名浮层的隐藏定时器。
  Timer? _titleTimer;

  @override
  LiveState build() {
    ref.onDispose(() => _titleTimer?.cancel());
    return const LiveState();
  }

  /// 加载频道列表。
  ///
  /// 对应原 TS 版 `app/live.tsx:41-63` 的 `loadChannels()`，并在此基础上
  /// 支持**多条直播源**：设置里 `m3uUrl` 可存放多行地址（每行一条），
  /// 此处按行拆分后并行拉取，再把所有频道合并到一个列表。
  ///
  /// 地址全为空时直接返回；拉取失败时 [M3uParser.fetchAndParse]
  /// 返回空列表（与原实现一致，不抛错），不影响其他源。
  Future<void> loadChannels() async {
    final m3uUrl = ref.read(settingsProvider).m3uUrl;
    if (m3uUrl.isEmpty) return;

    // 按行拆分，去除空白行；单条地址（无换行）时只有一个元素。
    final urls = m3uUrl
        .split(RegExp(r'\r?\n'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    if (urls.isEmpty) return;

    state = state.copyWith(loading: true);

    // 并行拉取所有源，结果顺序与输入一致，再按序合并。
    final results = await Future.wait(
      urls.map((url) => M3uParser.fetchAndParse(url)),
    );
    final channels = [for (final list in results) ...list];

    final grouped = <String, List<Channel>>{};
    for (final channel in channels) {
      final groupName = channel.group.isEmpty ? 'Other' : channel.group;
      grouped.putIfAbsent(groupName, () => <Channel>[]).add(channel);
    }
    final groupNames = grouped.keys.toList();

    state = state.copyWith(
      channels: channels,
      groupedChannels: grouped,
      channelGroups: groupNames,
      selectedGroup: groupNames.isEmpty ? '' : groupNames.first,
      loading: false,
    );

    if (channels.isNotEmpty) {
      showChannelTitle(channels.first.name);
    }
  }

  /// 显示频道名浮层，3 秒后自动隐藏。
  ///
  /// 对应原 TS 版 `showChannelTitle()`（`live.tsx:65-69`）。
  void showChannelTitle(String title) {
    _titleTimer?.cancel();
    state = state.copyWith(channelTitle: title);
    _titleTimer = Timer(const Duration(seconds: 3), () {
      state = state.copyWith(clearChannelTitle: true);
    });
  }

  /// 切换分组。
  void selectGroup(String group) {
    state = state.copyWith(selectedGroup: group);
  }

  /// 选中某个频道。
  ///
  /// 对应原 TS 版 `handleSelectChannel()`（`live.tsx:71-77`）。
  void selectChannel(Channel channel) {
    final index = state.channels.indexWhere((c) => c.id == channel.id);
    if (index == -1) return;

    state = state.copyWith(
      currentChannelIndex: index,
      channelListVisible: false,
    );
    showChannelTitle(channel.name);
  }

  /// 切换到上一个 / 下一个频道。
  ///
  /// 对应原 TS 版 `changeChannel()`（`live.tsx:79-88`）。
  void changeChannel({required bool next}) {
    final channels = state.channels;
    if (channels.isEmpty) return;

    final newIndex = next
        ? (state.currentChannelIndex + 1) % channels.length
        : (state.currentChannelIndex - 1 + channels.length) % channels.length;

    state = state.copyWith(currentChannelIndex: newIndex);
    showChannelTitle(channels[newIndex].name);
  }

  /// 显示频道选择面板。
  void showChannelList() {
    state = state.copyWith(channelListVisible: true);
  }

  /// 隐藏频道选择面板。
  void hideChannelList() {
    state = state.copyWith(channelListVisible: false);
  }
}
