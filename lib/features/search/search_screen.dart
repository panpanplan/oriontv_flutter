import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../core/responsive/device_type.dart';
import '../../core/responsive/responsive_config.dart';
import '../../core/router/app_router.dart';
import '../../core/router/back_handler.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/responsive_navigation.dart';
import '../../core/widgets/styled_button.dart';
import '../home/video_card.dart';
import '../remote_control/remote_control_store.dart';
import '../tv/app_dialog.dart';
import '../tv/app_error_state.dart';
import '../tv/tv_top_bar.dart';
import '../settings/settings_provider.dart';
import 'search_provider.dart';

/// 搜索页。
///
/// 对应原 TS 版 `app/search.tsx`（239 行）。
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key, this.initialQuery});

  /// 初始关键词。用于路由带 `?q=` 参数进入时的预填与自动搜索。
  final String? initialQuery;

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChanged);

    final query = widget.initialQuery;
    if (query != null && query.trim().isNotEmpty) {
      _controller.text = query;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(searchProvider.notifier).search(query);
      });
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _focusNode
      ..removeListener(_onFocusChanged)
      ..dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  /// 输入变化：防抖自动搜索（桌面端边输边搜，避免每个字符都发请求）。
  ///
  /// 远程输入是整段写入 controller.text 并直接调 search，不走 onChanged，
  /// 因此不会与防抖冲突。
  void _onQueryChanged(String value) {
    _searchDebounce?.cancel();
    if (value.trim().isEmpty) return;
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      ref.read(searchProvider.notifier).search(value);
    });
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(responsiveConfigProvider);
    final state = ref.watch(searchProvider);

    // 远程输入：手机端发送的文本直接作为关键词并触发搜索。
    ref.listen<RemoteControlState>(remoteControlStoreProvider, (prev, next) {
      final message = next.lastMessage;
      if (message == null || message.isEmpty) return;
      if (next.targetPage != 'search') return;

      // 延迟到本轮构建结束后再写 Provider：ref.listen 的回调可能发生在
      // widget 树构建期，此时同步修改 Provider 会触发 Riverpod 的
      // 「构建期修改 Provider」异常。
      Future.microtask(() {
        if (!mounted) return;

        _controller.text = message;
        _controller.selection = TextSelection.collapsed(offset: message.length);
        ref.read(searchProvider.notifier).search(message);

        // 消费后清空，避免重复触发。
        ref.read(remoteControlStoreProvider.notifier).clearMessage();
      });
    });

    final content = _buildContent(context, config, state);

    // TV 端：统一顶栏导航 + 内容区；不套导航外壳（原版 `search.tsx:177-179`）。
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
            const AppHeader(title: '搜索', showBackButton: true),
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
    SearchState state,
  ) {
    return Padding(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          _buildSearchBar(context, config),
          Expanded(child: _buildResults(context, config, state)),
        ],
      ),
    );
  }

  /// 搜索栏：输入框 + 搜索按钮 + 二维码按钮。
  Widget _buildSearchBar(BuildContext context, ResponsiveConfig config) {
    final isMobile = config.deviceType == DeviceType.mobile;
    final minTouchTarget = DeviceUtils.minTouchTargetSize(config.deviceType);
    final buttonSize = isMobile ? minTouchTarget : 50.0;
    final focused = _focusNode.hasFocus;

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: config.spacing),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: buttonSize,
              padding: EdgeInsets.symmetric(horizontal: config.spacing),
              decoration: BoxDecoration(
                color: AppColors.inputBackground,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: focused ? AppColors.primary : Colors.transparent,
                  width: 2,
                ),
              ),
              alignment: Alignment.center,
              child: TextField(
                controller: _controller,
                focusNode: _focusNode,
                textInputAction: TextInputAction.search,
                style: TextStyle(
                  color: AppColors.darkText,
                  fontSize: isMobile ? 16 : 18,
                ),
                onChanged: _onQueryChanged,
                onSubmitted: (_) => _onSearchPress(),
                decoration: const InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  hintText: '搜索电影、剧集...',
                  hintStyle: TextStyle(color: Color(0xFF888888)),
                ),
              ),
            ),
          ),
          SizedBox(width: config.spacing / 2),
          StyledButton(
            onPressed: _onSearchPress,
            padding: EdgeInsets.zero,
            style: BoxConstraints.tightFor(
              width: buttonSize,
              height: buttonSize,
            ),
            child: Icon(
              LucideIcons.search,
              color: Colors.white,
              size: isMobile ? 20 : 24,
            ),
          ),
          // 手机端不显示二维码按钮（原版 `search.tsx:157`）。
          if (config.deviceType != DeviceType.mobile) ...[
            SizedBox(width: config.spacing / 2),
            StyledButton(
              onPressed: _handleQrPress,
              padding: EdgeInsets.zero,
              style: BoxConstraints.tightFor(
                width: buttonSize,
                height: buttonSize,
              ),
              child: Icon(
                LucideIcons.qrCode,
                color: Colors.white,
                size: config.deviceType == DeviceType.tv ? 24 : 20,
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// 结果区：加载中 / 出错 / 空态 / 结果网格。
  Widget _buildResults(
    BuildContext context,
    ResponsiveConfig config,
    SearchState state,
  ) {
    if (state.loading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }

    if (state.error != null) {
      return AppErrorState(
        message: state.error!,
        onRetry: () =>
            ref.read(searchProvider.notifier).search(_controller.text),
      );
    }

    if (state.results.isEmpty) {
      // keyword 非空说明已搜过但无结果 → 中性提示；否则是初始未搜索。
      final noResults = state.keyword.isNotEmpty;
      return Center(
        child: Text(
          noResults ? '没有找到相关内容' : '输入关键词开始搜索',
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 15),
        ),
      );
    }

    return GridView.builder(
      padding: EdgeInsets.all(config.spacing),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: config.columns,
        mainAxisSpacing: config.spacing,
        crossAxisSpacing: config.spacing,
        childAspectRatio: config.cardWidth / config.cardHeight,
      ),
      itemCount: state.results.length,
      itemBuilder: (context, index) {
        final item = state.results[index];
        return VideoCard(
          entry: index == 0,
          id: item.id.toString(),
          source: item.source,
          title: item.title,
          poster: item.poster,
          year: item.year,
          sourceName: item.sourceName,
          width: config.cardWidth,
          height: config.cardHeight,
        );
      },
    );
  }

  /// 触发搜索。
  void _onSearchPress() {
    FocusScope.of(context).unfocus();
    ref.read(searchProvider.notifier).search(_controller.text);
  }

  /// 二维码按钮：远程输入未启用时提示去设置，否则弹出二维码。
  Future<void> _handleQrPress() async {
    final remoteInputEnabled = ref.read(settingsProvider).remoteInputEnabled;
    if (!remoteInputEnabled) {
      await _showRemoteInputDisabledDialog();
      return;
    }
    ref.read(remoteControlStoreProvider.notifier).showModal('search');
  }

  /// 「远程输入未启用」提示框。
  Future<void> _showRemoteInputDisabledDialog() async {
    await showAppDialog<void>(
      context,
      builder: (context) => AppDialog(
        title: const Text('远程输入未启用'),
        content: const Text('请先在设置页面中启用远程输入功能'),
        actions: [
          AppDialogAction(
            label: '取消',
            onPressed: () => Navigator.of(context).pop(),
          ),
          AppDialogAction(
            label: '去设置',
            isDefault: true,
            onPressed: () {
              Navigator.of(context).pop();
              AppNav.settings(context);
            },
          ),
        ],
      ),
    );
  }
}
