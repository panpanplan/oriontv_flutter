import 'package:dpad/dpad.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
    this.tvMode = false,
    this.tvTitle,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String placeholder;
  final ValueChanged<String> onChanged;

  /// 输入框最大行数。>1 时为多行输入（直播源可粘贴多条地址）。
  final int maxLines;

  /// TV 端编辑弹窗的标题。
  final String? tvTitle;

  /// 是否为 TV 端。
  ///
  /// 电视的软键盘是一个独立窗口：输入框一获得焦点就会弹出键盘，
  /// 键盘随即抢走方向键，遥控器既看不到「保存设置」按钮也走不出输入框。
  /// TV 端因此把输入框换成「只读展示 + 选中后弹窗编辑」：
  /// 展示态不建立文本输入连接，系统不会弹键盘，方向键可以自由穿过；
  /// 真正输入时在弹窗里进行，键盘弹出也只遮挡弹窗本身。
  final bool tvMode;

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

  /// TV 端：按确定键打开编辑弹窗。
  Future<void> _openTvEditor() async {
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => _TvUrlEditDialog(
        title: widget.tvTitle ?? '编辑地址',
        initialValue: widget.controller.text,
        placeholder: widget.placeholder,
        maxLines: widget.maxLines,
      ),
    );
    if (result == null || !mounted) return;
    widget.controller.text = result;
    widget.onChanged(result);
  }

  /// TV 端：响应遥控器确定键。
  ///
  /// 按键集合与全应用的遥控器语义保持一致（见 [DpadKeySet.defaultSelect]）：
  /// 电视遥控器的中心键是 [LogicalKeyboardKey.select]，键盘回车则是
  /// [LogicalKeyboardKey.enter]。
  KeyEventResult _handleTvKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (!DpadKeySet.defaultSelect.contains(event.logicalKey)) {
      return KeyEventResult.ignored;
    }
    _openTvEditor();
    return KeyEventResult.handled;
  }

  /// TV 端：只读展示当前值。
  Widget _buildTvValue() {
    final multiline = widget.maxLines != 1;
    final text = widget.controller.text;
    final empty = text.isEmpty;
    return Focus(
      focusNode: widget.focusNode,
      onKeyEvent: _handleTvKeyEvent,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 15,
          vertical: multiline ? 12 : 0,
        ),
        child: Text(
          empty ? widget.placeholder : text,
          maxLines: multiline ? widget.maxLines : 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: empty ? const Color(0xFF888888) : Colors.white,
            fontSize: 16,
          ),
        ),
      ),
    );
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
      child: widget.tvMode
          ? _buildTvValue()
          : TextField(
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

/// TV 端编辑地址的弹窗。
///
/// 单独做成弹窗的原因：只有弹窗内才允许系统弹出软键盘，
/// 设置页本身因此不会被键盘窗口遮挡，方向键也不会被键盘抢走。
class _TvUrlEditDialog extends StatefulWidget {
  const _TvUrlEditDialog({
    required this.title,
    required this.initialValue,
    required this.placeholder,
    this.maxLines = 1,
  });

  final String title;
  final String initialValue;
  final String placeholder;
  final int maxLines;

  @override
  State<_TvUrlEditDialog> createState() => _TvUrlEditDialogState();
}

class _TvUrlEditDialogState extends State<_TvUrlEditDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialValue,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() => Navigator.of(context).pop(_controller.text);

  @override
  Widget build(BuildContext context) {
    final multiline = widget.maxLines != 1;
    return AlertDialog(
      title: Text(
        widget.title,
        style: const TextStyle(color: Colors.white, fontSize: 20),
      ),
      content: TextField(
        controller: _controller,
        autofocus: true,
        autocorrect: false,
        enableSuggestions: false,
        maxLines: widget.maxLines,
        minLines: multiline ? 3 : 1,
        // 单行用「完成」收尾（遥控器键盘上的 ✓ 即触发它）；
        // 多行必须保留换行键，否则无法逐行粘贴多条地址。
        textInputAction: multiline
            ? TextInputAction.newline
            : TextInputAction.done,
        onSubmitted: multiline ? null : (_) => _submit(),
        style: const TextStyle(color: Colors.white, fontSize: 16),
        decoration: InputDecoration(
          isDense: true,
          hintText: widget.placeholder,
          hintStyle: const TextStyle(color: Color(0xFF888888)),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        TextButton(onPressed: _submit, child: const Text('确定')),
      ],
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
    this.tvMode = false,
  });

  /// 内容变更时回调（用于标记「有未保存改动」）。
  final VoidCallback onChanged;

  /// 焦点落到本分组时回调。
  final ValueChanged<String> onFocusSection;

  /// 是否隐藏「用手机访问 …」说明（手机端隐藏）。
  final bool hideDescription;

  /// 是否为 TV 端（输入框改为只读展示 + 弹窗编辑）。
  final bool tvMode;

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
            tvMode: widget.tvMode,
            tvTitle: '编辑 API 地址',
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
    this.tvMode = false,
  });

  final VoidCallback onChanged;
  final ValueChanged<String> onFocusSection;

  /// 是否为 TV 端（输入框改为只读展示 + 弹窗编辑）。
  final bool tvMode;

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
            tvMode: widget.tvMode,
            tvTitle: '编辑直播源地址',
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
