import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pinus_mobile/app/request_runner.dart';
import 'package:pinus_mobile/core/auth/auth_controller.dart';
import 'package:pinus_mobile/features/auth/application/code_request_controller.dart';
import 'package:pinus_mobile/features/auth/auth_form.dart';
import 'package:pinus_mobile/features/auth/data/email_auth_api.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

enum _Step { email, password, name }

/// Asks one question at a time and sends everything after the last one.
class _RegisterScreenState extends ConsumerState<RegisterScreen>
    with RequestRunner {
  final _forms = {
    for (final step in _Step.values) step: GlobalKey<FormState>(),
  };
  final _focus = {for (final step in _Step.values) step: FocusNode()};
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _first = TextEditingController();
  final _last = TextEditingController();
  _Step _step = _Step.email;

  @override
  void dispose() {
    for (final node in _focus.values) {
      node.dispose();
    }
    for (final field in [_email, _password, _first, _last]) {
      field.dispose();
    }
    super.dispose();
  }

  void _go(int offset) {
    setState(() {
      _step = _Step.values[_step.index + offset];
      error = null;
    });
    // Moving straight to the next field keeps the keyboard open.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus[_step]!.requestFocus();
    });
  }

  void _register() => run(() async {
    final request = await ref
        .read(emailAuthApiProvider)
        .register(
          displayName: '${_first.text.trim()} ${_last.text.trim()}'.trim(),
          email: _email.text.trim(),
          password: _password.text,
        );
    if (!mounted) return;
    TextInput.finishAutofillContext();
    await ref.read(codeRequestProvider.notifier).start(request);
    if (mounted) context.go('/verify');
  });

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _step == _Step.email,
    onPopInvokedWithResult: (popped, _) {
      if (!popped && !busy) _go(-1);
    },
    child: switch (_step) {
      _Step.email => AuthForm(
        key: const ValueKey(_Step.email),
        formKey: _forms[_step]!,
        title: "What's your email?",
        fields: [
          EmailField(
            controller: _email,
            focusNode: _focus[_step],
            enabled: true,
            onDone: () => submitForm(_forms[_Step.email]!, () => _go(1)),
          ),
        ],
        watch: [_email],
        ready: () => validateEmail(_email.text) == null,
        onSubmit: () => _go(1),
        busy: false,
        footer: TextButton(
          onPressed: () => context.go('/sign-in'),
          child: const Text('I already have an account'),
        ),
      ),
      _Step.password => AuthForm(
        key: const ValueKey(_Step.password),
        formKey: _forms[_step]!,
        title: 'Choose a password',
        fields: [
          PasswordField(
            controller: _password,
            focusNode: _focus[_step],
            enabled: true,
            isNew: true,
            onDone: () => submitForm(_forms[_Step.password]!, () => _go(1)),
          ),
        ],
        hint: const PasswordHint(),
        watch: [_password],
        ready: () => validateNewPassword(_password.text) == null,
        onSubmit: () => _go(1),
        busy: false,
      ),
      _Step.name => AuthForm(
        key: const ValueKey(_Step.name),
        formKey: _forms[_step]!,
        title: "What's your name?",
        fields: [
          // Together with a space these fit the server's 80 characters.
          AuthField(
            controller: _first,
            focusNode: _focus[_step],
            label: 'First name',
            enabled: !busy,
            capitalization: TextCapitalization.words,
            autofillHint: AutofillHints.givenName,
            maxLength: 40,
            validator: validateFirstName,
          ),
          AuthField(
            controller: _last,
            label: 'Last name (optional)',
            enabled: !busy,
            capitalization: TextCapitalization.words,
            autofillHint: AutofillHints.familyName,
            maxLength: 39,
            onDone: () => submitForm(_forms[_Step.name]!, _register),
          ),
        ],
        watch: [_first],
        ready: () => validateFirstName(_first.text) == null,
        onSubmit: _register,
        busy: busy,
        error: error,
      ),
    },
  );
}

class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen>
    with RequestRunner {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    run(() async {
      final pair = await ref
          .read(emailAuthApiProvider)
          .signIn(_email.text.trim(), _password.text);
      if (!mounted) return;
      TextInput.finishAutofillContext();
      // The router opens pairing or Home once the session exists.
      await ref
          .read(authenticationControllerProvider.notifier)
          .authenticate(pair);
    });
  }

  @override
  Widget build(BuildContext context) => AuthForm(
    formKey: _form,
    title: 'Sign in',
    fields: [
      EmailField(controller: _email, enabled: !busy),
      PasswordField(
        controller: _password,
        enabled: !busy,
        onDone: () => submitForm(_form, _submit),
      ),
    ],
    action: 'Sign in',
    watch: [_email, _password],
    ready: () =>
        validateEmail(_email.text) == null && _password.text.isNotEmpty,
    onSubmit: _submit,
    busy: busy,
    error: error,
    footer: Wrap(
      alignment: WrapAlignment.center,
      children: [
        TextButton(
          onPressed: busy ? null : () => context.go('/forgot-password'),
          child: const Text('Forgot password?'),
        ),
        TextButton(
          onPressed: busy ? null : () => context.go('/register'),
          child: const Text('Create an account'),
        ),
      ],
    ),
  );
}

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen>
    with RequestRunner {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  void _submit() {
    run(() async {
      final request = await ref
          .read(emailAuthApiProvider)
          .forgotPassword(_email.text.trim());
      if (!mounted) return;
      await ref.read(codeRequestProvider.notifier).start(request);
      if (mounted) context.go('/reset-password');
    });
  }

  @override
  Widget build(BuildContext context) => AuthForm(
    formKey: _form,
    title: 'Reset your password',
    description: 'We will email you a code to choose a new password.',
    fields: [
      EmailField(
        controller: _email,
        enabled: !busy,
        onDone: () => submitForm(_form, _submit),
      ),
    ],
    action: 'Send code',
    watch: [_email],
    ready: () => validateEmail(_email.text) == null,
    onSubmit: _submit,
    busy: busy,
    error: error,
  );
}
