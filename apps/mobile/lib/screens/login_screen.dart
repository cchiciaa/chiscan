import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/auth_models.dart';
import '../models/user_profile.dart';
import '../providers/auth_provider.dart';
import '../services/token_service.dart';
import '../utils/ui_feedback.dart';
import '../validators/auth_validator.dart';
import '../widgets/adaptive_container.dart';

enum _AuthMode { login, register, token }

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _tokenController = TextEditingController();

  _AuthMode _mode = _AuthMode.login;
  Duration _selectedTtl = const Duration(minutes: 15);
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  void _switchMode(_AuthMode nextMode) {
    if (_isSubmitting || _mode == nextMode) return;
    setState(() {
      _mode = nextMode;
      _errorMessage = null;
      _formKey.currentState?.reset();
    });
  }

  void _fillDemoAccount() {
    setState(() {
      _emailController.text = 'nadia@chiscan.app';
      _passwordController.text = 'ChiScan123';
      _errorMessage = null;
    });
  }

  void _generateDemoToken() {
    final token = TokenService().issueAccessToken(
      user: AuthUser(
        id: UserProfile.defaultUserId,
        name: UserProfile.defaultProfile.name,
        email: UserProfile.defaultProfile.email,
      ),
      ttl: _selectedTtl,
    );
    setState(() {
      _tokenController.text = token;
      _errorMessage = null;
    });
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      final notifier = ref.read(authProvider.notifier);
      final ok = switch (_mode) {
        _AuthMode.login => await notifier.login(
            email: _emailController.text,
            password: _passwordController.text,
            tokenTtl: _selectedTtl,
          ),
        _AuthMode.register => await notifier.register(
            name: _nameController.text,
            email: _emailController.text,
            password: _passwordController.text,
            tokenTtl: _selectedTtl,
          ),
        _AuthMode.token => await notifier.loginWithToken(
            accessToken: _tokenController.text,
          ),
      };
      if (ok && mounted) {
        final successMessage = switch (_mode) {
          _AuthMode.login => 'Berhasil masuk ke akun.',
          _AuthMode.register => 'Akun berhasil dibuat dan masuk otomatis.',
          _AuthMode.token => 'Berhasil masuk menggunakan token sesi.',
        };
        UiFeedback.showSuccess(context, successMessage);
      }
    } on AuthException catch (error) {
      if (mounted) {
        setState(() => _errorMessage = error.message);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _errorMessage =
              'Terjadi kesalahan saat memproses autentikasi. Coba lagi.';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isRegister = _mode == _AuthMode.register;
    final isTokenMode = _mode == _AuthMode.token;
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: SafeArea(
        child: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          behavior: HitTestBehavior.opaque,
          child: AdaptiveContainer(
            maxWidth: 480,
            child: Form(
              key: _formKey,
              child: ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 12),
                      Center(
                        child: CircleAvatar(
                          radius: 32,
                          backgroundColor: colorScheme.primaryContainer,
                          child: Icon(
                            Icons.verified_user_outlined,
                            size: 32,
                            color: colorScheme.onPrimaryContainer,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'ChiScan',
                        textAlign: TextAlign.center,
                        style: Theme.of(context)
                            .textTheme
                            .headlineMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Smart Split Bill dengan sesi terproteksi token',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey.shade700),
                      ),
                      const SizedBox(height: 22),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        alignment: WrapAlignment.center,
                        children: [
                          ChoiceChip(
                            key: const Key('auth-mode-login'),
                            label: const Text('Masuk'),
                            selected: _mode == _AuthMode.login,
                            onSelected: (_) => _switchMode(_AuthMode.login),
                          ),
                          ChoiceChip(
                            key: const Key('auth-mode-register'),
                            label: const Text('Daftar Akun'),
                            selected: isRegister,
                            onSelected: (_) => _switchMode(_AuthMode.register),
                          ),
                          ChoiceChip(
                            key: const Key('auth-mode-token'),
                            label: const Text('Masuk Token'),
                            selected: isTokenMode,
                            onSelected: (_) => _switchMode(_AuthMode.token),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      if (isTokenMode) ...[
                        TextFormField(
                          key: const Key('auth-token-field'),
                          controller: _tokenController,
                          minLines: 2,
                          maxLines: 3,
                          scrollPadding: const EdgeInsets.only(bottom: 140),
                          textInputAction: TextInputAction.done,
                          onFieldSubmitted: (_) => _submit(),
                          decoration: const InputDecoration(
                            labelText: 'Token Akses (JWT / HS256)',
                            hintText:
                                'Tempelkan token atau buat token demo di bawah',
                            prefixIcon: Icon(Icons.vpn_key_outlined),
                            border: OutlineInputBorder(),
                          ),
                          validator: validateAccessTokenInput,
                        ),
                        const SizedBox(height: 12),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: ActionChip(
                            key: const Key('generate-demo-token-chip'),
                            avatar: const Icon(Icons.auto_fix_high, size: 18),
                            label: const Text('Buat Token Demo'),
                            onPressed:
                                _isSubmitting ? null : _generateDemoToken,
                          ),
                        ),
                      ] else ...[
                        if (isRegister) ...[
                          TextFormField(
                            key: const Key('auth-name-field'),
                            controller: _nameController,
                            scrollPadding: const EdgeInsets.only(bottom: 140),
                            textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(
                              labelText: 'Nama Lengkap',
                              hintText: 'Misal: Nadia Pratama',
                              prefixIcon: Icon(Icons.person_outline),
                              border: OutlineInputBorder(),
                            ),
                            validator: validateAuthName,
                          ),
                          const SizedBox(height: 14),
                        ],
                        TextFormField(
                          key: const Key('auth-email-field'),
                          controller: _emailController,
                          keyboardType: TextInputType.emailAddress,
                          scrollPadding: const EdgeInsets.only(bottom: 140),
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'Alamat Email',
                            hintText: 'Misal: nadia@chiscan.app',
                            prefixIcon: Icon(Icons.email_outlined),
                            border: OutlineInputBorder(),
                          ),
                          validator: validateAuthEmail,
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          key: const Key('auth-password-field'),
                          controller: _passwordController,
                          obscureText: _obscurePassword,
                          scrollPadding: const EdgeInsets.only(bottom: 140),
                          textInputAction: isRegister
                              ? TextInputAction.next
                              : TextInputAction.done,
                          onFieldSubmitted:
                              isRegister ? null : (_) => _submit(),
                          decoration: InputDecoration(
                            labelText: 'Kata Sandi',
                            helperText: isRegister
                                ? 'Minimal 8 karakter, kombinasi huruf dan angka'
                                : null,
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              tooltip: _obscurePassword
                                  ? 'Tampilkan kata sandi'
                                  : 'Sembunyikan kata sandi',
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                              onPressed: () => setState(
                                () => _obscurePassword = !_obscurePassword,
                              ),
                            ),
                            border: const OutlineInputBorder(),
                          ),
                          validator: isRegister
                              ? validateRegisterPassword
                              : validateLoginPassword,
                        ),
                        if (isRegister) ...[
                          const SizedBox(height: 14),
                          TextFormField(
                            key: const Key('auth-confirm-password-field'),
                            controller: _confirmPasswordController,
                            obscureText: _obscureConfirmPassword,
                            scrollPadding: const EdgeInsets.only(bottom: 140),
                            textInputAction: TextInputAction.done,
                            onFieldSubmitted: (_) => _submit(),
                            decoration: InputDecoration(
                              labelText: 'Konfirmasi Kata Sandi',
                              prefixIcon: const Icon(Icons.lock_reset_outlined),
                              suffixIcon: IconButton(
                                tooltip: _obscureConfirmPassword
                                    ? 'Tampilkan konfirmasi kata sandi'
                                    : 'Sembunyikan konfirmasi kata sandi',
                                icon: Icon(
                                  _obscureConfirmPassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                                onPressed: () => setState(
                                  () => _obscureConfirmPassword =
                                      !_obscureConfirmPassword,
                                ),
                              ),
                              border: const OutlineInputBorder(),
                            ),
                            validator: (value) => validateConfirmPassword(
                              value,
                              _passwordController.text,
                            ),
                          ),
                        ],
                        if (!isRegister) ...[
                          const SizedBox(height: 12),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: ActionChip(
                              key: const Key('demo-account-chip'),
                              avatar: const Icon(Icons.key_outlined, size: 18),
                              label: const Text(
                                'Isi Akun Demo: nadia@chiscan.app',
                              ),
                              onPressed:
                                  _isSubmitting ? null : _fillDemoAccount,
                            ),
                          ),
                        ],
                      ],
                      if (_errorMessage != null) ...[
                        const SizedBox(height: 14),
                        Container(
                          key: const Key('auth-error-banner'),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: colorScheme.errorContainer,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.error_outline,
                                  color: colorScheme.error, size: 20),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _errorMessage!,
                                  style: TextStyle(
                                    color: colorScheme.onErrorContainer,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Text(
                        'Masa berlaku token akses:',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          ChoiceChip(
                            key: const Key('ttl-1m'),
                            label: const Text('1 Menit'),
                            selected:
                                _selectedTtl == const Duration(minutes: 1),
                            onSelected: _isSubmitting
                                ? null
                                : (_) => setState(() =>
                                    _selectedTtl = const Duration(minutes: 1)),
                          ),
                          ChoiceChip(
                            key: const Key('ttl-15m'),
                            label: const Text('15 Menit'),
                            selected:
                                _selectedTtl == const Duration(minutes: 15),
                            onSelected: _isSubmitting
                                ? null
                                : (_) => setState(() =>
                                    _selectedTtl = const Duration(minutes: 15)),
                          ),
                          ChoiceChip(
                            key: const Key('ttl-24h'),
                            label: const Text('24 Jam'),
                            selected: _selectedTtl == const Duration(hours: 24),
                            onSelected: _isSubmitting
                                ? null
                                : (_) => setState(() =>
                                    _selectedTtl = const Duration(hours: 24)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      Semantics(
                        button: true,
                        label: switch (_mode) {
                          _AuthMode.login => 'Masuk ke aplikasi ChiScan',
                          _AuthMode.register => 'Daftar akun ChiScan baru',
                          _AuthMode.token =>
                            'Masuk ke aplikasi ChiScan menggunakan token',
                        },
                        child: SizedBox(
                          height: 48,
                          child: FilledButton(
                            key: const Key('auth-submit-button'),
                            onPressed: _isSubmitting ? null : _submit,
                            child: _isSubmitting
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(
                                    switch (_mode) {
                                      _AuthMode.login => 'Masuk',
                                      _AuthMode.register => 'Daftar & Masuk',
                                      _AuthMode.token => 'Masuk dengan Token',
                                    },
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
