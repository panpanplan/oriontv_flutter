import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_modal.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/styled_button.dart';
import '../../data/providers/data_providers.dart';
import '../home/home_provider.dart';
import '../tv/app_dialog.dart';
import 'auth_provider.dart';

/// 登录弹窗。
///
/// 对应原 TS 版 `components/LoginModal.tsx`（233 行）。
///
/// 与原版一致：设置页不显示登录弹窗（此时用户需要先改服务器地址）。
class LoginModal extends ConsumerStatefulWidget {
  const LoginModal({super.key});

  @override
  ConsumerState<LoginModal> createState() => _LoginModalState();
}

class _LoginModalState extends ConsumerState<LoginModal> {
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final FocusNode _usernameFocus = FocusNode();
  final FocusNode _passwordFocus = FocusNode();

  bool _loading = false;

  @override
  void initState() {
    super.initState();
    // 弹窗打开时载入已保存的凭据。
    ref.listenManual<AuthState>(authProvider, (prev, next) {
      final wasVisible = prev?.isLoginModalVisible ?? false;
      if (next.isLoginModalVisible && !wasVisible) {
        _onOpened();
      }
    });
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    _usernameFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  /// 弹窗打开：载入凭据并聚焦输入框。
  Future<void> _onOpened() async {
    final credentials =
        await ref.read(storageServiceProvider).getLoginCredentials();
    if (!mounted) return;

    if (credentials != null) {
      _usernameController.text = credentials.username;
      _passwordController.text = credentials.password;
    }

    // 延迟聚焦，确保弹窗已完成渲染。
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;

    if (_isLocalStorageMode) {
      _passwordFocus.requestFocus();
    } else {
      _usernameFocus.requestFocus();
    }
  }

  /// 服务端是否为免登录模式。
  bool get _isLocalStorageMode =>
      ref.read(serverConfigProvider)?.isLocalStorage ?? false;

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final currentRoute = ref.watch(currentRouteProvider);

    // 设置页不显示登录弹窗。
    final visible =
        auth.isLoginModalVisible && currentRoute != AppRouter.settings;

    final showUsername = !_isLocalStorageMode;

    return AppModal(
      visible: visible,
      scrimColor: const Color(0x99000000),
      onClose: () => ref.read(authProvider.notifier).hideLoginModal(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            '需要登录',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: AppColors.darkText,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            '服务器需要验证您的身份',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 20),
          if (showUsername) ...[
            _LoginInput(
              controller: _usernameController,
              focusNode: _usernameFocus,
              placeholder: '请输入用户名',
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => _passwordFocus.requestFocus(),
            ),
            const SizedBox(height: 20),
          ],
          _LoginInput(
            controller: _passwordController,
            focusNode: _passwordFocus,
            placeholder: '请输入密码',
            obscure: true,
            textInputAction: TextInputAction.go,
            onSubmitted: (_) => _handleLogin(),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: StyledButton(
              variant: StyledButtonVariant.primary,
              onPressed: _loading ? null : _handleLogin,
              style: const BoxConstraints(minHeight: 50),
              child: _loading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text(
                      '登录',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  /// 提交登录。
  Future<void> _handleLogin() async {
    final isLocalStorage = _isLocalStorageMode;
    final username = _usernameController.text;
    final password = _passwordController.text;

    if (password.isEmpty || (!isLocalStorage && username.isEmpty)) {
      AppToast.show('请输入用户名和密码', isError: true);
      return;
    }

    setState(() => _loading = true);
    try {
      final ok = await ref.read(authProvider.notifier).login(
            username: isLocalStorage ? null : username,
            password: password,
          );

      if (!ok) {
        // 区分「凭据错误」与「其他异常」：只有服务端返回 ok:false 时
        // 才是真正的用户名 / 密码错误，其他情况要展示真实原因。
        final error = ref.read(authProvider).lastError;
        if (error == null) {
          AppToast.show('登录失败', title: '用户名或密码错误', isError: true);
        } else {
          AppToast.show('登录失败', title: error, isError: true);
        }
        return;
      }

      await ref.read(authProvider.notifier).checkLoginStatus();
      await ref.read(homeProvider.notifier).refreshPlayRecords();

      if (!mounted) return;
      // 登录成功但凭据保存失败时给出提醒（不影响本次登录）。
      final warn = ref.read(authProvider).lastError;
      if (warn != null) {
        AppToast.show('登录成功', title: warn, isError: true);
      } else {
        AppToast.show('登录成功');
      }
      ref.read(authProvider.notifier).hideLoginModal();

      await _showDisclaimer();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// 登录成功后的免责声明。
  Future<void> _showDisclaimer() async {
    await showAppDialog<void>(
      context,
      builder: (context) => AppDialog(
        title: const Text('免责声明'),
        content: const Text(
          '本应用仅提供影视信息搜索服务，所有内容均来自第三方网站。'
          '本站不存储任何视频资源，不对任何内容的准确性、合法性、完整性负责。',
        ),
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

/// 登录输入框。
class _LoginInput extends StatelessWidget {
  const _LoginInput({
    required this.controller,
    required this.focusNode,
    required this.placeholder,
    required this.textInputAction,
    required this.onSubmitted,
    this.obscure = false,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String placeholder;
  final TextInputAction textInputAction;
  final ValueChanged<String> onSubmitted;
  final bool obscure;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 50,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: const Color(0xFF333333),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF555555)),
      ),
      alignment: Alignment.center,
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        obscureText: obscure,
        textInputAction: textInputAction,
        autocorrect: false,
        enableSuggestions: false,
        onSubmitted: onSubmitted,
        style: const TextStyle(color: Colors.white, fontSize: 16),
        decoration: InputDecoration(
          isDense: true,
          border: InputBorder.none,
          hintText: placeholder,
          hintStyle: const TextStyle(color: Color(0xFF888888)),
        ),
      ),
    );
  }
}
