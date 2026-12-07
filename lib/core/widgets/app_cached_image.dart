import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

/// 带内存缓存尺寸限制的图片组件。
///
/// 统一按**显示尺寸**（× `devicePixelRatio`）设置 `memCacheWidth` /
/// `memCacheHeight`，避免服务端原图（可能远大于显示尺寸，如 1080p+ 海报）
/// 按原始分辨率解码入内存，降低长列表快速滚动时的内存峰值与卡顿风险，
/// TV 大屏场景收益更明显。
class AppCachedImage extends StatelessWidget {
  const AppCachedImage({
    super.key,
    required this.imageUrl,
    this.httpHeaders,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.placeholder,
    this.errorWidget,
  });

  /// 图片地址。
  final String imageUrl;

  /// 请求头（图片代理需要带会话 Cookie 时传入）。
  final Map<String, String>? httpHeaders;

  /// 显示宽度。传入后会据此限制内存缓存宽度。
  final double? width;

  /// 显示高度。传入后会据此限制内存缓存高度。
  final double? height;

  final BoxFit fit;

  final Widget Function(BuildContext, String)? placeholder;

  final Widget Function(BuildContext, String, Object)? errorWidget;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cacheWidth = width != null ? (width! * dpr).round() : null;
    final cacheHeight = height != null ? (height! * dpr).round() : null;

    Widget fallback(BuildContext _) =>
        Container(color: const Color(0xFF222222));

    return CachedNetworkImage(
      imageUrl: imageUrl,
      httpHeaders: httpHeaders,
      width: width,
      height: height,
      fit: fit,
      memCacheWidth: cacheWidth,
      memCacheHeight: cacheHeight,
      placeholder: placeholder ?? (context, _) => fallback(context),
      errorWidget: errorWidget ?? (context, _, error) => fallback(context),
    );
  }
}
