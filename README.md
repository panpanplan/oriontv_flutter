# OrionTV Flutter 📺

OrionTV 的 **Flutter 重写版**：在复刻 React Native TVOS 原版（OrionTV）全部功能的基础上，将播放器扩展到 **Android TV / iOS / macOS / Windows / Linux / Web** 六端。

本项目是一个**独立项目**——由 React Native TVOS 原版（OrionTV）迁移、用 Flutter 重写而来，现已成为**独立仓库**（[panpanplan/oriontv_flutter](https://github.com/panplan/oriontv_flutter)）单独维护。它与原版**共享同一套后端 API**（[MoonTV](https://github.com/senshinya/MoonTV)），但代码、构建与发布流程相互独立。

> **平台说明**：Flutter 版目前覆盖 Android TV、iOS、macOS、Windows、Linux、Web；**暂不支持 Apple TV**（Flutter 官方尚未提供 tvOS 平台支持，本工程的 iOS target 仅为 iPhone/iPad）。需要 Apple TV 时请使用 React Native 原版。

## ✨ 功能特性

- **六端覆盖**: 一套代码同时构建 Android TV、iOS/iPadOS、macOS、Windows、Linux 和 Web。
- **TV 优先设计**: Android TV 通过 `android.software.leanback` 系统特性识别，启用 `LEANBACK_LAUNCHER` 入口，遥控器 D-Pad 焦点导航。
- **响应式布局**: 移动端（< 768）、平板端（768–1023）、大屏端（≥ 1024）三档断点，字号、间距、点击热区随设备类型缩放。
- **声明式路由**: 基于 GoRouter 的 7 个页面路由（首页 / 详情 / 播放 / 搜索 / 直播 / 收藏 / 设置）。
- **状态管理**: Riverpod Provider 分层组织（数据层、设置、登录、播放、远程控制等）。
- **视频播放**: 基于 `fvp` 的硬件解码实现，覆盖全部目标平台（含 Windows / Linux）。
- **直播播放**: 支持 M3U 直播源解析与 HLS（`.m3u8`）流播放。
- **手机扫码遥控**: 内置 HTTP 服务（端口 `12346`），手机扫码后向电视发送文本指令。
- **会话保持**: 显式引入 Cookie 持久化，杀进程重启后仍保持登录态。
- **应用内更新**: Android 端自动检查更新、下载并安装 APK。
- **深链支持**: 注册 `oriontv://` 与 `com.oriontv.flutter://` scheme。

## 🛠️ 技术栈

- [Flutter](https://flutter.dev/) 3.41.6 / Dart 3.11.4
- [flutter_riverpod](https://riverpod.dev/) — 状态管理
- [go_router](https://pub.dev/packages/go_router) — 声明式路由
- [dio](https://pub.dev/packages/dio) — HTTP 客户端
- [cookie_jar](https://pub.dev/packages/cookie_jar) / [dio_cookie_manager](https://pub.dev/packages/dio_cookie_manager) — 会话 Cookie 持久化
- [fvp](https://pub.dev/packages/fvp) / [video_player](https://pub.dev/packages/video_player) — 视频播放
- [dpad](https://pub.dev/packages/dpad) — TV 遥控器焦点导航
- [shared_preferences](https://pub.dev/packages/shared_preferences) / [flutter_secure_storage](https://pub.dev/packages/flutter_secure_storage) — 本地存储
- [device_info_plus](https://pub.dev/packages/device_info_plus) / [connectivity_plus](https://pub.dev/packages/connectivity_plus) — 设备与网络能力探测
- [qr_flutter](https://pub.dev/packages/qr_flutter) / [lucide_icons](https://pub.dev/packages/lucide_icons) — 二维码与图标

## 📂 项目结构

```
oriontv_flutter/
├── lib/
│   ├── core/            # 核心基础设施
│   │   ├── responsive/  # 设备类型探测、断点与响应式配置
│   │   ├── router/      # GoRouter 路由表与导航辅助
│   │   ├── theme/       # 深色主题与配色
│   │   └── widgets/     # 通用组件（头部、弹窗、Toast、按钮等）
│   ├── data/            # 数据层
│   │   ├── api/         # API 客户端与请求封装
│   │   ├── models/      # 数据模型
│   │   ├── providers/   # 底层 Provider 定义
│   │   └── storage/     # 本地存储服务
│   ├── features/        # 业务功能模块
│   │   ├── auth/        # 登录与会话
│   │   ├── home/        # 首页（豆瓣榜单、分类、最近播放）
│   │   ├── search/      # 搜索与历史记录
│   │   ├── detail/      # 视频详情
│   │   ├── player/      # 播放器、选源、选集、倍速
│   │   ├── live/        # 直播（M3U 解析、HLS 播放）
│   │   ├── favorites/   # 收藏
│   │   ├── settings/    # 设置（API 地址、直播源、更新）
│   │   ├── remote_control/ # 手机扫码远程控制
│   │   ├── tv/          # TV 焦点组件
│   │   └── update/      # 检查更新与 APK 下载安装
│   └── main.dart        # 应用入口
├── test/                # 单元测试（62 个用例）
├── assets/              # 静态资源（images / fonts / tv_icons，其中 images 已在 pubspec 中声明）
├── tool/icons/          # 图标母版与生成脚本
├── android/ ios/ macos/ windows/ linux/ web/  # 平台原生工程
└── pubspec.yaml         # 依赖与版本配置
```

## 🎨 应用图标

图标由 `tool/icons/icon_master.svg` 母版派生，六个平台的资源全部由脚本统一生成：

```sh
npm i -g sharp            # 依赖：SVG → PNG 光栅化
node tool/icons/gen_icons.js
```

**设计含义**：深空底色上的品牌绿播放键，与「猎户座腰带」三星沿对角线呼应 —— 兼具体现视频播放属性与 Orion（猎户座）的命名。

各平台规范差异由脚本自动处理：

| 平台 | 处理方式 |
|---|---|
| iOS | 方形无圆角、无透明通道（系统自行裁切遮罩） |
| macOS | 圆角矩形（约 22.37% 圆角）+ 四周 10% 留白，符合 Apple 图标规范 |
| Android | 5 档密度 mipmap + 自适应图标（背景色 + 透明前景层，图形限制在中心 66/108 安全区） |
| Android TV | 320×180 横版启动器横幅 |
| Web | favicon、PWA 图标、maskable 图标（内容缩进中心 80% 安全区） |

## 🚀 快速开始

### 环境准备

请确保您的开发环境中已安装以下软件：

- [Flutter](https://docs.flutter.dev/get-started/install) 3.41.6 或更高版本（需包含 Dart 3.11.4+）
- [Xcode](https://developer.apple.com/xcode/)（用于 iOS / macOS 构建）
- [Android Studio](https://developer.android.com/studio)（用于 Android TV 构建）

### 获取依赖

```sh
cd oriontv_flutter

flutter pub get
```

### 运行

```sh
# 列出可用设备
flutter devices

# 运行到指定设备（<device_id> 取自上一步）
flutter run -d <device_id>

# 调试模式热重载
flutter run -d <device_id> --debug
```

### 构建

```sh
# Android TV APK（Release）
# 显式指定双 ABI：只保留电视盒子用得上的 32 / 64 位 ARM，
# 排除 x86_64 模拟器架构，APK 体积可减少约 20MB（95MB → 75MB）。
flutter build apk --release --target-platform android-arm,android-arm64

# Android TV APK（Debug）
flutter build apk --debug --target-platform android-arm,android-arm64

# 若需安装到 x86_64 模拟器，改用：
# flutter build apk --release --target-platform android-x64

# iOS / macOS
flutter build ios --release
flutter build macos --release

# Windows / Linux
flutter build windows --release
flutter build linux --release

# Web
flutter build web --release
```

### 测试与静态检查

```sh
# 运行单元测试
flutter test

# 静态分析
flutter analyze
```

## ⚙️ 配置说明

首次启动后请在「设置」页填写以下两项：

- **API 地址**: MoonTV 服务端地址。留空时无法加载内容；支持 `example.com`（自动补 `https://`）与 `192.168.1.10:3000`（自动补 `http://`）两种写法。
- **直播源地址**: 可选，填写 M3U 直播源地址后可在「直播」页观看。

其他可选配置：

- **远程输入**: 默认开启。在非移动端启动内置 HTTP 服务（`0.0.0.0:12346`），手机扫码后即可向电视发送文本指令。
- **视频源**: 可单独启用/禁用服务端下发的各个视频源。

## 📌 与原版 React Native 版本的差异

- **路由**: Expo Router 文件路由 → GoRouter 声明式路由。
- **状态管理**: Zustand Store → Riverpod Provider。
- **网络层**: RN 隐式 Cookie 行为 → Dio + 显式 Cookie 持久化（原生端用 `PersistCookieJar`，Web 端退回内存态）。
- **HTTP 服务**: 原版手写 201 行 TCP 报文解析器 → 直接使用 `dart:io` 的 `HttpServer`，更健壮。
  > 受 `dart:io` 限制，远程控制服务**仅在原生平台可用**，Web 端不可用。
- **播放器**: Expo AV → `fvp`，并额外覆盖了 Windows / Linux。
- **应用更新**: `expo-file-system` / `expo-intent-launcher` → `dio` 流式下载 + `open_filex` 拉起系统安装器（仅 Android 可安装 APK）。
- **设备判定**: 原版宽度判定与 `Platform.isTV` 互相矛盾 → 改为「平台能力探测 + 宽度断点」双重判断。

## 📝 License

本项目采用 MIT 许可证。

## ⚠️ 免责声明

OrionTV 仅作为视频搜索工具，不存储、上传或分发任何视频内容。所有视频均来自第三方 API 接口提供的搜索结果。如有侵权内容，请联系相应的内容提供方。

本项目开发者不对使用本项目产生的任何后果负责。使用本项目时，您必须遵守当地的法律法规。

## 🙏 致谢

本项目受到以下开源项目的启发：

- [OrionTV](https://github.com/orion-lib/OrionTV) - 原版 React Native TVOS 播放器，本项目由其迁移并用 Flutter 重写
- [MoonTV](https://github.com/senshinya/MoonTV) - 一个基于 Next.js 的视频聚合应用
- [LibreTV](https://github.com/LibreSpark/LibreTV) - 一个开源的视频流媒体应用

感谢以下项目提供 API Key 的赞助

- [gpt-load](https://github.com/tbphp/gpt-load) - 一个高性能的 OpenAI 格式 API 多密钥轮询代理服务器，支持负载均衡，使用 Go 语言开发
