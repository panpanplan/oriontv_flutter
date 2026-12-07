import 'package:dpad/dpad.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:window_manager/window_manager.dart';

import '../../core/responsive/device_type.dart';
import '../../core/responsive/platform_capabilities.dart';
import '../../core/responsive/responsive_config.dart';
import '../../core/router/back_handler.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/responsive_navigation.dart';
import '../../core/widgets/styled_button.dart';
import '../tv/tv_top_bar.dart';
import 'live_player.dart';
import 'live_provider.dart';

/// 直播页。
///
/// 对应原 TS 版 `app/live.tsx`（246 行）。
class LiveScreen extends ConsumerStatefulWidget {
  const LiveScreen({super.key});

  @override
  ConsumerState<LiveScreen> createState() => _LiveScreenState();
}

class _LiveScreenState extends ConsumerState<LiveScreen> {
  /// 是否处于全屏（隐藏顶栏 + 桌面窗口全屏 + 手机横屏）。
  bool _isFullscreen = false;

  /// 是否需要方向锁定（仅 Android / iOS 真机，不含 Web 与桌面）。
  bool get _needsOrientationLock =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(liveProvider.notifier).loadChannels();
    });
  }

  @override
  void dispose() {
    // 离开直播页时恢复：窗口非全屏、恢复竖屏，避免影响其他页面。
    if (_isFullscreen) {
      _exitFullscreen();
    }
    super.dispose();
  }

  /// 切换全屏：桌面端切换窗口全屏，手机端切换横屏，全平台隐藏/恢复顶栏。
  Future<void> _toggleFullscreen() async {
    final next = !_isFullscreen;
    if (isDesktopPlatform) {
      await windowManager.setFullScreen(next);
    }
    if (_needsOrientationLock) {
      await SystemChrome.setPreferredOrientations(
        next
            ? [
                DeviceOrientation.landscapeLeft,
                DeviceOrientation.landscapeRight,
              ]
            : [DeviceOrientation.portraitUp],
      );
    }
    if (mounted) {
      setState(() => _isFullscreen = next);
    }
  }

  /// 退出全屏（dispose 时同步触发，不等待异步完成）。
  void _exitFullscreen() {
    if (isDesktopPlatform) {
      windowManager.setFullScreen(false);
    }
    if (_needsOrientationLock) {
      SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(liveProvider);
    final config = ref.watch(responsiveConfigProvider);

    final content = _buildContent(context, config, state);

    Widget body;
    if (_isFullscreen) {
      // 全屏：隐藏顶栏，视频铺满整个屏幕。
      body = content;
    } else if (config.deviceType == DeviceType.tv) {
      // TV 端：统一顶栏导航 + 内容区；不套导航外壳（原版 `live.tsx:227-229`）。
      body = Column(
        children: [
          const TvTopBar(showBack: true),
          Expanded(child: content),
        ],
      );
    } else {
      body = ResponsiveNavigation(
        child: Column(
          children: [
            const AppHeader(title: '直播', showBackButton: true),
            Expanded(child: content),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.darkBackground,
      // 系统返回键：全屏时先退出全屏；否则能退上一页就退，
      // 退无可退时走「再按一次退出应用」。
      body: BackHandler(
        onBack: () {
          if (_isFullscreen) {
            _toggleFullscreen();
            return true;
          }
          return false;
        },
        child: body,
      ),
    );
  }

  /// 播放器 + 频道选择面板。
  Widget _buildContent(
    BuildContext context,
    ResponsiveConfig config,
    LiveState state,
  ) {
    final channel = state.currentChannel;

    Widget player = LivePlayer(
      streamUrl: channel?.url,
      channelTitle: state.channelTitle,
      isFullscreen: _isFullscreen,
      onToggleFullscreen: _toggleFullscreen,
    );

    // TV / 桌面大屏用方向键操作：下键打开频道列表，左右键切换频道。
    //
    // 键盘按键处理对所有设备类型生效（手机外接键盘同样可用）。
    player = Focus(
      autofocus: true,
      onKeyEvent: (node, event) => _handleTvKey(context, event, state),
      child: player,
    );

    // 鼠标 / 触摸：点击播放画面打开频道列表。
    // 原 RN 版仅有遥控器入口，桌面与手机端无遥控器时无法选台，此处补齐。
    //
    // 注意：GestureDetector 必须始终包裹（不能按面板开合增删），
    // 否则子树结构变化会导致播放器 Element 重建、视频重新加载。
    player = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (!ref.read(liveProvider).channelListVisible) {
          ref.read(liveProvider.notifier).showChannelList();
        }
      },
      child: player,
    );

    // 结构固定为 Stack：播放器始终占满且不被重建，
    // 选台面板半透明悬浮其上，不影响视频尺寸与播放。
    return Stack(
      children: [
        Positioned.fill(child: player),
        if (state.channelListVisible)
          Positioned.fill(child: _buildChannelOverlay(context, config, state)),
      ],
    );
  }

  /// 遥控器 / 键盘方向键处理。
  ///
  /// 对应原 TS 版 `handleTVEvent()`（`live.tsx:90-99`），
  /// 并补充 Esc 关闭频道面板（桌面端无遥控器返回键）。
  KeyEventResult _handleTvKey(
    BuildContext context,
    KeyEvent event,
    LiveState state,
  ) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    // 频道列表打开时，方向键交给列表内部处理，Esc 关闭面板。
    if (state.channelListVisible) {
      if (event.logicalKey == LogicalKeyboardKey.escape) {
        ref.read(liveProvider.notifier).hideChannelList();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    final direction = Dpad.keySetOf(context).directionOf(event.logicalKey);
    if (direction == null) return KeyEventResult.ignored;

    final notifier = ref.read(liveProvider.notifier);
    switch (direction) {
      case TraversalDirection.down:
        notifier.showChannelList();
        return KeyEventResult.handled;
      case TraversalDirection.left:
        notifier.changeChannel(next: false);
        return KeyEventResult.handled;
      case TraversalDirection.right:
        notifier.changeChannel(next: true);
        return KeyEventResult.handled;
      case TraversalDirection.up:
        // 上键切换全屏（隐藏/恢复顶栏，桌面窗口全屏，手机横屏）。
        _toggleFullscreen();
        return KeyEventResult.handled;
    }
  }

  /// 频道选择面板本体（不含遮罩，宽度由外层决定）。
  ///
  /// 对应原 TS 版 `app/live.tsx:113-160` 的 Modal 内容：
  /// 手机端垂直排列（分组在上、频道在下），平板 / TV 端左右排列。
  Widget _buildChannelPanel(
    BuildContext context,
    ResponsiveConfig config,
    LiveState state,
  ) {
    final isMobile = config.deviceType == DeviceType.mobile;

    return Container(
      // 半透明背景：悬浮在视频上，能隐约看到画面继续播放。
      color: Colors.black.withValues(alpha: 0.7),
      padding: EdgeInsets.all(config.spacing),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '选择频道',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: isMobile ? 18 : 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              // 显式关闭按钮。
              IconButton(
                icon: const Icon(
                  LucideIcons.x,
                  size: 18,
                  color: AppColors.textSecondary,
                ),
                tooltip: '关闭',
                onPressed: () =>
                    ref.read(liveProvider.notifier).hideChannelList(),
              ),
            ],
          ),
          SizedBox(height: config.spacing / 2),
          Expanded(
            child: isMobile
                ? Column(
                    children: [
                      SizedBox(
                        height: 120,
                        child: _buildGroupList(config, state),
                      ),
                      SizedBox(height: config.spacing),
                      Expanded(child: _buildChannelList(config, state)),
                    ],
                  )
                : Row(
                    children: [
                      Expanded(flex: 1, child: _buildGroupList(config, state)),
                      SizedBox(width: config.spacing / 2),
                      Expanded(
                        flex: 2,
                        child: _buildChannelList(config, state),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  /// 悬浮选台面板：半透明面板悬浮在视频上，点面板外区域关闭。
  ///
  /// 桌面 / 平板 / TV 靠右悬浮（不压暗视频，画面保持原尺寸继续播放）；
  /// 手机端居中悬浮，配轻遮罩。
  Widget _buildChannelOverlay(
    BuildContext context,
    ResponsiveConfig config,
    LiveState state,
  ) {
    final isMobile = config.deviceType == DeviceType.mobile;
    final screenWidth = MediaQuery.of(context).size.width;
    final panelWidth = isMobile
        ? screenWidth * 0.9
        : (config.deviceType == DeviceType.tablet ? 400.0 : 450.0);

    return GestureDetector(
      onTap: () => ref.read(liveProvider.notifier).hideChannelList(),
      // 桌面端遮罩全透明：视频不被压暗，仅承担「点外部关闭」。
      child: ColoredBox(
        color: isMobile
            ? Colors.black.withValues(alpha: 0.35)
            : Colors.transparent,
        child: Align(
          alignment: isMobile ? Alignment.center : Alignment.centerRight,
          child: GestureDetector(
            // 拦截面板内的点击，避免冒泡到遮罩导致面板关闭。
            onTap: () {},
            child: SizedBox(
              width: panelWidth,
              child: _buildChannelPanel(context, config, state),
            ),
          ),
        ),
      ),
    );
  }

  /// 分组列表。
  Widget _buildGroupList(ResponsiveConfig config, LiveState state) {
    final isMobile = config.deviceType == DeviceType.mobile;

    return ListView.builder(
      itemCount: state.channelGroups.length,
      itemBuilder: (context, index) {
        final group = state.channelGroups[index];
        return Padding(
          padding: EdgeInsets.symmetric(vertical: isMobile ? 2 : 4),
          child: StyledButton(
            text: group,
            isSelected: state.selectedGroup == group,
            autofocus: state.selectedGroup == group,
            padding: EdgeInsets.symmetric(
              vertical: isMobile ? 11 : 8,
              horizontal: config.spacing / 2,
            ),
            textStyle: TextStyle(
              color: state.selectedGroup == group
                  ? AppColors.darkBackground
                  : AppColors.darkText,
              fontSize: isMobile ? 14 : 13,
            ),
            onPressed: () => ref.read(liveProvider.notifier).selectGroup(group),
          ),
        );
      },
    );
  }

  /// 频道列表。
  Widget _buildChannelList(ResponsiveConfig config, LiveState state) {
    final isMobile = config.deviceType == DeviceType.mobile;
    final channels = state.currentGroupChannels;
    final currentId = state.currentChannel?.id;

    if (state.loading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }

    return ListView.builder(
      itemCount: channels.length,
      itemBuilder: (context, index) {
        final channel = channels[index];
        final isCurrent = channel.id == currentId;

        return Padding(
          padding: EdgeInsets.symmetric(vertical: isMobile ? 2 : 3),
          child: StyledButton(
            text: channel.name.isEmpty ? 'Unknown Channel' : channel.name,
            isSelected: isCurrent,
            autofocus: isCurrent,
            padding: EdgeInsets.symmetric(
              vertical: isMobile ? 9 : 6,
              horizontal: config.spacing,
            ),
            textStyle: TextStyle(
              color: isCurrent ? AppColors.darkBackground : AppColors.darkText,
              fontSize: isMobile ? 14 : 12,
            ),
            onPressed: () =>
                ref.read(liveProvider.notifier).selectChannel(channel),
          ),
        );
      },
    );
  }
}
