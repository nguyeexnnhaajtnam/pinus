import 'package:flutter/material.dart';
import 'package:pinus_mobile/app/cherry_milk.dart';
import 'package:pinus_mobile/app/widgets.dart';

/// Matches the server's rule. Longer is better than any mix of symbols.
const minPasswordLength = 10;

String? validateFirstName(String? value) =>
    (value ?? '').trim().isEmpty ? 'Enter your name.' : null;

String? validateEmail(String? value) =>
    RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch((value ?? '').trim())
    ? null
    : 'Enter an email address like name@example.com.';

String? validateNewPassword(String? value) =>
    (value ?? '').length < minPasswordLength
    ? 'Use at least $minPasswordLength characters.'
    : null;

/// Runs [action] if the fields are valid, and otherwise shows what is missing.
/// The keyboard's done key uses this too.
void submitForm(GlobalKey<FormState> form, VoidCallback action) {
  if (form.currentState!.validate()) action();
}

/// The shared page for email accounts: one question in the middle and one
/// action at the bottom, which lights up when the answer can be sent.
class AuthForm extends StatelessWidget {
  const AuthForm({
    super.key,
    required this.formKey,
    required this.title,
    this.description,
    required this.fields,
    this.hint,
    this.action = 'Continue',
    required this.ready,
    required this.watch,
    required this.onSubmit,
    required this.busy,
    this.error,
    this.footer,
  });

  final GlobalKey<FormState> formKey;
  final String title;
  final String? description;
  final List<Widget> fields;

  /// A rule shown under the fields.
  final Widget? hint;
  final String action;

  /// Whether the action is available, checked again when [watch] changes.
  final bool Function() ready;
  final List<TextEditingController> watch;

  final VoidCallback onSubmit;
  final bool busy;
  final String? error;
  final Widget? footer;

  @override
  Widget build(BuildContext context) => AuthPage(
    top: const Align(alignment: Alignment.centerLeft, child: RoundBackButton()),
    content: _content,
    actions: (context) => [
      if (footer case final footer?) ...[
        Center(child: footer),
        const SizedBox(height: 8),
      ],
      ListenableBuilder(
        listenable: Listenable.merge(watch),
        builder: (context, _) => PrimaryAction(
          label: action,
          busy: busy,
          onPressed: ready() ? () => submitForm(formKey, onSubmit) : null,
        ),
      ),
    ],
  );

  Widget _content(BuildContext context) => AutofillGroup(
    // Saved only after the server accepts the details.
    onDisposeAction: AutofillContextAction.cancel,
    child: Form(
      key: formKey,
      autovalidateMode: AutovalidateMode.onUserInteractionIfError,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AuthHeading(title, description: description),
          const SizedBox(height: 24),
          for (final (index, field) in fields.indexed) ...[
            if (index > 0) const SizedBox(height: 12),
            field,
          ],
          if (hint case final hint?) ...[
            const SizedBox(height: 18),
            Center(child: hint),
          ],
          if (error case final error?) InlineError(error),
        ],
      ),
    ),
  );
}

/// The question or status at the center of an [AuthPage].
class AuthHeading extends StatelessWidget {
  const AuthHeading(this.title, {super.key, this.description});
  final String title;
  final String? description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontFamily: CherryMilk.brandFont,
              fontWeight: FontWeight.w700,
              color: CherryMilk.brandText(context),
              letterSpacing: 0,
            ),
          ),
        ),
        if (description case final description?) ...[
          const SizedBox(height: 8),
          Text(
            description,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              letterSpacing: 0,
            ),
          ),
        ],
      ],
    );
  }
}

/// The page shared by accounts and pairing: a button at the top, content in the
/// middle, and actions at the bottom above the keyboard.
class AuthPage extends StatelessWidget {
  const AuthPage({
    super.key,
    required this.top,
    required this.content,
    required this.actions,
  });
  final Widget top;
  final WidgetBuilder content;
  final List<Widget> Function(BuildContext context) actions;

  @override
  Widget build(BuildContext context) => Theme(
    data: CherryMilk.authentication(Theme.of(context)),
    child: Builder(
      builder: (context) => Scaffold(
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: 440,
                    minHeight: constraints.maxHeight,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        top,
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 20),
                          child: content(context),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: actions(context),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The one main action of an [AuthPage]. It glows when it can be used.
class PrimaryAction extends StatelessWidget {
  const PrimaryAction({
    super.key,
    required this.label,
    this.icon = Icons.arrow_forward_rounded,
    this.busy = false,
    required this.onPressed,
  });
  final String label;
  final IconData icon;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final enabled = !busy && onPressed != null;
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: const StadiumBorder(),
        shadows: [
          if (enabled)
            BoxShadow(
              color: colors.primary.withValues(alpha: 0.22),
              blurRadius: 48,
            ),
        ],
      ),
      child: FilledButton(
        onPressed: enabled ? onPressed : null,
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
        ),
        child: busy
            ? SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: colors.onSurface,
                  semanticsLabel: 'Please wait',
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(child: Text(label, textAlign: TextAlign.center)),
                  const SizedBox(width: 12),
                  Icon(icon, size: 22),
                ],
              ),
      ),
    );
  }
}

/// The round fill behind a page's top button.
ButtonStyle roundButtonStyle(BuildContext context) => IconButton.styleFrom(
  minimumSize: const Size.square(48),
  backgroundColor: Theme.of(
    context,
  ).colorScheme.onSurface.withValues(alpha: 0.12),
);

/// The back button of these pages.
class RoundBackButton extends StatelessWidget {
  const RoundBackButton({super.key});

  @override
  Widget build(BuildContext context) =>
      BackButton(style: roundButtonStyle(context));
}

/// A rounded field that shows its label inside until something is typed.
class AuthField extends StatelessWidget {
  const AuthField({
    super.key,
    required this.controller,
    required this.label,
    required this.enabled,
    this.focusNode,
    this.keyboardType,
    this.capitalization = TextCapitalization.none,
    this.autofillHint,
    this.maxLength,
    this.obscure = false,
    this.suggestions = false,
    this.centered = false,
    this.suffix,
    this.validator,
    this.onDone,
  });
  final TextEditingController controller;
  final String label;
  final bool enabled;
  final FocusNode? focusNode;
  final TextInputType? keyboardType;
  final TextCapitalization capitalization;
  final String? autofillHint;
  final int? maxLength;
  final bool obscure;
  final bool suggestions;
  final bool centered;
  final Widget? suffix;
  final FormFieldValidator<String>? validator;

  /// Submits the form when this is the last field.
  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    child: TextFormField(
      controller: controller,
      focusNode: focusNode,
      enabled: enabled,
      keyboardType: keyboardType,
      textCapitalization: capitalization,
      autofillHints: [?autofillHint],
      maxLength: maxLength,
      obscureText: obscure,
      autocorrect: suggestions,
      enableSuggestions: suggestions,
      textAlign: centered ? TextAlign.center : TextAlign.start,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
        fontSize: 17,
        fontWeight: FontWeight.w600,
        letterSpacing: centered ? 3 : 0,
      ),
      textInputAction: onDone == null
          ? TextInputAction.next
          : TextInputAction.done,
      // Keeps the keyboard open when something is missing.
      onEditingComplete: onDone,
      decoration: InputDecoration(
        hint: ExcludeSemantics(
          child: Text(
            label,
            textAlign: centered ? TextAlign.center : TextAlign.start,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w500,
              letterSpacing: 0,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        counterText: '',
        suffixIcon: suffix,
      ),
      validator: validator,
    ),
  );
}

class EmailField extends StatelessWidget {
  const EmailField({
    super.key,
    required this.controller,
    required this.enabled,
    this.focusNode,
    this.onDone,
  });
  final TextEditingController controller;
  final bool enabled;
  final FocusNode? focusNode;
  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context) => AuthField(
    controller: controller,
    label: 'Email',
    enabled: enabled,
    focusNode: focusNode,
    keyboardType: TextInputType.emailAddress,
    autofillHint: AutofillHints.email,
    validator: validateEmail,
    onDone: onDone,
  );
}

class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.controller,
    required this.enabled,
    this.label = 'Password',
    this.isNew = false,
    this.focusNode,
    this.onDone,
  });
  final TextEditingController controller;
  final bool enabled;
  final String label;

  /// A new password must meet the length rule.
  final bool isNew;
  final FocusNode? focusNode;
  final VoidCallback? onDone;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _visible = false;

  @override
  Widget build(BuildContext context) => AuthField(
    controller: widget.controller,
    label: widget.label,
    enabled: widget.enabled,
    focusNode: widget.focusNode,
    obscure: !_visible,
    autofillHint: widget.isNew
        ? AutofillHints.newPassword
        : AutofillHints.password,
    suffix: IconButton(
      tooltip: _visible ? 'Hide password' : 'Show password',
      icon: Icon(
        _visible ? Icons.visibility_off_outlined : Icons.visibility_outlined,
      ),
      onPressed: () => setState(() => _visible = !_visible),
    ),
    validator: widget.isNew
        ? validateNewPassword
        : (value) => (value ?? '').isEmpty ? 'Enter your password.' : null,
    onDone: widget.onDone,
  );
}

/// The length rule, with the part that matters in the accent color.
class PasswordHint extends StatelessWidget {
  const PasswordHint({super.key});

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      text: 'Your password must be at least ',
      children: [
        TextSpan(
          text: '$minPasswordLength characters',
          style: TextStyle(color: CherryMilk.accent(context)),
        ),
      ],
    ),
    textAlign: TextAlign.center,
    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
      fontWeight: FontWeight.w500,
      letterSpacing: 0,
    ),
  );
}
