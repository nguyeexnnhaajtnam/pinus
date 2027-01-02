import 'package:flutter/material.dart';
import 'package:pinus_mobile/app/cherry_milk.dart';
import 'package:pinus_mobile/features/auth/domain/social_login.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart'
    show AppleLogoPainter;

/// Google or Apple, drawn to each company's rules: their logo and font, and
/// only white or black. Both are white on the dark page and black on the light
/// one, so neither stands out more than the other.
///
/// https://developers.google.com/identity/branding-guidelines
/// https://developer.apple.com/design/human-interface-guidelines/sign-in-with-apple
class ProviderButton extends StatelessWidget {
  const ProviderButton(
    this.provider, {
    super.key,
    required this.onPressed,
    this.loading = false,
  });
  final SocialLoginProvider provider;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final google = provider == SocialLoginProvider.google;
    final look = CherryMilk.provider(context, google: google);
    return FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: look.fill,
        disabledBackgroundColor: look.fill,
        foregroundColor: look.text,
        disabledForegroundColor: look.text,
        side: BorderSide(color: look.border),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        textStyle: TextStyle(
          // Apple asks for the system font, which Material names per platform.
          fontFamily: google
              ? 'GoogleSans'
              : Theme.of(context).typography.black.labelLarge?.fontFamily,
          fontSize: 18.2,
          fontWeight: google ? FontWeight.w500 : FontWeight.w600,
          letterSpacing: 0,
        ),
      ),
      onPressed: onPressed,
      child: WelcomeLabel(
        text: google ? 'Continue with Google' : 'Continue with Apple',
        icon: loading
            ? SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: look.text,
                  semanticsLabel: 'Signing in',
                ),
              )
            : google
            ? Image.asset(
                'assets/images/google.png',
                width: 26,
                height: 26,
                filterQuality: FilterQuality.medium,
                excludeFromSemantics: true,
              )
            : Padding(
                // The leaf makes the logo look low without this.
                padding: const EdgeInsets.only(bottom: 4),
                child: CustomPaint(
                  size: const Size(20, 25),
                  painter: AppleLogoPainter(color: look.text),
                ),
              ),
      ),
    );
  }
}

/// An icon and a label. The shared width lines up the icons of the buttons on
/// the welcome screen.
class WelcomeLabel extends StatelessWidget {
  const WelcomeLabel({super.key, required this.icon, required this.text});
  final Widget icon;
  final String text;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minWidth: 218),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(width: 28, child: Center(child: icon)),
        const SizedBox(width: 14),
        Flexible(child: Text(text)),
      ],
    ),
  );
}
