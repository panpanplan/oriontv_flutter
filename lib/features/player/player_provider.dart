import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/api_models.dart';
import '../../data/providers/data_providers.dart';
import '../detail/detail_provider.dart';
import 'playback_error_classifier.dart';

/// 单集信息。
///
/// 对应原 TS 版 `playerStore.ts:11-14` 的 `Episode` 接口。
class Episode {
  const Episode({required this.url, required this.title});

  final String url;
  final String title;

  factory Episode.fromUrl(String url, int index) =>
      Episode(url: url, title: '第 ${index + 1} 集');
}

/// 播放器状态。
///
/// 对应原 TS 版 `stores/playerStore.ts`（572 行）的 `PlayerState`。
class PlayerState {
  const PlayerState({
    this.episodes = const [],
    this.currentEpisodeIndex = -1,
    this.isLoading = true,
    this.showControls = false,
    this.showEpisodeModal = false,
    this.showSourceModal = false,
    this.showSpeedModal = false,
    this.isSeeking = false,
    this.seekPosition = 0,
    this.seekTargetMs,
    this.seekDeltaMs = 0,
    this.progressPosition = 0,
    this.initialPosition = 0,
    this.playbackRate = 1.0,
    this.introEndTime,
    this.outroStartTime,
    this.status = const PlaybackStatus(),
  });

  /// 当前加载的剧集列表。
  final List<Episode> episodes;

  /// 当前播放的集索引（0 基）。
  final int currentEpisodeIndex;

  final bool isLoading;
  final bool showControls;
  final bool showEpisodeModal;
  final bool showSourceModal;
  final bool showSpeedModal;

  /// 是否处于拖动进度条状态。
  final bool isSeeking;

  /// 拖动中的进度比例（0.0 ~ 1.0）。
  final double seekPosition;

  /// 本次跳转的目标位置（毫秒）。
  ///
  /// 遥控器长按连续快进时，播放器的位置回报滞后于跳转指令，
  /// 因此下一跳要以「上一次的目标位置」为基准累加，才能真正连续前进。
  /// 未在跳转中时为 null。
  final int? seekTargetMs;

  /// 本次跳转的方向与幅度（毫秒）：正数为快进，负数为快退，0 表示无方向。
  final int seekDeltaMs;

  /// 当前播放进度比例（0.0 ~ 1.0）。
  final double progressPosition;

  /// 起播位置（毫秒）。
  final int initialPosition;

  /// 播放倍速。
  final double playbackRate;

  /// 片头结束时间（毫秒）。
  final int? introEndTime;

  /// 片尾开始时间（毫秒）。
  final int? outroStartTime;

  /// 播放状态。
  final PlaybackStatus status;

  /// 当前播放的剧集。
  Episode? get currentEpisode {
    if (currentEpisodeIndex < 0 || currentEpisodeIndex >= episodes.length) {
      return null;
    }
    return episodes[currentEpisodeIndex];
  }

  PlayerState copyWith({
    List<Episode>? episodes,
    int? currentEpisodeIndex,
    bool? isLoading,
    bool? showControls,
    bool? showEpisodeModal,
    bool? showSourceModal,
    bool? showSpeedModal,
    bool? isSeeking,
    double? seekPosition,
    int? seekTargetMs,
    bool clearSeekTargetMs = false,
    int? seekDeltaMs,
    double? progressPosition,
    int? initialPosition,
    double? playbackRate,
    int? introEndTime,
    bool clearIntroEndTime = false,
    int? outroStartTime,
    bool clearOutroStartTime = false,
    PlaybackStatus? status,
  }) {
    return PlayerState(
      episodes: episodes ?? this.episodes,
      currentEpisodeIndex: currentEpisodeIndex ?? this.currentEpisodeIndex,
      isLoading: isLoading ?? this.isLoading,
      showControls: showControls ?? this.showControls,
      showEpisodeModal: showEpisodeModal ?? this.showEpisodeModal,
      showSourceModal: showSourceModal ?? this.showSourceModal,
      showSpeedModal: showSpeedModal ?? this.showSpeedModal,
      isSeeking: isSeeking ?? this.isSeeking,
      seekPosition: seekPosition ?? this.seekPosition,
      seekTargetMs:
          clearSeekTargetMs ? null : (seekTargetMs ?? this.seekTargetMs),
      seekDeltaMs: seekDeltaMs ?? this.seekDeltaMs,
      progressPosition: progressPosition ?? this.progressPosition,
      initialPosition: initialPosition ?? this.initialPosition,
      playbackRate: playbackRate ?? this.playbackRate,
      introEndTime:
          clearIntroEndTime ? null : (introEndTime ?? this.introEndTime),
      outroStartTime:
          clearOutroStartTime ? null : (outroStartTime ?? this.outroStartTime),
      status: status ?? this.status,
    );
  }
}

/// 播放状态快照。
///
/// 对应原 TS 版 `expo-av` 的 `AVPlaybackStatus`，改为平台无关的数据结构。
class PlaybackStatus {
  const PlaybackStatus({
    this.isLoaded = false,
    this.isPlaying = false,
    this.isBuffering = false,
    this.positionMillis = 0,
    this.durationMillis = 0,
    this.error,
  });

  final bool isLoaded;
  final bool isPlaying;
  final bool isBuffering;

  /// 当前播放位置（毫秒）。
  final int positionMillis;

  /// 总时长（毫秒）。直播流为 0。
  final int durationMillis;

  final String? error;

  PlaybackStatus copyWith({
    bool? isLoaded,
    bool? isPlaying,
    bool? isBuffering,
    int? positionMillis,
    int? durationMillis,
    String? error,
    bool clearError = false,
  }) {
    return PlaybackStatus(
      isLoaded: isLoaded ?? this.isLoaded,
      isPlaying: isPlaying ?? this.isPlaying,
      isBuffering: isBuffering ?? this.isBuffering,
      positionMillis: positionMillis ?? this.positionMillis,
      durationMillis: durationMillis ?? this.durationMillis,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// 播放器 Provider。
///
/// 对应原 TS 版 `usePlayerStore`。
final playerProvider =
    NotifierProvider<PlayerNotifier, PlayerState>(PlayerNotifier.new);

/// 播放器控制器。
class PlayerNotifier extends Notifier<PlayerState> {
  /// 进度条拖动结束计时器。
  Timer? _seekTimeout;

  /// 播放记录节流计时器（10 秒）。
  Timer? _recordSaveThrottleTimer;

  /// 播放记录节流标记。
  bool _isRecordSaveThrottled = false;

  /// 已真正提交给播放器的跳转目标位置（毫秒）。
  ///
  /// 用于区分「已提交」与「仅预览」：遥控器长按连续快进时，
  /// [seekPreview] 只更新浮层不驱动播放器，[commitSeek] 据此判断
  /// 是否需要把预览目标真正下发，避免每 200ms 触发一次真实 seek。
  int? _committedTargetMs;

  // --- 播放器控制器回调（由 PlayScreen 注册）---
  //
  // 对应原 TS 版把 `videoRef` 存在 store 里：provider 本身不持有
  // VideoPlayerController（其生命周期属于 VideoPlayerView），
  // 而是由持有控制器的视图注册这些回调，使 seek / 播放暂停 / 倍速
  // 指令能真正作用于播放器。视图销毁后 currentState 为 null，
  // 回调自然成为空操作，不会触碰已释放的控制器。
  void Function(int positionMs)? seekToHandler;
  void Function()? togglePlayPauseHandler;
  void Function(double rate)? setRateHandler;

  /// 清除已注册的控制器回调（视图销毁时调用）。
  void clearHandlers() {
    seekToHandler = null;
    togglePlayPauseHandler = null;
    setRateHandler = null;
  }

  /// 取消全部挂起计时器（进度条跳转超时 + 播放记录节流）。
  ///
  /// 供测试在结束时清理挂起的计时器。
  @visibleForTesting
  void cancelTimersForTest() {
    _seekTimeout?.cancel();
    _seekTimeout = null;
    _recordSaveThrottleTimer?.cancel();
    _recordSaveThrottleTimer = null;
    _committedTargetMs = null;
  }

  @override
  PlayerState build() {
    ref.onDispose(() {
      _seekTimeout?.cancel();
      _recordSaveThrottleTimer?.cancel();
    });
    return const PlayerState();
  }

  /// 切换播放 / 暂停。
  void togglePlayPause() => togglePlayPauseHandler?.call();

  /// 加载视频。
  ///
  /// 对应原 TS 版 `loadVideo()`（`playerStore.ts:86`）。
  Future<void> loadVideo({
    required String source,
    required String id,
    required String title,
    required int episodeIndex,
    int? position,
  }) async {
    state = state.copyWith(isLoading: true);

    final detailNotifier = ref.read(detailProvider.notifier);
    final detailState = ref.read(detailProvider);

    // 若已有详情，优先用详情中的源；否则用传入的源
    var episodes = detailState.detail != null && detailState.detail!.source.isNotEmpty
        ? detailNotifier.episodesBySource(detailState.detail!.source)
        : detailNotifier.episodesBySource(source);

    final needsDetailInit = detailState.detail == null ||
        episodes.isEmpty ||
        detailState.detail!.title != title;

    if (needsDetailInit) {
      await detailNotifier.init(title, preferredSource: source, id: id);

      final refreshed = ref.read(detailProvider);
      if (refreshed.detail == null) {
        state = state.copyWith(isLoading: false);
        return;
      }
      episodes = detailNotifier.episodesBySource(refreshed.detail!.source);
    }

    if (episodes.isEmpty) {
      state = state.copyWith(isLoading: false);
      return;
    }

    final mappedEpisodes = episodes
        .asMap()
        .entries
        .map((entry) => Episode.fromUrl(entry.value, entry.key))
        .toList();

    final safeIndex = episodeIndex.clamp(0, mappedEpisodes.length - 1);

    // 读取本地保存的播放设置（片头 / 片尾 / 倍速）
    final playRecordManager = ref.read(playRecordManagerProvider);
    final record = await playRecordManager.get(
      source,
      id,
    );

    state = state.copyWith(
      episodes: mappedEpisodes,
      currentEpisodeIndex: safeIndex,
      isLoading: false,
      initialPosition: position ?? ((record?.playTime ?? 0) * 1000),
      introEndTime: (record?.introEndTime ?? 0) > 0
          ? record!.introEndTime! * 1000
          : null,
      outroStartTime: (record?.outroStartTime ?? 0) > 0
          ? record!.outroStartTime! * 1000
          : null,
      playbackRate: 1.0,
    );
  }

  /// 切换到指定集。
  ///
  /// 对应原 TS 版 `playEpisode()`。
  void playEpisode(int index) {
    if (index < 0 || index >= state.episodes.length) return;
    state = state.copyWith(
      currentEpisodeIndex: index,
      initialPosition: 0,
      isLoading: true,
      progressPosition: 0,
      seekPosition: 0,
    );
  }

  /// 更新播放状态。
  ///
  /// 对应原 TS 版 `handlePlaybackStatusUpdate()`（`playerStore.ts:386`）。
  void handlePlaybackStatusUpdate(PlaybackStatus newStatus) {
    state = state.copyWith(status: newStatus);

    if (!newStatus.isLoaded) {
      if (newStatus.error != null) {
        state = state.copyWith(isLoading: false);
      }
      return;
    }

    // 进度条比例
    if (newStatus.durationMillis > 0) {
      final ratio = newStatus.positionMillis / newStatus.durationMillis;
      state = state.copyWith(
        progressPosition: ratio.clamp(0.0, 1.0),
      );
    }

    // 片尾自动跳下一集（剩余时长 <= outroStartTime 时触发）。
    // 片头跳过不在播放过程中处理，而是在视频加载时直接 seek 到片头结束位置
    // （见 VideoPlayerView._initialize），与原 TS 版 useVideoHandlers.onLoad
    // 的 `initialPosition || introEndTime || 0` 行为一致。
    final outroStart = state.outroStartTime;
    if (outroStart != null &&
        newStatus.durationMillis > 0 &&
        newStatus.positionMillis >= newStatus.durationMillis - outroStart) {
      if (state.currentEpisodeIndex < state.episodes.length - 1) {
        playEpisode(state.currentEpisodeIndex + 1);
        return;
      }
    }

    // 定期保存播放进度（内部 10 秒节流）。
    // 对应原 TS 版 handlePlaybackStatusUpdate 中每次更新调用 _savePlayRecord，
    // 保证杀进程后能从上次位置续播。
    if (ref.read(detailProvider).detail != null) {
      _savePlayRecord();
    }
  }

  /// 拖动进度条（相对当前时间的偏移，单位毫秒）。
  ///
  /// 对应原 TS 版 `seek()`（`playerStore.ts:275`）。
  ///
  /// 连续快进（遥控器长按）时，播放器的位置回报滞后于跳转指令，
  /// 因此这里以「上一次的目标位置」为基准累加，保证长按能连续前进。
  void seek(int durationMillis) {
    final status = state.status;
    if (!status.isLoaded || status.durationMillis <= 0) return;

    final base = state.seekTargetMs ?? status.positionMillis;
    final newPosition = (base + durationMillis)
        .clamp(0, status.durationMillis)
        .toInt();
    _applySeek(newPosition, deltaMs: durationMillis);
    _committedTargetMs = newPosition;
  }

  /// 跳转到指定位置（毫秒）。
  void seekTo(int positionMillis) {
    final status = state.status;
    if (!status.isLoaded || status.durationMillis <= 0) return;

    final newPosition = positionMillis.clamp(0, status.durationMillis).toInt();
    _applySeek(newPosition);
    _committedTargetMs = newPosition;
  }

  /// 仅更新跳转目标的 UI 预览（进度浮层），不实际驱动播放器。
  ///
  /// 用于遥控器长按连续快进：避免每 200ms 触发一次真实 seek 导致播放器
  /// 反复重新缓冲。目标位置以上一次目标为基准累加，抬手时由 [commitSeek]
  /// 一次性下发。
  void seekPreview(int deltaMs) {
    final status = state.status;
    if (!status.isLoaded || status.durationMillis <= 0) return;
    final duration = status.durationMillis;

    final base = state.seekTargetMs ?? status.positionMillis;
    final newPosition = (base + deltaMs).clamp(0, duration).toInt();
    state = state.copyWith(
      isSeeking: true,
      seekPosition: newPosition / duration,
      seekTargetMs: newPosition,
      seekDeltaMs: deltaMs,
    );
    _startSeekTimer();
  }

  /// 把 [seekPreview] 累积的目标位置真正下发给播放器（抬手时调用）。
  ///
  /// 若目标与已提交位置一致则空操作，保证短按（已通过 [seek] 提交）不会
  /// 重复 seek。
  void commitSeek() {
    final target = state.seekTargetMs;
    if (target == null) return;
    if (_committedTargetMs == target) return;
    seekToHandler?.call(target);
    _committedTargetMs = target;
  }

  /// 执行跳转：通知控制器，并更新「跳转中」UI 状态（1 秒后自动清除）。
  ///
  /// [deltaMs] 为本次跳转的方向与幅度，用于在画面上提示快进 / 快退。
  void _applySeek(int newPosition, {int deltaMs = 0}) {
    final duration = state.status.durationMillis;
    if (duration <= 0) return;

    seekToHandler?.call(newPosition);

    state = state.copyWith(
      isSeeking: true,
      seekPosition: newPosition / duration,
      seekTargetMs: newPosition,
      seekDeltaMs: deltaMs,
    );

    _startSeekTimer();
  }

  /// 启动「跳转中」UI 状态的自动清除计时器（1 秒）。
  ///
  /// 超时时清除浮层与目标位置，并重置 [_committedTargetMs]（预览状态结束）。
  void _startSeekTimer() {
    _seekTimeout?.cancel();
    _seekTimeout = Timer(const Duration(seconds: 1), () {
      state = state.copyWith(isSeeking: false, clearSeekTargetMs: true);
      _committedTargetMs = null;
    });
  }

  /// 设置片头结束时间（再次调用则清除）。
  ///
  /// 对应原 TS 版 `setIntroEndTime()`（`playerStore.ts:299`）。
  void setIntroEndTime() {
    final status = state.status;
    if (!status.isLoaded) return;

    if (state.introEndTime != null) {
      state = state.copyWith(clearIntroEndTime: true);
      _savePlayRecord(introEndTime: null, immediate: true);
    } else {
      state = state.copyWith(introEndTime: status.positionMillis);
      _savePlayRecord(introEndTime: status.positionMillis, immediate: true);
    }
  }

  /// 设置片尾开始时间（再次调用则清除）。
  ///
  /// 对应原 TS 版 `setOutroStartTime()`（`playerStore.ts:325`）。
  ///
  /// 存储的是「片尾的剩余时长」（`durationMillis - positionMillis`），
  /// 与原实现一致；播放位置判断时用
  /// `positionMillis >= durationMillis - outroStartTime` 还原成绝对位置。
  void setOutroStartTime() {
    final status = state.status;
    if (!status.isLoaded || status.durationMillis <= 0) return;

    if (state.outroStartTime != null) {
      state = state.copyWith(clearOutroStartTime: true);
      _savePlayRecord(outroStartTime: null, immediate: true);
    } else {
      final newOutroStart = status.durationMillis - status.positionMillis;
      state = state.copyWith(outroStartTime: newOutroStart);
      _savePlayRecord(outroStartTime: newOutroStart, immediate: true);
    }
  }

  /// 保存播放记录。
  ///
  /// 对应原 TS 版 `_savePlayRecord()`（`playerStore.ts:352`）。
  /// 非 immediate 时按 10 秒节流。
  Future<void> _savePlayRecord({
    int? introEndTime,
    int? outroStartTime,
    bool clearIntro = false,
    bool clearOutro = false,
    bool immediate = false,
  }) async {
    if (!immediate) {
      if (_isRecordSaveThrottled) return;
      _isRecordSaveThrottled = true;
      _recordSaveThrottleTimer?.cancel();
      _recordSaveThrottleTimer = Timer(const Duration(seconds: 10), () {
        _isRecordSaveThrottled = false;
      });
    }

    final detail = ref.read(detailProvider).detail;
    final status = state.status;
    if (detail == null || !status.isLoaded) return;

    final playRecordManager = ref.read(playRecordManagerProvider);
    await playRecordManager.save(
      detail.source,
      detail.id.toString(),
      PlayRecord(
        title: detail.title,
        sourceName: detail.sourceName,
        cover: detail.poster,
        index: state.currentEpisodeIndex + 1,
        totalEpisodes: state.episodes.length,
        playTime: status.positionMillis ~/ 1000,
        totalTime: status.durationMillis > 0 ? status.durationMillis ~/ 1000 : 0,
        saveTime: DateTime.now().millisecondsSinceEpoch,
        year: detail.year,
        introEndTime: clearIntro ? null : (introEndTime ?? state.introEndTime),
        outroStartTime:
            clearOutro ? null : (outroStartTime ?? state.outroStartTime),
      ),
    );
  }

  /// 处理播放错误，尝试切换到其他源。
  ///
  /// 对应原 TS 版 `handleVideoError()`（`playerStore.ts:472`）。
  ///
  /// 这是「SSL 失败自动换源」容错链路的核心，必须保证行为不退化。
  Future<bool> handleVideoError(
    PlaybackErrorType errorType,
    String failedUrl,
  ) async {
    final detailNotifier = ref.read(detailProvider.notifier);
    final detail = ref.read(detailProvider).detail;
    final currentEpisodeIndex = state.currentEpisodeIndex;

    if (detail == null) {
      state = state.copyWith(isLoading: false);
      return false;
    }

    // 标记当前源为失败
    detailNotifier.markSourceAsFailed(
      detail.source,
      '${errorType.name} error: ${failedUrl.length > 100 ? failedUrl.substring(0, 100) : failedUrl}',
    );

    // 查找下一个可用源
    final fallback = detailNotifier.getNextAvailableSource(
      detail.source,
      currentEpisodeIndex,
    );

    if (fallback == null) {
      state = state.copyWith(isLoading: false);
      return false;
    }

    try {
      // 切换到新的 detail
      final fallbackResult = ref.read(detailProvider).searchResults.firstWhere(
            (r) => r.source == fallback.source,
            orElse: () => const SearchResult(
              id: '',
              title: '',
              poster: '',
              episodes: [],
              source: '',
              sourceName: '',
              year: '',
            ),
          );
      await detailNotifier.setDetail(fallbackResult);

      // 重新加载当前集的剧集列表
      final newEpisodes = fallback.episodes;
      if (newEpisodes.length > currentEpisodeIndex) {
        state = state.copyWith(
          episodes: newEpisodes
              .asMap()
              .entries
              .map((entry) => Episode.fromUrl(entry.value, entry.key))
              .toList(),
          isLoading: false,
        );
        return true;
      }

      state = state.copyWith(isLoading: false);
      return false;
    } catch (_) {
      state = state.copyWith(isLoading: false);
      return false;
    }
  }

  /// 处理播放器抛出的异常：先分类，再走换源。
  Future<bool> handlePlayerException(Object error) async {
    final type = PlaybackErrorClassifier.classify(error);
    return handleVideoError(type, state.currentEpisode?.url ?? '');
  }

  /// 设置倍速。
  void setPlaybackRate(double rate) {
    setRateHandler?.call(rate);
    state = state.copyWith(playbackRate: rate);
  }

  void setShowControls(bool show) => state = state.copyWith(showControls: show);

  void setShowEpisodeModal(bool show) =>
      state = state.copyWith(showEpisodeModal: show);

  void setShowSourceModal(bool show) =>
      state = state.copyWith(showSourceModal: show);

  void setShowSpeedModal(bool show) =>
      state = state.copyWith(showSpeedModal: show);

  void setLoading(bool loading) => state = state.copyWith(isLoading: loading);

  /// 重置播放器状态。
  ///
  /// 对应原 TS 版 `reset()`（`playerStore.ts:455`）。
  void reset() {
    state = const PlayerState(
      episodes: [],
      currentEpisodeIndex: 0,
      isLoading: true,
      showControls: false,
      showEpisodeModal: false,
      showSourceModal: false,
      showSpeedModal: false,
      initialPosition: 0,
      playbackRate: 1.0,
    );
  }
}
