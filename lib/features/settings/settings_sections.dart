import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../remote_control/remote_control_store.dart';
import '../tv/tv_focus_widgets.dart';
import '../update/update_provider.dart';
import 'settings_provider.dart';

/// 设置分组标识。
///
/// 对应原 TS 版 `app/settings.tsx` 中 `currentSection` 的取值。
class SettingsSectionKey {
  const SettingsSectionKey._();

  static const String remote = 'remote';
  static const String api = 'api';
  static const String liveStream = 'livestream';
}

/// 设置分组卡片。
///
/// 对应原 TS 版 `components/settings/SettingsSection.tsx`（68 行）。
class SettingsSectionCard extends StatelessWidget {
  const SettingsSectionCard({
    super.key,
    required this.child,
    this.focused = false,
  });

  final Widget child;

  /// 分组是否处于焦点态（描边高亮）。
  final bool focused;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: focused ? const Color(0x10007AFF) : null,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: focused ? AppColors.primary : AppColors.darkBorder,
        ),
      ),
      child: child,
    );
  }
}

/// 分组标题行。
class _SectionTitleRow extends StatelessWidget {
  const _SectionTitleRow({required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: AppColors.darkText,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              subtitle!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF888888),
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// 地址输入框。
///
/// 对应原 TS 版 `APIConfigSection` / `LiveStreamSection` 中的 `TextInput`。
class SettingsUrlInput extends StatefulWidget {
  const SettingsUrlInput({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.placeholder,
    required this.onChanged,
    this.maxLines = 1,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String placeholder;
  final ValueChanged<String> onChanged;

  /// 输入框最大行数。>1 时为多行输入（直播源可粘贴多条地址）。
  final int maxLines;

  @override
  State<SettingsUrlInput> createState() => _SettingsUrlInputState();
}

class _SettingsUrlInputState extends State<SettingsUrlInput> {
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_onFocusChanged);
    super.dispose();
  }

  void _onFocusChanged() {
    if (!mounted) return;
    final focused = widget.focusNode.hasFocus;
    if (focused != _focused) {
      setState(() => _focused = focused);
    }
  }

  @override
  Widget build(BuildContext context) {
    final multiline = widget.maxLines != 1;
    return Container(
      height: multiline ? null : 50,
      alignment: multiline ? Alignment.topLeft : Alignment.center,
      constraints: multiline
          ? const BoxConstraints(minHeight: 50, maxHeight: 160)
          : null,
      decoration: BoxDecoration(
        color: const Color(0xFF3A3A3C),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: _focused ? AppColors.primary : Colors.transparent,
          width: 2,
        ),
      ),
      child: TextField(
        controller: widget.controller,
        focusNode: widget.focusNode,
        onChanged: widget.onChanged,
        autocorrect: false,
        enableSuggestions: false,
        maxLines: widget.maxLines,
        minLines: multiline ? 3 : 1,
        // 多行时回车换行；单行时回车为「完成」
        textInputAction: multiline
            ? TextInputAction.newline
            : TextInputAction.done,
        style: const TextStyle(color: Colors.white, fontSize: 16),
        decoration: InputDecoration(
          isDense: true,
          border: InputBorder.none,
          contentPadding: EdgeInsets.symmetric(
            horizontal: 15,
            vertical: multiline ? 12 : 0,
          ),
          hintText: widget.placeholder,
          hintStyle: const TextStyle(color: Color(0xFF888888)),
        ),
      ),
    );
  }
}

/// API 地址分组。
///
/// 对应原 TS 版 `components/settings/APIConfigSection.tsx`（173 行）。
class ApiConfigSection extends ConsumerStatefulWidget {
  const ApiConfigSection({
    super.key,
    required this.onChanged,
    required this.onFocusSection,
    this.hideDescription = false,
  });

  /// 内容变更时回调（用于标记「有未保存改动」）。
  final VoidCallback onChanged;

  /// 焦点落到本分组时回调。
  final ValueChanged<String> onFocusSection;

  /// 是否隐藏「用手机访问 …」说明（手机端隐藏）。
  final bool hideDescription;

  @override
  ConsumerState<ApiConfigSection> createState() => _ApiConfigSectionState();
}

class _ApiConfigSectionState extends ConsumerState<ApiConfigSection> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: ref.read(settingsProvider).apiBaseUrl,
    );
    _focusNode = FocusNode()..addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    _focusNode
      ..removeListener(_onFocusChanged)
      ..dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (_focusNode.hasFocus) {
      widget.onFocusSection(SettingsSectionKey.api);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final remote = ref.watch(remoteControlStoreProvider);

    // 远程输入写入的值同步到输入框。
    ref.listen<String>(
      settingsProvider.select((s) => s.apiBaseUrl),
      (prev, next) => _syncController(next),
    );

    final subtitle =
        (!widget.hideDescription &&
            settings.remoteInputEnabled &&
            remote.serverUrl != null)
        ? '用手机访问 ${remote.serverUrl}，可远程输入'
        : null;

    return SettingsSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionTitleRow(title: 'API 地址', subtitle: subtitle),
          const SizedBox(height: 8),
          SettingsUrlInput(
            controller: _controller,
            focusNode: _focusNode,
            placeholder: '输入服务器地址',
            onChanged: (value) {
              ref.read(settingsProvider.notifier).setApiBaseUrl(value);
              widget.onChanged();
            },
          ),
        ],
      ),
    );
  }

  void _syncController(String value) {
    if (value == _controller.text) return;
    _controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }
}

/// 直播源地址分组。
///
/// 对应原 TS 版 `components/settings/LiveStreamSection.tsx`（168 行）。
class LiveStreamSection extends ConsumerStatefulWidget {
  const LiveStreamSection({
    super.key,
    required this.onChanged,
    required this.onFocusSection,
  });

  final VoidCallback onChanged;
  final ValueChanged<String> onFocusSection;

  @override
  ConsumerState<LiveStreamSection> createState() => _LiveStreamSectionState();
}

class _LiveStreamSectionState extends ConsumerState<LiveStreamSection> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: ref.read(settingsProvider).m3uUrl,
    );
    _focusNode = FocusNode()..addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    _focusNode
      ..removeListener(_onFocusChanged)
      ..dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (_focusNode.hasFocus) {
      widget.onFocusSection(SettingsSectionKey.liveStream);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final remote = ref.watch(remoteControlStoreProvider);

    ref.listen<String>(
      settingsProvider.select((s) => s.m3uUrl),
      (prev, next) => _syncController(next),
    );

    final subtitle = (settings.remoteInputEnabled && remote.serverUrl != null)
        ? '用手机访问 ${remote.serverUrl}，可远程输入'
        : null;

    return SettingsSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionTitleRow(title: '直播源地址', subtitle: subtitle),
          const SizedBox(height: 8),
          SettingsUrlInput(
            controller: _controller,
            focusNode: _focusNode,
            maxLines: 5,
            placeholder: '每行一条 M3U 直播源地址，多条自动合并',
            onChanged: (value) {
              ref.read(settingsProvider.notifier).setM3uUrl(value);
              widget.onChanged();
            },
          ),
          const SizedBox(height: 6),
          const Text(
            '支持粘贴多条地址，每行一条；进入直播页时会全部加载并合并频道列表。',
            style: TextStyle(color: Color(0xFF888888), fontSize: 12),
          ),
        ],
      ),
    );
  }

  void _syncController(String value) {
    if (value == _controller.text) return;
    _controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }
}

/// 远程输入分组。
///
/// 对应原 TS 版 `components/settings/RemoteInputSection.tsx`（164 行）。
class RemoteInputSection extends ConsumerWidget {
  const RemoteInputSection({
    super.key,
    required this.onChanged,
    required this.onFocusSection,
  });

  final VoidCallback onChanged;
  final ValueChanged<String> onFocusSection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final remote = ref.watch(remoteControlStoreProvider);

    void toggle() {
      ref
          .read(settingsProvider.notifier)
          .setRemoteInputEnabled(!settings.remoteInputEnabled);
      onChanged();
    }

    return SettingsSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TvFocusCard(
            onSelect: toggle,
            onFocusChange: (focused) {
              if (focused) onFocusSection(SettingsSectionKey.remote);
            },
            style: const TvFocusStyle(scale: 1.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  '启用远程输入',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.darkText,
                  ),
                ),
                // 原版禁用 Switch 的直接交互，统一由分组选中时切换。
                IgnorePointer(
                  child: Switch(
                    value: settings.remoteInputEnabled,
                    onChanged: (_) {},
                    activeThumbColor: Colors.white,
                    activeTrackColor: AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
          if (settings.remoteInputEnabled) ...[
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF2A2A2C),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _StatusRow(
                    label: '服务状态：',
                    value: remote.isServerRunning ? '运行中' : '已停止',
                    valueColor: remote.isServerRunning
                        ? AppColors.primary
                        : const Color(0xFFFF6B6B),
                  ),
                  if (remote.serverUrl != null)
                    _StatusRow(label: '访问地址：', value: remote.serverUrl!),
                  if (remote.error != null)
                    _StatusRow(
                      label: '错误：',
                      value: remote.error!,
                      valueColor: const Color(0xFFFF6B6B),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 状态行。
class _StatusRow extends StatelessWidget {
  const _StatusRow({required this.label, required this.value, this.valueColor});

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 80,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 14,
                color: valueColor ?? AppColors.darkText,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 应用更新分组。
///
/// 对应原 TS 版 `components/settings/UpdateSection.tsx`（155 行）。
///
/// 仅 Android 平台展示（更新流程为 APK 下载 + 安装）。
class UpdateSection extends ConsumerStatefulWidget {
  const UpdateSection({super.key});

  /// 当前平台是否支持应用内更新。
  static bool get isSupportedPlatform =>
      defaultTargetPlatform == TargetPlatform.android;

  @override
  ConsumerState<UpdateSection> createState() => _UpdateSectionState();
}

class _UpdateSectionState extends ConsumerState<UpdateSection> {
  bool _checking = false;

  @override
  Widget build(BuildContext context) {
    final update = ref.watch(updateProvider);

    return SettingsSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '应用更新',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: AppColors.darkText,
            ),
          ),
          const SizedBox(height: 16),
          _UpdateRow(label: '当前版本', value: 'v${update.currentVersion}'),
          if (update.updateAvailable)
            _UpdateRow(
              label: '最新版本',
              value: 'v${update.remoteVersion}',
              valueColor: AppColors.primary,
              bold: true,
            ),
          if (update.isLatestVersion && update.remoteVersion.isNotEmpty)
            const _UpdateRow(
              label: '状态',
              value: '已是最新版本',
              valueColor: AppColors.primary,
            ),
          if (update.error != null)
            _UpdateRow(
              label: '检查结果',
              value: update.error!,
              valueColor: const Color(0xFFFF6B6B),
            ),
          if (update.downloading)
            _UpdateRow(label: '下载进度', value: '${update.downloadProgress}%'),
          const SizedBox(height: 16),
          Center(
            child: SizedBox(
              width: 240,
              child: _CheckUpdateButton(
                checking: _checking,
                downloading: update.downloading,
                onPressed: _handleCheckUpdate,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 检查更新。
  Future<void> _handleCheckUpdate() async {
    setState(() => _checking = true);
    try {
      await ref.read(updateProvider.notifier).checkForUpdate();
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }
}

/// 「检查更新」按钮。
class _CheckUpdateButton extends StatelessWidget {
  const _CheckUpdateButton({
    required this.checking,
    required this.downloading,
    required this.onPressed,
  });

  final bool checking;
  final bool downloading;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final enabled = !checking && !downloading;

    return TvFocusCard(
      onSelect: enabled ? onPressed : null,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.darkBorder,
          borderRadius: BorderRadius.circular(AppRadius.medium),
        ),
        child: Opacity(
          opacity: enabled ? 1 : 0.5,
          child: Center(
            child: checking
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text(
                    '检查更新',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// 更新信息行。
class _UpdateRow extends StatelessWidget {
  const _UpdateRow({
    required this.label,
    required this.value,
    this.valueColor,
    this.bold = false,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 16, color: Color(0xFF999999)),
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 16,
                color: valueColor ?? AppColors.darkText,
                fontWeight: bold ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
