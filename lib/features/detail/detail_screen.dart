import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../core/responsive/device_type.dart';
import '../../core/responsive/responsive_config.dart';
import '../../core/router/app_router.dart';
import '../../core/router/back_handler.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_cached_image.dart';
import '../../core/widgets/styled_button.dart';
import '../../core/widgets/responsive_navigation.dart';
import '../../core/widgets/app_header.dart';
import '../../data/models/api_models.dart';
import '../../data/providers/data_providers.dart';
import '../tv/app_error_state.dart';
import '../tv/tv_focus_widgets.dart';
import '../tv/tv_top_bar.dart';
import 'detail_provider.dart';

/// 详情页。
///
/// 对应原 TS 版 `app/detail.tsx`（449 行）。
///
/// 布局统一为「图片在左、介绍在右」（原版 `renderDetailContent()` 中手机端
/// 是海报占满整行在上、标题与简介在下的竖排布局，这里改为左右分栏，
/// 让手机竖屏也能一屏看到标题与简介）：
/// - 顶部信息区：左侧海报，右侧标题 / 收藏 / 元信息 / 简介；
/// - 下方内容区：平板 / TV 端为播放源与剧集列表左右并排，手机端纵向堆叠。
class DetailScreen extends ConsumerStatefulWidget {
  const DetailScreen({super.key, required this.q, this.source, this.id});

  /// 搜索关键词（即影片标题）。
  final String q;

  /// 首选源（从收藏页跳转时使用）。
  final String? source;

  /// 首选源的 ID。
  final String? id;

  @override
  ConsumerState<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends ConsumerState<DetailScreen> {
  /// 详情控制器。
  ///
  /// 提前取出以供 [dispose] 使用：Riverpod 3 在组件卸载阶段禁止再访问
  /// `ref`（会抛 StateError），而在卸载时中止搜索又必须拿到控制器。
  late final DetailNotifier _notifier;

  @override
  void initState() {
    super.initState();
    _notifier = ref.read(detailProvider.notifier);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _notifier.init(widget.q, preferredSource: widget.source, id: widget.id);
    });
  }

  @override
  void dispose() {
    // 离开页面时中止进行中的搜索
    _notifier.abort();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final detailState = ref.watch(detailProvider);
    final config = ref.watch(responsiveConfigProvider);

    Widget content;
    if (detailState.loading) {
      content = const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    } else if (detailState.error != null) {
      content = AppErrorState(
        message: detailState.error!,
        onRetry: () => _notifier.init(
          widget.q,
          preferredSource: widget.source,
          id: widget.id,
        ),
      );
    } else if (detailState.detail == null) {
      content = AppErrorState(
        message: '未找到详情信息',
        retryLabel: '重新搜索',
        onRetry: () => _notifier.init(
          widget.q,
          preferredSource: widget.source,
          id: widget.id,
        ),
      );
    } else {
      content = _DetailContent(
        state: detailState,
        config: config,
        onPlay: _handlePlay,
      );
    }

    if (config.deviceType == DeviceType.tv) {
      return Scaffold(
        body: BackHandler(
          child: SafeArea(
            child: Column(
              children: [
                const TvTopBar(showBack: true),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(top: config.isPortrait ? 40 : 16),
                    child: content,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      body: BackHandler(
        child: SafeArea(
          child: Column(
            children: [
              AppHeader(
                title: detailState.detail?.title ?? '详情',
                showBackButton: true,
              ),
              Expanded(child: ResponsiveNavigation(child: content)),
            ],
          ),
        ),
      ),
    );
  }

  /// 跳转到播放页。
  ///
  /// 对应原 TS 版 `handlePlay()`（`detail.tsx:46-59`）。
  void _handlePlay(int episodeIndex) {
    final detail = ref.read(detailProvider).detail;
    if (detail == null) return;

    ref.read(detailProvider.notifier).abort();
    ref.read(detailProvider.notifier).setCurrentEpisode(episodeIndex);

    AppNav.play(
      context,
      source: detail.source,
      id: detail.id.toString(),
      episodeIndex: episodeIndex,
      title: detail.title,
    );
  }
}

/// 桌面窗口低于此高度（逻辑像素）时改用单列纵向布局。
///
/// 双栏布局的顶部信息区约占 280px，再留出列表区的最小可视高度，
/// 低于该值时单列滚动体验更好。
const double _kCompactHeight = 560;

/// 详情内容。
class _DetailContent extends ConsumerWidget {
  const _DetailContent({
    required this.state,
    required this.config,
    required this.onPlay,
  });

  final DetailState state;
  final ResponsiveConfig config;
  final void Function(int episodeIndex) onPlay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = state.detail!;

    return LayoutBuilder(
      builder: (context, constraints) {
        // 海报宽度按设备类型收敛：手机端屏幕窄，海报小一点，
        // 右侧才能给标题与简介留出足够的横向空间。
        final posterWidth = switch (config.deviceType) {
          DeviceType.mobile => (constraints.maxWidth * 0.28).clamp(88.0, 140.0),
          DeviceType.tablet => 160.0,
          DeviceType.tv => 200.0,
        };

        // 右侧介绍区的可用宽度：视口 - 左右内边距 - 海报 - 间距。
        // 显式算出来给简介做文字排版测量，避免在 IntrinsicHeight
        // 内部再嵌 LayoutBuilder（那样内在高度会算成 0）。
        final textWidth =
            constraints.maxWidth -
            config.spacing * 2 -
            posterWidth -
            config.spacing;

        final hero = _DetailHero(
          detail: detail,
          isFavorited: state.isFavorited,
          config: config,
          posterWidth: posterWidth,
          textWidth: textWidth,
        );

        // 手机端，或桌面窗口过矮（放不下海报信息区 + 列表区）时，
        // 自动切换为单列纵向布局，整页 ListView 滚动。
        if (config.deviceType == DeviceType.mobile ||
            config.screenHeight < _kCompactHeight) {
          return ListView(
            padding: EdgeInsets.all(config.spacing),
            children: [
              hero,
              const SizedBox(height: 16),
              _SourceList(state: state, config: config, compact: true),
              const SizedBox(height: 16),
              _EpisodeList(
                episodes: detail.episodes,
                config: config,
                onSelect: onPlay,
                compact: true,
                selectedIndex: state.currentEpisodeIndex,
              ),
              SizedBox(height: config.spacing * 2),
            ],
          );
        }

        // 桌面 / TV：整页可纵向滚动。
        //
        // 原实现为固定高度 Column（顶部信息区 + Expanded 列表区），
        // 窗口高度不足时顶部固定内容直接溢出且无法滚动，只能放大窗口。
        // 改为 SingleChildScrollView + ConstrainedBox(minHeight: 视口高度)：
        // - 窗口够高：底部列表区撑满剩余空间，内部独立滚动（原观感不变）；
        // - 窗口不够高：整页向下滚动即可看到全部内容。
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: IntrinsicHeight(
              child: Column(
                children: [
                  Padding(padding: EdgeInsets.all(config.spacing), child: hero),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: config.spacing),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _SourceList(state: state, config: config),
                          ),
                          SizedBox(width: config.spacing),
                          Expanded(
                            child: _EpisodeList(
                              episodes: detail.episodes,
                              config: config,
                              onSelect: onPlay,
                              selectedIndex: state.currentEpisodeIndex,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(height: config.spacing),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 顶部信息区：海报在左，标题 / 收藏 / 元信息 / 简介在右。
class _DetailHero extends ConsumerWidget {
  const _DetailHero({
    required this.detail,
    required this.isFavorited,
    required this.config,
    required this.posterWidth,
    required this.textWidth,
  });

  final SearchResult detail;
  final bool isFavorited;
  final ResponsiveConfig config;
  final double posterWidth;

  /// 右侧介绍区的可用宽度（供简介排版测量使用）。
  final double textWidth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.read(apiClientProvider);
    final posterUrl = detail.poster.isEmpty
        ? ''
        : api.getImageProxyUrl(detail.poster);
    final isMobile = config.deviceType == DeviceType.mobile;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Poster(
          url: posterUrl,
          headersFuture: api.imageProxyHeaders(),
          width: posterWidth,
        ),
        SizedBox(width: config.spacing),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _TitleRow(
                title: detail.title,
                isFavorited: isFavorited,
                config: config,
              ),
              const SizedBox(height: 6),
              _MetaRow(detail: detail),
              const SizedBox(height: 10),
              _Description(
                text: detail.desc ?? '',
                textWidth: textWidth,
                // 折叠时只露出少量行，展开后正文完整可见。
                collapsedLines: isMobile ? 4 : 5,
                // 宽屏时展开的简介限高并内部滚动，避免把下方列表区挤没。
                maxExpandedHeight: isMobile ? null : 220,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 标题 + 收藏按钮。
class _TitleRow extends ConsumerWidget {
  const _TitleRow({
    required this.title,
    required this.isFavorited,
    required this.config,
  });

  final String title;
  final bool isFavorited;
  final ResponsiveConfig config;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fontSize = switch (config.deviceType) {
      DeviceType.mobile => 18.0,
      DeviceType.tablet => 22.0,
      DeviceType.tv => 26.0,
    };

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: AppColors.darkText,
              fontSize: fontSize,
              height: 1.25,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const SizedBox(width: 8),
        TvFocusCard(
          onSelect: () => ref.read(detailProvider.notifier).toggleFavorite(),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Icon(
              // 实心 / 空心区分收藏状态，避免两个状态看起来一样。
              isFavorited ? Icons.favorite : Icons.favorite_border,
              size: config.deviceType == DeviceType.mobile ? 22 : 26,
              color: isFavorited ? const Color(0xFFFEFF5F) : AppColors.darkIcon,
            ),
          ),
        ),
      ],
    );
  }
}

/// 元信息（年份 / 类型 / 分辨率 / 集数）。
class _MetaRow extends StatelessWidget {
  const _MetaRow({required this.detail});

  final SearchResult detail;

  @override
  Widget build(BuildContext context) {
    final meta = <String>[
      if (detail.year.isNotEmpty) detail.year,
      if (detail.typeName != null && detail.typeName!.isNotEmpty)
        detail.typeName!,
      if (detail.resolution != null && detail.resolution!.isNotEmpty)
        detail.resolution!,
      if (detail.episodes.isNotEmpty) '共 ${detail.episodes.length} 集',
    ];

    if (meta.isEmpty) return const SizedBox.shrink();

    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [for (final item in meta) _MetaChip(text: item)],
    );
  }
}

/// 元信息小标签。
class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(AppRadius.small),
        border: Border.all(color: AppColors.darkBorder, width: 1),
      ),
      child: Text(
        text,
        style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
      ),
    );
  }
}

/// 简介：折叠时只显示若干行，可展开 / 收起。
class _Description extends StatefulWidget {
  const _Description({
    required this.text,
    required this.textWidth,
    required this.collapsedLines,
    this.maxExpandedHeight,
  });

  final String text;

  /// 简介文本的可用宽度（用于排版测量）。
  final double textWidth;

  /// 折叠状态下最多显示的行数。
  final int collapsedLines;

  /// 展开后的最大高度；为 null 时不限制（随页面一起滚动）。
  final double? maxExpandedHeight;

  @override
  State<_Description> createState() => _DescriptionState();
}

class _DescriptionState extends State<_Description> {
  bool _expanded = false;

  static const TextStyle _style = TextStyle(
    color: AppColors.textSecondary,
    fontSize: 14,
    height: 1.5,
  );

  @override
  void didUpdateWidget(covariant _Description oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 切换播放源后简介内容变化，收起状态重新开始。
    if (oldWidget.text != widget.text && _expanded) {
      _expanded = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.text.trim();
    if (text.isEmpty) return const SizedBox.shrink();

    final direction = Directionality.of(context);
    final scaler = MediaQuery.textScalerOf(context);

    // 量一次：折叠后的行数是否装得下全文，装不下才需要「展开」按钮。
    final painter = TextPainter(
      text: TextSpan(text: text, style: _style),
      maxLines: widget.collapsedLines,
      textDirection: direction,
      textScaler: scaler,
    )..layout(maxWidth: widget.textWidth);
    final truncated = painter.didExceedMaxLines;
    painter.dispose();

    final Widget body;
    if (!_expanded) {
      body = SizedBox(
        width: widget.textWidth,
        child: Text(
          text,
          maxLines: widget.collapsedLines,
          overflow: TextOverflow.ellipsis,
          style: _style,
        ),
      );
    } else if (widget.maxExpandedHeight == null) {
      // 手机端：随页面一起滚动，直接铺满全文。
      body = SizedBox(
        width: widget.textWidth,
        child: Text(text, style: _style),
      );
    } else {
      // 宽屏：展开后限高并内部滚动。
      // 高度用固定值（SizedBox）而不是 ConstrainedBox —— 宽屏布局外层套了
      // IntrinsicHeight，而滚动视图的内在高度为 0，只有紧约束的 SizedBox
      // 才能让外层算准高度，否则简介区会被压扁。
      final fullPainter = TextPainter(
        text: TextSpan(text: text, style: _style),
        textDirection: direction,
        textScaler: scaler,
      )..layout(maxWidth: widget.textWidth);
      final fullHeight = fullPainter.height;
      fullPainter.dispose();

      final cap = widget.maxExpandedHeight!;
      body = SizedBox(
        width: widget.textWidth,
        height: fullHeight > cap ? cap : fullHeight,
        child: SingleChildScrollView(child: Text(text, style: _style)),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        body,
        if (truncated || _expanded)
          _ExpandToggle(
            expanded: _expanded,
            onToggle: () => setState(() => _expanded = !_expanded),
          ),
      ],
    );
  }
}

/// 展开 / 收起简介。
class _ExpandToggle extends StatelessWidget {
  const _ExpandToggle({required this.expanded, required this.onToggle});

  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return TvFocusCard(
      onSelect: onToggle,
      style: const TvFocusStyle(scale: 1.0),
      child: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              expanded ? '收起' : '展开',
              style: const TextStyle(
                color: AppColors.primary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              expanded ? LucideIcons.chevronUp : LucideIcons.chevronDown,
              size: 14,
              color: AppColors.primary,
            ),
          ],
        ),
      ),
    );
  }
}

/// 播放源列表。
class _SourceList extends ConsumerWidget {
  const _SourceList({
    required this.state,
    required this.config,
    this.compact = false,
  });

  final DetailState state;
  final ResponsiveConfig config;

  /// 单列纵向布局：内容自然撑开，由外层 ListView 统一滚动。
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wrap = Wrap(
      spacing: config.spacing,
      runSpacing: config.spacing / 2,
      children: state.searchResults
          .asMap()
          .entries
          .map((e) {
            final index = e.key;
            final item = e.value;
            final isSelected = state.detail?.source == item.source;
            return StyledButton(
              isSelected: isSelected,
              entry: index == 0,
              onPressed: () =>
                  ref.read(detailProvider.notifier).setDetail(item),
              padding: EdgeInsets.symmetric(
                horizontal: config.spacing,
                vertical: config.spacing * 0.6,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    item.sourceName,
                    style: const TextStyle(
                      color: AppColors.darkText,
                      fontSize: 15,
                    ),
                  ),
                  if (item.episodes.length > 1) ...[
                    const SizedBox(width: 6),
                    _Badge(text: '${item.episodes.length} 集'),
                  ],
                  if (item.resolution != null &&
                      item.resolution!.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    _Badge(text: item.resolution!),
                  ],
                ],
              ),
            );
          })
          .toList(growable: false),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
      children: [
        Row(
          children: [
            Text(
              '选择播放源 共 ${state.searchResults.length} 个',
              style: TextStyle(
                color: AppColors.darkText,
                fontSize: compact ? 16 : 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            if (!state.allSourcesLoaded)
              const Padding(
                padding: EdgeInsets.only(left: 10),
                child: SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.primary,
                  ),
                ),
              ),
          ],
        ),
        SizedBox(height: config.spacing / 2),
        // 双栏布局：源较多时换行堆高，自身可滚动，避免把布局撑爆；
        // 单列布局：自然撑开，随外层 ListView 滚动。
        if (compact)
          wrap
        else
          Flexible(child: SingleChildScrollView(child: wrap)),
      ],
    );
  }
}

/// 剧集列表。
class _EpisodeList extends StatelessWidget {
  const _EpisodeList({
    required this.episodes,
    required this.config,
    required this.onSelect,
    this.compact = false,
    this.selectedIndex,
  });

  final List<String> episodes;
  final ResponsiveConfig config;
  final void Function(int index) onSelect;

  /// 当前选中的剧集索引（高亮用）；null 表示未选中。
  final int? selectedIndex;

  /// 单列纵向布局：内容自然撑开，由外层 ListView 统一滚动。
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final wrap = Wrap(
      spacing: config.spacing,
      runSpacing: config.spacing / 2,
      children: List.generate(episodes.length, (index) {
        return StyledButton(
          isSelected: selectedIndex == index,
          entry: (selectedIndex ?? 0) == index,
          onPressed: () => onSelect(index),
          padding: EdgeInsets.symmetric(
            horizontal: config.spacing,
            vertical: config.spacing * 0.5,
          ),
          child: Text(
            '第 ${index + 1} 集',
            style: const TextStyle(color: AppColors.darkText, fontSize: 13),
          ),
        );
      }),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
      children: [
        Text(
          '播放列表',
          style: TextStyle(
            color: AppColors.darkText,
            fontSize: compact ? 16 : 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        SizedBox(height: config.spacing / 2),
        if (compact)
          wrap
        else
          Expanded(child: SingleChildScrollView(child: wrap)),
      ],
    );
  }
}

/// 小角标。
class _Badge extends StatelessWidget {
  const _Badge({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFF666666),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

/// 海报。
class _Poster extends StatelessWidget {
  const _Poster({
    required this.url,
    required this.headersFuture,
    required this.width,
  });

  final String url;

  /// 图片代理请求头（含会话 Cookie），异步取自 CookieJar。
  final Future<Map<String, String>> headersFuture;

  /// 海报宽度，高度按 2:3 比例推导。
  final double width;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.medium),
      child: SizedBox(
        width: width,
        height: width * 1.5,
        child: url.isEmpty
            ? Container(color: const Color(0xFF222222))
            : FutureBuilder<Map<String, String>>(
                future: headersFuture,
                builder: (context, snapshot) {
                  if (!snapshot.hasData) {
                    return Container(color: const Color(0xFF222222));
                  }
                  return AppCachedImage(
                    imageUrl: url,
                    httpHeaders: snapshot.data,
                    width: width,
                    height: width * 1.5,
                  );
                },
              ),
      ),
    );
  }
}
