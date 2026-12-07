import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/responsive/device_type.dart';
import '../../core/responsive/responsive_config.dart';
import '../../core/router/back_handler.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/responsive_navigation.dart';
import '../../core/widgets/styled_button.dart';
import '../remote_control/remote_control_store.dart';
import 'settings_provider.dart';
import '../tv/app_dialog.dart';
import '../tv/tv_top_bar.dart';
import 'settings_sections.dart';

/// 设置页。
///
/// 对应原 TS 版 `app/settings.tsx`（348 行）。
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  /// 是否有未保存的改动。
  bool _hasChanges = false;

  /// 当前获得焦点的分组。决定远程输入写入哪个字段。
  String? _currentSection;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(settingsProvider.notifier).loadSettings();
    });
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(responsiveConfigProvider);
    final settings = ref.watch(settingsProvider);

    // 远程输入：手机端发送的文本写入当前聚焦的分组。
    ref.listen<RemoteControlState>(remoteControlStoreProvider, (prev, next) {
      final message = next.lastMessage;
      if (message == null || message.isEmpty) return;
      // 带 targetPage 的消息由目标页处理（搜索页）。
      if (next.targetPage != null) return;

      // 延迟到本轮构建结束后再写 Provider：ref.listen 的回调可能发生在
      // widget 树构建期，此时同步修改 Provider 会触发 Riverpod 的
      // 「构建期修改 Provider」异常。
      Future.microtask(() {
        if (!mounted) return;
        _handleRemoteInput(message);

        ref.read(remoteControlStoreProvider.notifier).clearMessage();
      });
    });

    final content = _buildContent(context, config, settings.isSaving);

    // TV 端：统一顶栏导航 + 内容区；不套导航外壳（原版 `settings.tsx:305-307`）。
    Widget body;
    if (config.deviceType == DeviceType.tv) {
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
            const AppHeader(title: '设置', showBackButton: true),
            Expanded(child: content),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.darkBackground,
      // 系统返回键：能退上一页就退，退无可退时走「再按一次退出应用」。
      body: BackHandler(child: body),
    );
  }

  /// 主体内容。
  Widget _buildContent(
    BuildContext context,
    ResponsiveConfig config,
    bool isSaving,
  ) {
    final isMobile = config.deviceType == DeviceType.mobile;
    final isTablet = config.deviceType == DeviceType.tablet;
    final isTv = config.deviceType == DeviceType.tv;
    final minTouchTarget = DeviceUtils.minTouchTargetSize(config.deviceType);

    final sections = <Widget>[
      // 远程输入配置：仅在非手机端显示。
      if (!isMobile)
        RemoteInputSection(
          onChanged: _markAsChanged,
          onFocusSection: _handleSectionFocus,
        ),
      ApiConfigSection(
        onChanged: _markAsChanged,
        onFocusSection: _handleSectionFocus,
        hideDescription: isMobile,
        tvMode: isTv,
      ),
      // 直播源配置：仅在非手机端显示。
      if (!isMobile)
        LiveStreamSection(
          onChanged: _markAsChanged,
          onFocusSection: _handleSectionFocus,
          tvMode: isTv,
        ),
      if (UpdateSection.isSupportedPlatform) const UpdateSection(),
    ];

    final canSave = _hasChanges && !isSaving;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.all(config.spacing),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (config.deviceType == DeviceType.tv) ...[
              Text(
                '设置',
                style: TextStyle(
                  fontSize: switch (config.deviceType) {
                    DeviceType.mobile => 24,
                    DeviceType.tablet => 28,
                    DeviceType.tv => 32,
                  },
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              SizedBox(height: config.spacing),
            ],
            Expanded(
              child: ListView(
                padding: EdgeInsets.only(bottom: config.spacing),
                children: [for (final section in sections) section],
              ),
            ),
            Padding(
              padding: EdgeInsets.only(top: config.spacing),
              child: Align(
                alignment: isMobile ? Alignment.center : Alignment.centerRight,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: isMobile ? 280 : double.infinity,
                  ),
                  child: SizedBox(
                    width: isMobile ? double.infinity : (isTablet ? 140 : 120),
                    child: StyledButton(
                      text: isSaving ? '保存中...' : '保存设置',
                      variant: StyledButtonVariant.primary,
                      onPressed: canSave ? _handleSave : null,
                      style: BoxConstraints(
                        minHeight: isMobile ? minTouchTarget : 50,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 标记为「有未保存改动」。
  void _markAsChanged() {
    if (_hasChanges) return;
    setState(() => _hasChanges = true);
  }

  /// 记录当前获得焦点的分组。
  void _handleSectionFocus(String section) {
    if (_currentSection == section) return;
    _currentSection = section;
  }

  /// 远程输入写入当前分组。
  ///
  /// 对应原 TS 版 `handleRemoteInput()`（`settings.tsx:76-85`）。
  void _handleRemoteInput(String message) {
    switch (_currentSection) {
      case SettingsSectionKey.api:
        ref.read(settingsProvider.notifier).setApiBaseUrl(message);
        break;
      case SettingsSectionKey.liveStream:
        ref.read(settingsProvider.notifier).setM3uUrl(message);
        break;
    }
    _markAsChanged();
  }

  /// 保存设置。
  ///
  /// 对应原 TS 版 `handleSave()`（`settings.tsx:87-101`）。
  Future<void> _handleSave() async {
    try {
      await ref.read(settingsProvider.notifier).saveSettings();
      if (!mounted) return;
      setState(() => _hasChanges = false);
      AppToast.show('保存成功');
    } catch (_) {
      if (!mounted) return;
      await showAppDialog<void>(
        context,
        builder: (context) => AppDialog(
          title: const Text('错误'),
          content: const Text('保存设置失败'),
          actions: [
            AppDialogAction(
              label: '确定',
              isDefault: true,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      );
    }
  }
}
