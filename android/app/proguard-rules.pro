# fvp / mdk SDK 使用的 JNI 与反射接口，勿混淆
-keep class com.wangbin.** { *; }
-keep class com.arthenica.** { *; }
-dontwarn com.arthenica.**

# 保留 Flutter 插件入口
-keep class io.flutter.plugins.** { *; }
-keep class io.flutter.embedding.** { *; }

# Flutter 引擎中引用了 Play Core 延迟组件的可选类，本应用未使用该特性，
# 相关依赖不会被打入 APK；此处仅忽略缺失类告警，避免 R8 报错。
-dontwarn com.google.android.play.core.**
