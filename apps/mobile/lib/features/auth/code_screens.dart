import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pinus_mobile/app/request_runner.dart';
import 'package:pinus_mobile/app/widgets.dart';
import 'package:pinus_mobile/core/auth/auth_controller.dart';
import 'package:pinus_mobile/features/auth/application/code_request_controller.dart';
import 'package:pinus_mobile/features/auth/auth_form.dart';
import 'package:pinus_mobile/features/auth/data/email_auth_api.dart';
import 'package:pinus_mobile/features/auth/domain/code_request.dart';

/// Finishes a registration with the emailed code.
class VerifyEmailScreen extends _CodeScreen {
  const VerifyEmailScreen({super.key}) : super(CodePurpose.verify);
}

/// Sets a new password with the emailed code.
class ResetPasswordScreen extends _CodeScreen {
  const ResetPasswordScreen({super.key}) : super(CodePurpose.reset);
}

class _CodeScreen extends ConsumerStatefulWidget {
  const _CodeScreen(this.purpose, {super.key});
  final CodePurpose purpose;

  @override
  ConsumerState<_CodeScreen> createState() => _CodeScreenState();
}

class _CodeScreenState extends ConsumerState<_CodeScreen> with RequestRunner {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();
  final _password = TextEditingController();

  bool get _resetting => widget.purpose == CodePurpose.reset;

  @override
  void dispose() {
    for (final field in [_code, _password]) {
      field.dispose();
    }
    super.dispose();
  }

  void _submit(CodeRequest request) {
    final code = _code.text.replaceAll(RegExp(r'\s'), '');
    final api = ref.read(emailAuthApiProvider);
    final pending = ref.read(codeRequestProvider.notifier);
    final session = ref.read(authenticationControllerProvider.notifier);
    run(() async {
      if (_resetting) {
        await api.resetPassword(request, code, _password.text);
        if (!mounted) return;
        TextInput.finishAutofillContext();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Password changed. Sign in with the new one.'),
          ),
        );
        context.go('/sign-in');
        await pending.finish();
        return;
      }
      final pair = await api.verify(request, code);
      // The router leaves this screen as soon as the session exists.
      await session.authenticate(pair);
      await pending.finish();
    });
  }

  Future<void> _leave() async {
    final stop = await confirm(
      context,
      _resetting
          ? 'Stop resetting your password?'
          : 'Stop creating this account?',
      message: 'The code will no longer work.',
      action: 'Stop',
    );
    if (!stop || !mounted) return;
    await ref.read(codeRequestProvider.notifier).finish();
    if (mounted) context.go('/');
  }

  @override
  Widget build(BuildContext context) {
    final request = ref.watch(codeRequestProvider).value;
    if (request == null) return const Scaffold();
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && !busy) _leave();
      },
      child: AuthForm(
        formKey: _form,
        title: _resetting ? 'Choose a new password' : 'Check your email',
        description: _resetting
            ? 'If you have an account, we sent a code to ${request.email}.'
            : 'Enter the code we sent to ${request.email}.',
        fields: [
          AuthField(
            controller: _code,
            label: 'Code',
            enabled: !busy,
            centered: true,
            capitalization: TextCapitalization.characters,
            autofillHint: AutofillHints.oneTimeCode,
            validator: (value) => (value ?? '').trim().isEmpty
                ? 'Enter the code from the email.'
                : null,
            onDone: _resetting
                ? null
                : () => submitForm(_form, () => _submit(request)),
          ),
          if (_resetting)
            PasswordField(
              controller: _password,
              enabled: !busy,
              isNew: true,
              label: 'New password',
              onDone: () => submitForm(_form, () => _submit(request)),
            ),
        ],
        hint: _resetting ? const PasswordHint() : null,
        action: _resetting ? 'Change password' : 'Continue',
        watch: [_code, _password],
        ready: () =>
            _code.text.trim().isNotEmpty &&
            (!_resetting || validateNewPassword(_password.text) == null),
        onSubmit: () => _submit(request),
        busy: busy,
        error: error,
        footer: _ResendButton(
          key: ValueKey(request.resendAt),
          at: request.resendAt,
          onPressed: busy
              ? null
              : () => run(() async {
                  final renewed = await ref
                      .read(emailAuthApiProvider)
                      .resend(request);
                  if (!mounted) return;
                  await ref.read(codeRequestProvider.notifier).start(renewed);
                }),
        ),
      ),
    );
  }
}

class _ResendButton extends StatefulWidget {
  const _ResendButton({super.key, required this.at, required this.onPressed});
  final DateTime at;
  final VoidCallback? onPressed;

  @override
  State<_ResendButton> createState() => _ResendButtonState();
}

class _ResendButtonState extends State<_ResendButton> {
  Timer? _tick;

  int get _wait => widget.at.difference(DateTime.now()).inSeconds;

  @override
  void initState() {
    super.initState();
    if (_wait <= 0) return;
    _tick = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_wait <= 0) timer.cancel();
      setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: _wait > 0 ? null : widget.onPressed,
    child: Text(_wait > 0 ? 'Send a new code in $_wait s' : 'Send a new code'),
  );
}
