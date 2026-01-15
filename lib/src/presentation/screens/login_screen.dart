import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../theme/theme.dart';
import '../widgets/common.dart';
import 'register_screen.dart';

/// Login screen:
/// - Validates input locally before hitting auth service
/// - Performs async login via injected authServiceProvider
/// - Shows loading state and prevents duplicate submissions
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  // Controllers live in State because they must be disposed with the widget lifecycle.
  late TextEditingController _emailController;
  late TextEditingController _passwordController;

  // Simple UI state for disabling inputs and showing progress indicator.
  bool _isLoading = false;

  // Local UI flag for password visibility.
  bool _obscurePassword = true;

  @override
  void initState() {
    super.initState();
    // Controllers are created once per screen instance.
    _emailController = TextEditingController();
    _passwordController = TextEditingController();
  }

  @override
  void dispose() {
    // Always dispose controllers to avoid memory leaks and "used after disposed" issues.
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  /// Login flow:
  /// 1) Read and validate input
  /// 2) Flip loading flag
  /// 3) Call auth service
  /// 4) Show result message (guarded by mounted)
  Future<void> _login() async {
    // Trim email to prevent accidental whitespace errors.
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    // Fail fast: avoid network calls if input is obviously invalid.
    if (!isValidEmail(email)) {
      showError(context, 'Введите корректный email');
      return;
    }

    if (!isValidPassword(password)) {
      showError(context, 'Пароль должен быть минимум 8 символов');
      return;
    }

    // UI lock: disables fields and button while request is in progress.
    setState(() => _isLoading = true);

    try {
      // Side-effect service is injected via provider; UI stays unaware of implementation details.
      final authService = ref.read(authServiceProvider);

      // Await the login call; do not touch UI after this line without mounted check.
      await authService.login(email, password);

      if (!mounted) return;
      showSuccess(context, 'Добро пожаловать!');
    } catch (e) {
      if (!mounted) return;
      // Keep the error user-facing; consider mapping exceptions to friendly messages in the service layer.
      showError(context, e.toString());
    } finally {
      // Guard setState: widget may be disposed while request is running.
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Background layers sit outside the scrollable content to keep layout stable.
          Image.asset(
            'assets/images/bg_gradient.jpg',
            fit: BoxFit.fill,
          ),

          Image.asset(
            'assets/images/bg_pattern.jpg',
            width: 40,
            fit: BoxFit.fill,
          ),

          // LayoutBuilder + SingleChildScrollView:
          // - centers content on tall screens
          // - allows scrolling on small screens / when keyboard is open
          LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Center(
                        child: Image.asset(
                          'assets/images/tittle.png',
                          height: 42,
                          fit: BoxFit.contain,
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Email field.
                      SizedBox(
                        width: 320,
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: AppColors.border,
                              width: 1.5,
                            ),
                          ),
                          child: TextField(
                            controller: _emailController,
                            // Disable edits during request to prevent inconsistent input state.
                            enabled: !_isLoading,
                            style: TextStyle(
                              color: AppColors.surface,
                              fontSize: 14,
                            ),
                            cursorColor: AppColors.primary,
                            keyboardType: TextInputType.emailAddress,
                            decoration: const InputDecoration(
                              filled: true,
                              fillColor: Color(0x957B8D),
                              labelText: 'Email',
                              border: InputBorder.none,
                              contentPadding: EdgeInsets.symmetric(
                                vertical: 14,
                                horizontal: 12,
                              ),
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 16),

                      // Password field with visibility toggle.
                      SizedBox(
                        width: 320,
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: AppColors.border,
                              width: 1.5,
                            ),
                          ),
                          child: TextField(
                            controller: _passwordController,
                            enabled: !_isLoading,
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 14,
                            ),
                            cursorColor: AppColors.primary,
                            obscureText: _obscurePassword,
                            decoration: InputDecoration(
                              filled: true,
                              fillColor: const Color(0x957B8D),
                              labelText: 'Пароль',
                              labelStyle: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 13,
                              ),
                              prefixIcon: Icon(
                                Icons.lock_outline,
                                color: AppColors.textSecondary,
                              ),
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                  color: AppColors.textSecondary,
                                ),
                                onPressed: () {
                                  // Pure UI toggle; no provider/state side-effects needed.
                                  setState(() => _obscurePassword = !_obscurePassword);
                                },
                              ),
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(
                                vertical: 14,
                                horizontal: 12,
                              ),
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 28),

                      // Login button: uses InkWell to preserve splash/feedback on custom gradient background.
                      SizedBox(
                        width: 320,
                        child: Container(
                          height: 48,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                AppColors.primary,
                                AppColors.primary.withOpacity(0.8),
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              // Null onTap disables touch feedback and prevents duplicate requests.
                              onTap: _isLoading ? null : _login,
                              borderRadius: BorderRadius.circular(10),
                              child: Center(
                                // Loading indicator replaces text to avoid layout jump (same center alignment).
                                child: _isLoading
                                    ? SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      AppColors.textPrimary,
                                    ),
                                  ),
                                )
                                    : Text(
                                  'Вход',
                                  style: TextStyle(
                                    color: AppColors.textPrimary,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 20),

                      // Registration link.
                      Center(
                        child: Wrap(
                          alignment: WrapAlignment.center,
                          children: [
                            Text(
                              'Нет аккаунта? ',
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 14,
                              ),
                            ),
                            TextButton(
                              // Simple navigation; no need for provider side-effects here.
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const RegisterScreen(),
                                ),
                              ),
                              child: Text(
                                'Зарегистрируйтесь',
                                style: TextStyle(
                                  color: AppColors.primary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          )
        ],
      ),
    );
  }
}
