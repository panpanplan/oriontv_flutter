import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../core/responsive/device_type.dart';
import '../../core/responsive/responsive_config.dart';
import '../../core/router/app_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/styled_button.dart';
import '../../core/widgets/responsive_navigation.dart';
import '../../core/widgets/app_header.dart';
import '../../data/models/api_models.dart';
import '../../data/providers/data_providers.dart';
import '../tv/tv_focus_widgets.dart';
import 'detail_provider.dart';

/// 详情页。
///
/// 对应原 TS 版 `app/detail.tsx`（449 行）。
///
/// 布局分两种（原版 `renderDetailContent()`）：
/// - 手机：海报在上、信息在下，全部纵向滚动；
/// - 平板 / TV：海报在左、信息在右，剧集列表独立滚动。
class DetailScreen extends ConsumerStatefulWidget {
  const DetailScreen({
    super.key,
    required this.q,
    this.source,
    this.id,
  });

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
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(detailProvider.notifier).init(
            widget.q,
            preferredSource: widget.source,
            id: widget.id,
          );
    });
  }

  @override
  void dispose() {
    // 离开页面时中止进行中的搜索
    ref.read(detailProvider.notifier).abort();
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
      content = Center(
        child: Padding(
          padding: EdgeInsets.all(config.spacing),
          child: Text(
            detailState.error!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textSecondary),
          ),
        ),
      );
    } else if (detailState.detail == null) {
      content = const Center(
        child: Text(
          '未找到详情信息',
          style: TextStyle(color: AppColors.textSecondary),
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
        body: SafeArea(
          child: Padding(
            padding: EdgeInsets.only(top: config.isPortrait ? 40 : 16),
            child: content,
          ),
        ),
      );
    }

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            AppHeader(
              title: detailState.detail?.title ?? '详情',
              showBackButton: true,
            ),
            Expanded(
              child: ResponsiveNavigation(child: content),
            ),
          ],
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

    // 手机端，或桌面窗口过矮（放不下海报信息区 + 列表区）时，
    // 自动切换为单列纵向布局，整页 ListView 滚动。
    if (config.deviceType == DeviceType.mobile ||
        config.screenHeight < _kCompactHeight) {
      return ListView(
        padding: EdgeInsets.all(config.spacing),
        children: [
          _MobileHeader(detail: detail, isFavorited: state.isFavorited),
          const SizedBox(height: 12),
          _Description(text: detail.desc ?? ''),
          const SizedBox(height: 12),
          _SourceList(state: state, config: config, compact: true),
          const SizedBox(height: 16),
          _EpisodeList(
            episodes: detail.episodes,
            config: config,
            onSelect: onPlay,
            compact: true,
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
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: IntrinsicHeight(
              child: Column(
                children: [
                  Padding(
                    padding: EdgeInsets.all(config.spacing),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _Poster(
                          url: _posterUrl(ref, detail.poster),
                          headersFuture:
                              ref.read(apiClientProvider).imageProxyHeaders(),
                          size: config.isTv ? 200 : 160,
                        ),
                        SizedBox(width: config.spacing),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _TitleRow(
                                title: detail.title,
                                isFavorited: state.isFavorited,
                              ),
                              const SizedBox(height: 8),
                              _MetaRow(detail: detail),
                              const SizedBox(height: 8),
                              SizedBox(
                                height: 150,
                                child: SingleChildScrollView(
                                  child: _Description(text: detail.desc ?? ''),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding:
                          EdgeInsets.symmetric(horizontal: config.spacing),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _SourceList(
                              state: state,
                              config: config,
                            ),
                          ),
                          SizedBox(width: config.spacing),
                          Expanded(
                            child: _EpisodeList(
                              episodes: detail.episodes,
                              config: config,
                              onSelect: onPlay,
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

  String _posterUrl(WidgetRef ref, String poster) {
    if (poster.isEmpty) return '';
    return ref.read(apiClientProvider).getImageProxyUrl(poster);
  }
}

/// 手机端顶部（海报 + 标题 + 收藏）。
class _MobileHeader extends ConsumerWidget {
  const _MobileHeader({required this.detail, required this.isFavorited});

  final SearchResult detail;
  final bool isFavorited;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(responsiveConfigProvider);
    final api = ref.read(apiClientProvider);
    final posterUrl =
        detail.poster.isEmpty ? '' : api.getImageProxyUrl(detail.poster);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 280,
          width: double.infinity,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.medium),
            child: posterUrl.isEmpty
                ? Container(color: const Color(0xFF222222))
                : FutureBuilder<Map<String, String>>(
                    future: api.imageProxyHeaders(),
                    builder: (context, snapshot) {
                      if (!snapshot.hasData) {
                        return Container(color: const Color(0xFF222222));
                      }
                      return CachedNetworkImage(
                        imageUrl: posterUrl,
                        httpHeaders: snapshot.data,
                        fit: BoxFit.cover,
                        placeholder: (_, _) =>
                            Container(color: const Color(0xFF222222)),
                        errorWidget: (_, _, _) =>
                            Container(color: const Color(0xFF222222)),
                      );
                    },
                  ),
          ),
        ),
        SizedBox(height: config.spacing),
        _TitleRow(title: detail.title, isFavorited: isFavorited),
        SizedBox(height: config.spacing / 2),
        _MetaRow(detail: detail),
      ],
    );
  }
}

/// 标题 + 收藏按钮。
class _TitleRow extends ConsumerWidget {
  const _TitleRow({required this.title, required this.isFavorited});

  final String title;
  final bool isFavorited;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.darkText,
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        TvFocusCard(
          onSelect: () => ref.read(detailProvider.notifier).toggleFavorite(),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Icon(
              isFavorited ? LucideIcons.heart : LucideIcons.heart,
              size: 24,
              color: isFavorited ? const Color(0xFFFEFF5F) : AppColors.darkIcon,
            ),
          ),
        ),
      ],
    );
  }
}

/// 元信息（年份 / 类型）。
class _MetaRow extends StatelessWidget {
  const _MetaRow({required this.detail});

  final SearchResult detail;

  @override
  Widget build(BuildContext context) {
    final meta = <String>[
      if (detail.year.isNotEmpty) detail.year,
      if (detail.typeName != null && detail.typeName!.isNotEmpty)
        detail.typeName!,
    ];

    if (meta.isEmpty) return const SizedBox.shrink();

    return Row(
      children: [
        for (final item in meta)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Text(
              item,
              style: const TextStyle(color: AppColors.darkIcon, fontSize: 14),
            ),
          ),
      ],
    );
  }
}

/// 简介。
class _Description extends StatelessWidget {
  const _Description({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    if (text.isEmpty) return const SizedBox.shrink();
    return Text(
      text,
      style: const TextStyle(
        color: AppColors.textSecondary,
        fontSize: 14,
        height: 1.5,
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
      children: state.searchResults.map((item) {
        final isSelected = state.detail?.source == item.source;
        return StyledButton(
          isSelected: isSelected,
          entry: state.searchResults.indexOf(item) == 0,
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
      }).toList(growable: false),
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
  });

  final List<String> episodes;
  final ResponsiveConfig config;
  final void Function(int index) onSelect;

  /// 单列纵向布局：内容自然撑开，由外层 ListView 统一滚动。
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final wrap = Wrap(
      spacing: config.spacing,
      runSpacing: config.spacing / 2,
      children: List.generate(episodes.length, (index) {
        return StyledButton(
          onPressed: () => onSelect(index),
          padding: EdgeInsets.symmetric(
            horizontal: config.spacing,
            vertical: config.spacing * 0.5,
          ),
          child: Text(
            '第 ${index + 1} 集',
            style: const TextStyle(
              color: AppColors.darkText,
              fontSize: 13,
            ),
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
    required this.size,
  });

  final String url;

  /// 图片代理请求头（含会话 Cookie），异步取自 CookieJar。
  final Future<Map<String, String>> headersFuture;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.medium),
      child: SizedBox(
        width: size,
        height: size * 1.5,
        child: url.isEmpty
            ? Container(color: const Color(0xFF222222))
            : FutureBuilder<Map<String, String>>(
                future: headersFuture,
                builder: (context, snapshot) {
                  if (!snapshot.hasData) {
                    return Container(color: const Color(0xFF222222));
                  }
                  return CachedNetworkImage(
                    imageUrl: url,
                    httpHeaders: snapshot.data,
                    fit: BoxFit.cover,
                    placeholder: (_, _) =>
                        Container(color: const Color(0xFF222222)),
                    errorWidget: (_, _, _) =>
                        Container(color: const Color(0xFF222222)),
                  );
                },
              ),
      ),
    );
  }
}
