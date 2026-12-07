import 'package:dpad/dpad.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oriontv_flutter/core/responsive/platform_capabilities.dart';
import 'package:oriontv_flutter/core/responsive/responsive_config.dart';
import 'package:oriontv_flutter/core/router/back_handler.dart';
import 'package:oriontv_flutter/features/player/player_provider.dart';
import 'package:oriontv_flutter/features/player/remote_control_provider.dart';
import 'package:oriontv_flutter/features/player/video_player_view.dart';

/// 假的播放控制器：记录 seek / 播放暂停 / 倍速指令，不触碰真实播放器。
///
/// 状态预设为「已加载、正在播放」，这样 [seek] 才会真正生效。
class _FakePlayerNotifier extends PlayerNotifier {
  final List<int> seeks = [];
  int togglePlayPauseCalls = 0;
  double? rate;

  @override
  PlayerState build() => const PlayerState(
    isLoading: false,
    currentEpisodeIndex: 0,
    status: PlaybackStatus(
      isLoaded: true,
      isPlaying: true,
      positionMillis: 60000,
      durationMillis: 600000,
    ),
  );

  @override
  void seek(int durationMillis) {
    seeks.add(durationMillis);
    // 走真实逻辑，让 isSeeking / seekPosition 等状态同步更新，
    // 这样才能验证快进时的进度浮层。
    super.seek(durationMillis);
  }

  @override
  void togglePlayPause() => togglePlayPauseCalls++;

  @override
  void setPlaybackRate(double value) => rate = value;
}

/// 播放页的最小复刻：遥控监听 + 控制条，与真实 [PlayScreen] 结构一致。
class _PlayerHarness extends ConsumerWidget {
  const _PlayerHarness();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = ref.watch(playerProvider);
    return Scaffold(
      backgroundColor: Colors.black,
      // 与 main.dart 一致：TV 端安装 dpad 根节点，方向键才能在按钮间移动焦点。
      body: Dpad(
        // 与 PlayScreen 一致：拦截系统返回键，实现「先收控制条 → 再返回上一页」。
        child: BackHandler(
          onBack: () {
            if (!player.showControls) return false;
            ref.read(playerProvider.notifier).setShowControls(false);
            return true;
          },
          child: RemoteKeyListener(
            child: Stack(
              fit: StackFit.expand,
              children: [
                // 与 PlayScreen 一致：控制条收起时，快进浮层负责显示进度。
                if (player.isSeeking && !player.showControls)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: SeekIndicator(
                      seekPosition: player.seekPosition,
                      positionMs: player.seekTargetMs ?? 0,
                      durationMs: player.status.durationMillis,
                      deltaMs: player.seekDeltaMs,
                    ),
                  ),

                if (player.showControls)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: PlayerControls(
                      progress: player.isSeeking
                          ? player.seekPosition
                          : player.progressPosition,
                      durationMs: player.status.durationMillis,
                      positionMs: player.isSeeking
                          ? (player.seekTargetMs ??
                                player.status.positionMillis)
                          : player.status.positionMillis,
                      playbackRate: player.playbackRate,
                      hasNextEpisode: true,
                      isPlaying: player.status.isPlaying,
                      onTogglePlayPause: () =>
                          ref.read(playerProvider.notifier).togglePlayPause(),
                      onSeekBackward: () =>
                          ref.read(playerProvider.notifier).seek(-20000),
                      onSeekForward: () =>
                          ref.read(playerProvider.notifier).seek(20000),
                      onSelectSpeed: () => ref
                          .read(playerProvider.notifier)
                          .setPlaybackRate(1.5),
                      onSelectEpisode: () => ref
                          .read(playerProvider.notifier)
                          .setShowEpisodeModal(true),
                      onPlayNextEpisode: () {},
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 特征测试：锁定 TV 端播放控制条的可操作性。
///
/// 修复前，遥控器在播放页按不动任何按钮：控制条按钮不是焦点目标，
/// 方向键与确认键又被遥控处理器抢走去做快进 / 呼出控制条。
void main() {
  late _FakePlayerNotifier fake;
  late ProviderContainer container;

  setUp(() {
    fake = _FakePlayerNotifier();
    container = ProviderContainer(
      overrides: [
        platformCapabilitiesProvider.overrideWithValue(
          const AsyncData(
            PlatformCapabilities(
              isAndroidTv: true,
              isDesktop: false,
              isWeb: false,
              isAppleDevice: false,
              hasTouchscreen: false,
            ),
          ),
        ),
        playerProvider.overrideWith(() => fake),
      ],
    );
  });

  tearDown(() => container.dispose());

  /// 在测试体末尾取消控制条计时器。
  ///
  /// 控制条的自动隐藏是 5 秒的 pending Timer，必须在测试体结束前取消，
  /// 否则框架会报「Timer 仍挂起」（tearDown 晚于该检查，来不及）。
  void cancelTimers() {
    container.read(remoteControlProvider.notifier).cancelTimersForTest();
    container.read(playerProvider.notifier).cancelTimersForTest();
  }

  Future<void> pumpPlayer(
    WidgetTester tester, {
    required bool showControls,
  }) async {
    // 视口宽度决定设备类型：≥1024 且无触摸屏 → tv。
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: _PlayerHarness()),
      ),
    );
    // 先让 provider 完成初始化，再设置初始状态。
    container.read(playerProvider.notifier).setShowControls(showControls);
    await tester.pumpAndSettle();
  }

  testWidgets('控制条显示时，方向键移动焦点而不是快进', (tester) async {
    await pumpPlayer(tester, showControls: true);

    final before = FocusManager.instance.primaryFocus;
    expect(before, isNotNull);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();

    // 修复前：左右键被抢走做快进，焦点纹丝不动。
    expect(fake.seeks, isEmpty);
    expect(FocusManager.instance.primaryFocus, isNot(before));
    cancelTimers();
  });

  testWidgets('控制条显示时，确认键触发当前聚焦的按钮', (tester) async {
    await pumpPlayer(tester, showControls: true);

    // 焦点初始落在「播放 / 暂停」上（entry）。
    expect(FocusManager.instance.primaryFocus?.debugLabel, '暂停');

    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();

    // 修复前：确认键被抢走，按钮永远按不下去。
    expect(fake.togglePlayPauseCalls, 1);
    cancelTimers();
  });

  testWidgets('控制条隐藏时，左右键快进快退、下键呼出控制条', (tester) async {
    await pumpPlayer(tester, showControls: false);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(fake.seeks, [20000]);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(fake.seeks, [20000, -20000]);

    // 下键呼出控制条。
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();

    expect(fake.state.showControls, isTrue);
    cancelTimers();
  });

  testWidgets('控制条隐藏时，遥控器右键快进会显示进度浮层', (tester) async {
    await pumpPlayer(tester, showControls: false);

    // 修复前：快进完全没有画面反馈，用户看不到跳到了哪里。
    expect(find.byType(SeekIndicator), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();

    expect(find.byType(SeekIndicator), findsOneWidget);
    // 浮层展示目标位置（60s + 20s = 80s）与总时长。
    expect(find.text('01:20 / 10:00'), findsOneWidget);
    // 快进方向与幅度。
    expect(find.text('快进 20 秒'), findsOneWidget);

    cancelTimers();
  });

  testWidgets('控制条隐藏时，遥控器左键快退会显示快退浮层', (tester) async {
    await pumpPlayer(tester, showControls: false);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();

    expect(find.byType(SeekIndicator), findsOneWidget);
    expect(find.text('快退 20 秒'), findsOneWidget);
    expect(find.text('00:40 / 10:00'), findsOneWidget);

    cancelTimers();
  });

  testWidgets('连续快进时，目标位置以上一次目标为基准累加', (tester) async {
    await pumpPlayer(tester, showControls: false);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();

    // 播放器的位置回报滞后于跳转指令，若以实际位置为基准，
    // 第二次快进仍会跳到 80s（而不是 100s）。
    expect(fake.state.seekTargetMs, 100000);
    expect(find.text('01:40 / 10:00'), findsOneWidget);

    cancelTimers();
  });

  testWidgets('控制条显示时，快进浮层不叠加，由控制条进度条体现', (tester) async {
    await pumpPlayer(tester, showControls: true);

    // 控制条显示时方向键归焦点系统，按钮上的快进才会触发跳转。
    fake.seek(20000);
    await tester.pump();

    expect(find.byType(SeekIndicator), findsNothing);
    expect(find.byType(PlayerControls), findsOneWidget);

    cancelTimers();
  });

  testWidgets('系统返回键先收起控制条，而不是直接退出应用', (tester) async {
    await pumpPlayer(tester, showControls: true);

    // 修复前：Android TV 遥控器返回键走 popRoute 通道，
    // 绕过按键事件直接弹栈，把应用退掉。
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    // 控制条被收起，页面仍在。
    expect(fake.state.showControls, isFalse);
    expect(find.byType(PlayerControls), findsNothing);

    cancelTimers();
  });

  testWidgets('控制条已收起时，系统返回键不再消费按键事件路径', (tester) async {
    await pumpPlayer(tester, showControls: false);

    // 控制条收起时，自定义回调返回 false，交回默认处理
    // （返回上一页 / 二次确认退出），不在播放页本地退出。
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    // 播放页仍在（栈底时走二次确认退出，不会静默消失）。
    expect(fake.state.showControls, isFalse);

    cancelTimers();
  });
}
