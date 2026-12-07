import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_theme.dart';
import '../../data/providers/data_providers.dart';
import '../tv/app_dialog.dart';
import '../tv/tv_focus_widgets.dart';

/// 视频卡片。
///
/// 对应原 TS 版 `components/VideoCard.tv.tsx`（363 行），
/// 同时覆盖 mobile / tablet 变体 —— 三套变体的核心差异仅在尺寸与
/// 交互方式（触摸 vs 遥控器），故统一为一个响应式组件，
/// 通过 [TvFocusCard] 自动获得焦点能力（触摸端可点击，TV 端可聚焦）。
class VideoCard extends ConsumerWidget {
  const VideoCard({
    super.key,
    required this.id,
    required this.source,
    required this.title,
    required this.poster,
    this.year,
    this.rate,
    this.sourceName,
    this.progress,
    this.playTime = 0,
    this.episodeIndex,
    this.totalEpisodes,
    this.onRecordDeleted,
    this.width,
    this.height,
    this.entry = false,
  });

  final String id;
  final String source;
  final String title;
  final String poster;
  final String? year;
  final String? rate;
  final String? sourceName;

  /// 播放进度（0.0 ~ 1.0）。
  final double? progress;

  /// 已播放时长（秒）。
  final int playTime;

  /// 集索引（1 基，与服务端记录一致）。
  final int? episodeIndex;

  final int? totalEpisodes;

  /// 删除播放记录后的回调。
  final VoidCallback? onRecordDeleted;

  final double? width;
  final double? height;

  /// 是否为所在焦点区域的进入焦点目标（通常列表第一项传 true）。
  final bool entry;

  /// 是否为「继续观看」状态。
  bool get isContinueWatching =>
      progress != null && progress! > 0 && progress! < 1;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.watch(apiClientProvider);
    final posterUrl = poster.isEmpty
        ? ''
        : api.getImageProxyUrl(poster);

    return TvFocusCard(
      entry: entry,
      onSelect: () => _handlePress(context),
      onLongSelect: isContinueWatching
          ? () => _handleLongPress(context, ref)
          : null,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Poster(
            posterUrl: posterUrl,
            headersFuture: api.imageProxyHeaders(),
            width: width,
            height: height,
            isContinueWatching: isContinueWatching,
            progress: progress ?? 0,
            rate: rate,
            year: year,
            sourceName: sourceName,
          ),
          const SizedBox(height: 6),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.darkText,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (isContinueWatching)
            Text(
              '第${episodeIndex ?? 1}集 已观看 ${((progress ?? 0) * 100).round()}%',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.primary,
                fontSize: 12,
              ),
            ),
        ],
      ),
    );
  }

  /// 点击行为。
  ///
  /// 对应原 TS 版 `handlePress()`：有播放进度时直接进播放页，
  /// 否则进详情页。
  void _handlePress(BuildContext context) {
    if (progress != null && episodeIndex != null) {
      AppNav.play(
        context,
        source: source,
        id: id,
        episodeIndex: episodeIndex! - 1,
        title: title,
        position: playTime * 1000,
      );
    } else {
      AppNav.detail(context, source: source, q: title);
    }
  }

  /// 长按行为：删除播放记录。
  ///
  /// 对应原 TS 版 `handleLongPress()`：弹出确认框，
  /// 确认后从本地存储删除并回调 [onRecordDeleted]。
  Future<void> _handleLongPress(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final confirmed = await showAppDialog<bool>(
      context,
      builder: (context) => AppDialog(
        title: const Text('删除观看记录'),
        content: Text('确定要删除"$title"的观看记录吗？'),
        actions: [
          AppDialogAction(
            label: '取消',
            onPressed: () => Navigator.of(context).pop(false),
          ),
          AppDialogAction(
            label: '删除',
            isDefault: true,
            isDestructive: true,
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    try {
      final playRecordManager = ref.read(playRecordManagerProvider);
      await playRecordManager.remove(source, id);

      if (onRecordDeleted != null) {
        onRecordDeleted!();
      } else if (context.mounted) {
        // 无回调时退回首页刷新（原实现为 router.replace("/")）
        AppNav.goHome(context);
      }
    } catch (_) {
      if (!context.mounted) return;
      await showAppDialog<void>(
        context,
        builder: (context) => AppDialog(
          title: const Text('错误'),
          content: const Text('删除观看记录失败，请重试'),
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

/// 海报区域。
class _Poster extends StatelessWidget {
  const _Poster({
    required this.posterUrl,
    required this.headersFuture,
    required this.width,
    required this.height,
    required this.isContinueWatching,
    required this.progress,
    this.rate,
    this.year,
    this.sourceName,
  });

  final String posterUrl;

  /// 图片代理请求头（含会话 Cookie），异步取自 CookieJar。
  final Future<Map<String, String>> headersFuture;
  final double? width;
  final double? height;
  final bool isContinueWatching;
  final double progress;
  final String? rate;
  final String? year;
  final String? sourceName;

  @override
  Widget build(BuildContext context) {
    final w = width ?? 160;
    final h = height ?? 240;

    return SizedBox(
      width: w,
      height: h,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.medium),
            child: posterUrl.isEmpty
                ? Container(color: const Color(0xFF222222))
                : FutureBuilder<Map<String, String>>(
                    future: headersFuture,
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

          // 继续观看角标
          if (isContinueWatching)
            Positioned(
              top: 6,
              left: 6,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.play, size: 12, color: Colors.white),
                    SizedBox(width: 4),
                    Text(
                      '继续观看',
                      style: TextStyle(color: Colors.white, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ),

          // 评分
          if (rate != null && rate!.isNotEmpty)
            Positioned(
              top: 6,
              right: 6,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      LucideIcons.star,
                      size: 11,
                      color: Color(0xFFFFD700),
                    ),
                    const SizedBox(width: 3),
                    Text(
                      rate!,
                      style: const TextStyle(color: Colors.white, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ),

          // 进度条
          if (isContinueWatching)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                height: 3,
                color: Colors.black.withValues(alpha: 0.5),
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: progress.clamp(0.0, 1.0),
                  child: Container(color: AppColors.primary),
                ),
              ),
            ),

          // 年份 / 来源角标
          if (year != null || sourceName != null)
            Positioned(
              bottom: isContinueWatching ? 6 : 6,
              left: 6,
              child: Row(
                children: [
                  if (year != null && year!.isNotEmpty)
                    _Badge(text: year!),
                  if (sourceName != null && sourceName!.isNotEmpty) ...[
                    const SizedBox(width: 4),
                    _Badge(text: sourceName!),
                  ],
                ],
              ),
            ),
        ],
      ),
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
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: const TextStyle(color: Colors.white, fontSize: 11),
      ),
    );
  }
}
