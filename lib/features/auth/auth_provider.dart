import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api/api_client.dart';
import '../../data/models/api_models.dart';
import '../../data/providers/data_providers.dart';
import '../../data/storage/storage_service.dart';
import '../settings/settings_provider.dart';

/// 认证状态。
///
/// 对应原 TS 版 `stores/authStore.ts` 的 `AuthState`。
class AuthState {
  const AuthState({
    this.isLoggedIn = false,
    this.isLoginModalVisible = false,
    this.isChecking = false,
    this.lastError,
  });

  /// 是否已登录。
  final bool isLoggedIn;

  /// 是否显示登录弹窗。
  final bool isLoginModalVisible;

  /// 是否正在检查登录状态。
  final bool isChecking;

  /// 最近一次登录失败的原因（`null` 表示无错误或仅凭据错误）。
  ///
  /// 用于区分「用户名或密码错误」与「网络 / 存储异常」，
  /// 避免所有失败都显示同一条误导性提示。
  final String? lastError;

  AuthState copyWith({
    bool? isLoggedIn,
    bool? isLoginModalVisible,
    bool? isChecking,
    String? lastError,
  }) {
    return AuthState(
      isLoggedIn: isLoggedIn ?? this.isLoggedIn,
      isLoginModalVisible: isLoginModalVisible ?? this.isLoginModalVisible,
      isChecking: isChecking ?? this.isChecking,
      lastError: lastError ?? this.lastError,
    );
  }
}

/// 认证 Provider。
///
/// 对应原 TS 版 `useAuthStore`。
final authProvider = NotifierProvider<AuthNotifier, AuthState>(AuthNotifier.new);

/// 认证控制器。
class AuthNotifier extends Notifier<AuthState> {
  /// 会话恢复的并发去重 Future。
  ///
  /// 对应原 TS 版 `authStore.ts:23` 的 `restorePromise`：
  /// 多个请求同时 401 时只触发一次自动登录。
  Future<void>? _restorePromise;

  @override
  AuthState build() {
    // 注册会话恢复回调：API 层遇到 401 时自动重登并重试一次。
    // 对应原 TS 版 `authStore.ts:133-136`。
    final api = ref.read(apiClientProvider);
    api.sessionRestorer = () async {
      await restoreSession();
      return state.isLoggedIn;
    };

    return const AuthState();
  }

  ApiClient get _api => ref.read(apiClientProvider);
  StorageService get _storage => ref.read(storageServiceProvider);

  void showLoginModal() => state = state.copyWith(isLoginModalVisible: true);

  void hideLoginModal() => state = state.copyWith(isLoginModalVisible: false);

  /// 检查登录状态。
  ///
  /// 对应原 TS 版 `checkLoginStatus()`（`authStore.ts:30-91`）。
  ///
  /// 流程：
  /// 1. 确保服务端配置已就绪（冷启动时网络栈可能未就绪，最多重试 3 次）；
  /// 2. 已有会话 Cookie → 直接视为已登录；
  /// 3. 免登录模式（`localstorage`）→ 无需账号密码，直接登录；
  /// 4. 其他模式 → 用已保存的凭据静默重连，失败才弹登录框。
  Future<void> checkLoginStatus() async {
    final settings = ref.read(settingsProvider);
    if (settings.apiBaseUrl.isEmpty) {
      state = state.copyWith(isLoggedIn: false, isLoginModalVisible: false);
      return;
    }

    state = state.copyWith(isChecking: true);

    try {
      final serverConfig = await _ensureServerConfig();
      if (serverConfig == null) {
        // 配置拉取失败（网络不通 / 地址错误 / 接口异常）。
        state = state.copyWith(isChecking: false);
        return;
      }

      if (await _api.hasSession()) {
        state = state.copyWith(
          isLoggedIn: true,
          isLoginModalVisible: false,
          isChecking: false,
        );
        return;
      }

      if (serverConfig.isLocalStorage) {
        // 免登录模式：直接匿名登录。
        try {
          final ok = await _api.login(null, null);
          state = state.copyWith(
            isLoggedIn: ok,
            isLoginModalVisible: !ok,
            isChecking: false,
          );
        } catch (_) {
          state = state.copyWith(
            isLoggedIn: false,
            isLoginModalVisible: true,
            isChecking: false,
          );
        }
        return;
      }

      // 需要账号密码：用保存的凭据自动重连。
      await restoreSession();
      state = state.copyWith(isChecking: false);
    } catch (error) {
      if (error is ApiException && error.isUnauthorized) {
        // 会话已过期：尝试自动重连，失败再弹登录框。
        await restoreSession();
      } else {
        state = state.copyWith(isLoggedIn: false);
      }
      state = state.copyWith(isChecking: false);
    }
  }

  /// 确保服务端配置已就绪。
  ///
  /// 对应原 TS 版 `checkLoginStatus()` 里的重试循环
  /// （`authStore.ts:41-57`）：最多 3 次，每次间隔 1 秒。
  Future<ServerConfig?> _ensureServerConfig() async {
    const maxAttempts = 3;
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      if (attempt > 0) {
        await Future<void>.delayed(const Duration(seconds: 1));
      }
      final config =
          await ref.read(serverConfigProvider.notifier).refresh();
      if (config != null) return config;
    }
    return null;
  }

  /// 用已保存的用户名 / 密码自动重连会话；失败才弹登录框。
  ///
  /// 对应原 TS 版 `restoreSession()`（`authStore.ts:92-121`）。
  Future<void> restoreSession() {
    final pending = _restorePromise;
    if (pending != null) return pending;

    final future = _doRestoreSession().whenComplete(() {
      _restorePromise = null;
    });
    _restorePromise = future;
    return future;
  }

  Future<void> _doRestoreSession() async {
    final credentials = await _storage.getLoginCredentials();
    if (credentials == null || credentials.username.isEmpty) {
      // 无可用凭据，需要用户手动登录。
      state = state.copyWith(isLoggedIn: false, isLoginModalVisible: true);
      return;
    }

    try {
      final ok = await _api.login(credentials.username, credentials.password);
      if (!ok) {
        throw const ApiException(ApiException.unauthorized);
      }
      state = state.copyWith(isLoggedIn: true, isLoginModalVisible: false);
      // Cookie 已变更：刷新图片代理头缓存，避免海报继续带旧 Cookie。
      ref.invalidate(imageProxyHeadersProvider);
    } catch (_) {
      // 自动登录失败，仍需用户手动输入。
      await _api.clearSession();
      state = state.copyWith(isLoggedIn: false, isLoginModalVisible: true);
      ref.invalidate(imageProxyHeadersProvider);
    }
  }

  /// 手动登录。
  ///
  /// 成功后保存凭据，供后续会话过期时静默重连。
  ///
  /// [username] 为 null 时表示免登录模式（服务端 `localstorage`），
  /// 此时不发送用户名字段，与原 TS 版 `api.login(undefined, password)`
  /// 的请求体保持一致。
  Future<bool> login({
    required String? username,
    required String password,
    bool saveCredentials = true,
  }) async {
    try {
      final ok = await _api.login(username, password);
      if (!ok) {
        // 服务端明确返回 ok:false —— 用户名或密码错误。
        state = state.copyWith(isLoggedIn: false, lastError: null);
        return false;
      }

      state = state.copyWith(isLoggedIn: true, isLoginModalVisible: false);
      // Cookie 已变更：刷新图片代理头缓存。
      ref.invalidate(imageProxyHeadersProvider);

      if (saveCredentials && username != null && username.isNotEmpty) {
        try {
          await _storage.saveLoginCredentials(
            LoginCredentials(username: username, password: password),
          );
        } catch (error) {
          // 凭据保存失败（如 macOS 沙箱缺少 Keychain 权限）不应让登录失败，
          // 只是下次无法静默重连。
          state = state.copyWith(lastError: '登录成功，但保存凭据失败：$error');
          return true;
        }
      }
      return true;
    } catch (error) {
      // 网络 / 解析 / 存储等异常，与「用户名或密码错误」区分开，
      // 否则用户会看到误导性的提示。
      state = state.copyWith(isLoggedIn: false, lastError: friendlyError(error));
      return false;
    }
  }

  /// 登出。
  ///
  /// 对应原 TS 版 `logout()`（`authStore.ts:122-129`）。
  Future<void> logout() async {    try {
      await _api.logout();
    } catch (_) {
      // 登出失败也要清理本地状态
    }
    state = state.copyWith(isLoggedIn: false, isLoginModalVisible: true);
    // 会话已清除：刷新图片代理头缓存。
    ref.invalidate(imageProxyHeadersProvider);
  }
}
