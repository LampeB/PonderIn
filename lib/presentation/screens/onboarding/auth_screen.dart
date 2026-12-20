import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../providers/auth/auth_provider.dart';
import '../../providers/lists/vocabulary_provider.dart';
import '../../providers/profile/local_profile_provider.dart';
import '../../../core/errors/failure.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/v3_colors.dart';
import '../../../core/widget_keys.dart';
import '../../../domain/entities/app_user.dart';
import '../../widgets/v3_pond.dart';
import '../../widgets/scroll_affordance.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key, this.initialMode = 'signin'});
  final String initialMode;

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  late bool _isSignIn;
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _obscure = true;
  bool _submitting = false;
  String? _errorMsg;
  String? _confirmationEmail;

  @override
  void initState() {
    super.initState();
    _isSignIn = widget.initialMode != 'signup';
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _usernameCtrl.dispose();
    super.dispose();
  }

  Future<void> _showForgotPassword() async {
    var email = _emailCtrl.text.trim();
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        child: SizedBox(
          width: 440,
          child: ScrollAffordance(
            hint: 'v3.scroll_hint'.tr(),
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'auth.reset_dialog_title'.tr(),
                  style: Theme.of(ctx).textTheme.headlineSmall,
                ),
                const SizedBox(height: 16),
                Text('auth.reset_dialog_body'.tr()),
                const SizedBox(height: 16),
                TextFormField(
                  key: const ValueKey(WidgetKeys.authResetEmail),
                  initialValue: email,
                  onChanged: (value) => email = value,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(
                    labelText: 'auth.field_email'.tr(),
                    prefixIcon: const Icon(Icons.email_outlined),
                  ),
                  autofocus: true,
                ),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: Text('common.cancel'.tr()),
                      ),
                      TextButton(
                        key: const ValueKey(WidgetKeys.authResetSend),
                        onPressed: () async {
                          final address = email.trim();
                          Navigator.pop(ctx);
                          final result = await ref
                              .read(authStateProvider.notifier)
                              .sendPasswordReset(address);
                          if (!mounted) return;
                          final failureKey = switch (result.exceptionOrNull) {
                            NetworkException() => 'auth.error_network',
                            AuthException(
                              reason: AuthFailureReason.rateLimited,
                            ) =>
                              'auth.error_rate_limited',
                            _ => 'auth.reset_snackbar_error',
                          };
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                result.isSuccess
                                    ? 'auth.reset_snackbar_success'.tr()
                                    : failureKey.tr(),
                                key: ValueKey(
                                  result.isSuccess
                                      ? WidgetKeys.authResetSuccess
                                      : WidgetKeys.authResetError,
                                ),
                              ),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        },
                        child: Text(
                          'auth.reset_send'.tr(),
                          style: AppTextStyles.fig(14, FontWeight.w600)
                              .copyWith(
                                color:
                                    Theme.of(ctx).brightness == Brightness.dark
                                    ? AppColors.tealDark
                                    : AppColors.tealButton,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (_submitting || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _errorMsg = null;
      _confirmationEmail = null;
      _submitting = true;
    });
    try {
      final notifier = ref.read(authStateProvider.notifier);
      final email = _emailCtrl.text.trim();
      final password = _passwordCtrl.text;
      final AppUser? user;
      final AppException? error;
      if (_isSignIn) {
        final result = await notifier.signIn(email, password);
        user = result.valueOrNull;
        error = result.exceptionOrNull;
      } else {
        final result = await notifier.signUp(
          email,
          password,
          _usernameCtrl.text.trim(),
        );
        if (!mounted) return;
        final outcome = result.valueOrNull;
        if (outcome?.requiresEmailConfirmation == true) {
          FocusScope.of(context).unfocus();
          setState(() => _confirmationEmail = email);
          return;
        }
        user = outcome?.user;
        error = result.exceptionOrNull;
      }
      if (!mounted) return;
      if (user != null) {
        final identity = ref.read(authSessionIdentityProvider);
        final session = identity.token;
        if (!identity.matches(session, user.id)) return;
        // The splash route normally performs the remote pull then starter
        // seeding. A direct successful auth previously skipped that bootstrap
        // and could open a fresh device on an empty local database.
        var prepared = true;
        try {
          // The starter lists belong to the local profile: seeding before it
          // is read would succeed with nothing to seed (OFF-09).
          await ref.read(localProfileProvider.future);
          if (!mounted) return;
          await ref
              .read(seedStarterListsProvider.future)
              .timeout(const Duration(seconds: 20));
        } on TimeoutException {
          // OFF-08, as on the splash: a preparation still running after 20 s
          // opens home with the lists already on the device.
        } catch (_) {
          // Authentication succeeded; the preparation did not. The splash
          // shows its message and « Réessayer » (OFF-09, V1-24) rather than
          // opening home without the starter lists.
          prepared = false;
        }
        if (!mounted || !identity.matches(session, user.id)) return;
        TextInput.finishAutofillContext(shouldSave: true);
        context.go(prepared ? '/home' : '/splash');
      } else {
        final key = switch (error) {
          NetworkException() => 'auth.error_network',
          AuthException(reason: AuthFailureReason.invalidCredentials) =>
            'auth.error_credentials',
          AuthException(reason: AuthFailureReason.usernameTaken) =>
            'auth.error_username_taken',
          AuthException(reason: AuthFailureReason.emailTaken) =>
            'auth.error_email_taken',
          AuthException(reason: AuthFailureReason.emailNotConfirmed) =>
            'auth.error_email_not_confirmed',
          AuthException(reason: AuthFailureReason.rateLimited) =>
            'auth.error_rate_limited',
          _ => 'auth.error_generic',
        };
        setState(() => _errorMsg = key.tr());
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = ref.watch(authStateProvider).isLoading || _submitting;
    final baseTheme = Theme.of(context);
    final dark = baseTheme.brightness == Brightness.dark;
    final background = dark ? V3Colors.app : V3Colors.paper;
    final foreground = dark ? V3Colors.light : V3Colors.ink;
    final muted = dark ? V3Colors.light70 : V3Colors.ink60;
    final field = dark ? V3Colors.block : V3Colors.paper3;
    final fieldRule = dark ? V3Colors.ruleDark : V3Colors.edgeWarm2;
    final accent = dark ? V3Colors.amber : V3Colors.terra;
    final fieldTheme = baseTheme.copyWith(
      textTheme: baseTheme.textTheme.copyWith(
        bodyLarge: AppTextStyles.fig(16, FontWeight.w500, color: foreground),
        bodyMedium: AppTextStyles.fig(15, FontWeight.w400, color: foreground),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: field,
        labelStyle: AppTextStyles.fig(14, FontWeight.w400, color: muted),
        prefixIconColor: muted,
        suffixIconColor: muted,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 18,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: BorderSide(color: fieldRule),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: BorderSide(color: fieldRule),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: V3Colors.amber, width: 1.5),
        ),
      ),
    );

    return Scaffold(
      backgroundColor: background,
      body: Stack(
        children: [
          const Positioned.fill(child: V3Pond(animate: false)),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              child: Theme(
                data: fieldTheme,
                child: Form(
                  key: _formKey,
                  child: AutofillGroup(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            IconButton(
                              tooltip: 'common.back'.tr(),
                              onPressed: () => context.go('/welcome'),
                              icon: Icon(
                                Icons.arrow_back_rounded,
                                color: foreground,
                              ),
                            ),
                            const SizedBox(width: 13),
                            Text(
                              _isSignIn
                                  ? 'v3.signin_label'.tr()
                                  : 'v3.signup_label'.tr(),
                              style: AppTextStyles.mono(
                                12,
                                FontWeight.w400,
                                letterSpacing: 1.1,
                                color: muted,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 34),
                        Text(
                          _isSignIn
                              ? 'auth.title_signin'.tr()
                              : 'auth.title_signup'.tr(),
                          style: AppTextStyles.serif(
                            34,
                            FontWeight.w400,
                            color: foreground,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _isSignIn
                              ? 'auth.subtitle_signin'.tr()
                              : 'auth.subtitle_signup'.tr(),
                          style: AppTextStyles.fig(
                            14,
                            FontWeight.w400,
                          ).copyWith(color: muted),
                        ),
                        const SizedBox(height: 32),
                        // ── Username (sign-up only) ──────────────────────────────
                        if (!_isSignIn) ...[
                          TextFormField(
                            key: const Key('username_field'),
                            controller: _usernameCtrl,
                            decoration: InputDecoration(
                              labelText: 'auth.field_username'.tr(),
                              prefixIcon: const Icon(Icons.alternate_email),
                            ),
                            autofillHints: const [AutofillHints.username],
                            validator: (v) => (v?.length ?? 0) < 3
                                ? 'auth.validator_username_short'.tr()
                                : null,
                            textInputAction: TextInputAction.next,
                          ),
                          const SizedBox(height: 16),
                        ],
                        // ── Email ────────────────────────────────────────────────
                        TextFormField(
                          key: const Key('email_field'),
                          controller: _emailCtrl,
                          decoration: InputDecoration(
                            labelText: 'auth.field_email'.tr(),
                            prefixIcon: const Icon(Icons.email_outlined),
                          ),
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.email],
                          validator: (v) => (v?.contains('@') ?? false)
                              ? null
                              : 'auth.validator_email_invalid'.tr(),
                          textInputAction: TextInputAction.next,
                        ),
                        const SizedBox(height: 16),
                        // ── Password ─────────────────────────────────────────────
                        TextFormField(
                          key: const Key('password_field'),
                          controller: _passwordCtrl,
                          decoration: InputDecoration(
                            labelText: 'auth.field_password'.tr(),
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              tooltip: _obscure
                                  ? 'v3.show_password'.tr()
                                  : 'v3.hide_password'.tr(),
                              icon: Icon(
                                _obscure
                                    ? Icons.visibility_off
                                    : Icons.visibility,
                              ),
                              onPressed: () =>
                                  setState(() => _obscure = !_obscure),
                            ),
                          ),
                          obscureText: _obscure,
                          autofillHints: _isSignIn
                              ? const [AutofillHints.password]
                              : const [AutofillHints.newPassword],
                          validator: (v) => (v?.length ?? 0) >= 6
                              ? null
                              : 'auth.validator_password_short'.tr(),
                        ),
                        // ── Forgot password (sign-in only) ───────────────────────
                        if (_isSignIn) ...[
                          const SizedBox(height: 4),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              key: const ValueKey(
                                WidgetKeys.authForgotPassword,
                              ),
                              onPressed: () => _showForgotPassword(),
                              style: TextButton.styleFrom(
                                padding: EdgeInsets.zero,
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: Text(
                                'auth.forgot_password'.tr(),
                                style: AppTextStyles.fig(
                                  13,
                                  FontWeight.w500,
                                ).copyWith(color: accent),
                              ),
                            ),
                          ),
                        ],
                        // ── Error message ─────────────────────────────────────────
                        if (_errorMsg != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            _errorMsg!,
                            style: AppTextStyles.fig(13, FontWeight.w500)
                                .copyWith(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                          ),
                        ],
                        if (_confirmationEmail case final email?) ...[
                          const SizedBox(height: 12),
                          Semantics(
                            liveRegion: true,
                            child: Text(
                              'auth.signup_confirmation_pending'.tr(
                                args: [email],
                              ),
                              key: const ValueKey(
                                WidgetKeys.authSignupConfirmation,
                              ),
                              style: AppTextStyles.fig(
                                15,
                                FontWeight.w500,
                                color: foreground,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 28),
                        // ── Submit ────────────────────────────────────────────────
                        FilledButton(
                          key: const Key('auth_submit_button'),
                          onPressed: isLoading ? null : _submit,
                          style: FilledButton.styleFrom(
                            backgroundColor: V3Colors.terra,
                            foregroundColor: V3Colors.paper,
                            disabledBackgroundColor: V3Colors.terra.withValues(
                              alpha: 0.55,
                            ),
                            minimumSize: const Size.fromHeight(56),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(13),
                            ),
                          ),
                          child: isLoading
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : Text(
                                  _isSignIn
                                      ? 'auth.button_signin'.tr()
                                      : 'auth.button_signup'.tr(),
                                  style: AppTextStyles.fig(
                                    15,
                                    FontWeight.w700,
                                  ).copyWith(color: V3Colors.paper),
                                ),
                        ),
                        const SizedBox(height: 14),
                        // ── Toggle mode ───────────────────────────────────────────
                        Center(
                          child: TextButton(
                            onPressed: isLoading
                                ? null
                                : () => setState(() {
                                    _isSignIn = !_isSignIn;
                                    _confirmationEmail = null;
                                    _errorMsg = null;
                                  }),
                            child: Text(
                              _isSignIn
                                  ? 'auth.toggle_to_signup'.tr()
                                  : 'auth.toggle_to_signin'.tr(),
                              style: AppTextStyles.fig(
                                13,
                                FontWeight.w500,
                              ).copyWith(color: accent),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
