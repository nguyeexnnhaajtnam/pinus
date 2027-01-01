import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pinus_mobile/app/cherry_milk.dart';
import 'package:pinus_mobile/app/pinus_logo.dart';
import 'package:pinus_mobile/app/widgets.dart';
import 'package:pinus_mobile/features/auth/application/social_login_controller.dart';
import 'package:pinus_mobile/features/auth/development_sign_in.dart';
import 'package:pinus_mobile/features/auth/domain/social_login.dart';
import 'package:pinus_mobile/features/auth/provider_button.dart';

class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Theme(
    data: CherryMilk.authentication(Theme.of(context)),
    child: Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 410,
                  minHeight: constraints.maxHeight,
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const _Brand(),
                      const SizedBox(height: 44),
                      const _Actions(),
                    ],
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

class _Brand extends ConsumerWidget {
  const _Brand();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The constant lets release builds drop the development form entirely.
    final development = !kReleaseMode && ref.watch(developmentSignInProvider);
    return Column(
      children: [
        _Entrance(
          grow: true,
          child: GestureDetector(
            onLongPress: development
                ? () => showDevelopmentSignIn(context)
                : null,
            child: const PinusLogo(),
          ),
        ),
        const SizedBox(height: 5),
        // The full stop hangs to the right of the centered letters.
        const _Entrance(
          order: 1,
          child: Padding(
            padding: EdgeInsets.only(left: 9),
            child: PinusWordmark(),
          ),
        ),
        const SizedBox(height: 23),
        _Entrance(
          order: 2,
          child: Column(
            children: [
              Semantics(
                header: true,
                child: Text(
                  'Life, together.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: CherryMilk.brandFont,
                    fontSize: 37.5,
                    fontWeight: FontWeight.w700,
                    color: CherryMilk.brandText(context),
                    height: 1.2,
                    letterSpacing: 0,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              const _Tagline(),
              const SizedBox(height: 38),
              ExcludeSemantics(
                child: CustomPaint(
                  size: const Size(33, 33),
                  painter: _HeartPainter(CherryMilk.accent(context)),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The tagline, with a pen stroke under its last word.
class _Tagline extends StatelessWidget {
  const _Tagline();

  @override
  Widget build(BuildContext context) {
    final accent = CherryMilk.accent(context);
    final text = TextSpan(
      text: 'Your little world for ',
      style: TextStyle(
        fontFamily: CherryMilk.brandTextFont,
        fontSize: 21.8,
        fontStyle: FontStyle.italic,
        fontWeight: FontWeight.w400,
        color: CherryMilk.tagline(context),
        height: 1.3,
        letterSpacing: 0,
      ),
      children: [
        TextSpan(
          text: 'two.',
          style: TextStyle(color: accent),
        ),
      ],
    );
    return CustomPaint(
      foregroundPainter: _UnderlinePainter(
        text,
        MediaQuery.textScalerOf(context),
        accent,
      ),
      child: Text.rich(text, textAlign: TextAlign.center),
    );
  }
}

class _UnderlinePainter extends CustomPainter {
  const _UnderlinePainter(this.text, this.scaler, this.color);
  final TextSpan text;
  final TextScaler scaler;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final layout = TextPainter(
      text: text,
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout(minWidth: size.width, maxWidth: size.width);
    final length = text.toPlainText().length;
    final word = layout
        .getBoxesForSelection(
          TextSelection(baseOffset: length - 4, extentOffset: length),
        )
        .last
        .toRect();
    layout.dispose();
    canvas.drawPath(
      Path()
        ..moveTo(word.left - 4, word.bottom + 4.5)
        ..quadraticBezierTo(
          word.center.dx,
          word.bottom - 1,
          word.right - 3,
          word.bottom + 0.8,
        ),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_UnderlinePainter old) =>
      old.color != color || old.scaler != scaler;
}

class _Actions extends ConsumerStatefulWidget {
  const _Actions();

  @override
  ConsumerState<_Actions> createState() => _ActionsState();
}

class _ActionsState extends ConsumerState<_Actions> {
  SocialLoginProvider? _asked;

  void _continueWith(SocialLoginProvider provider) {
    setState(() => _asked = provider);
    // Does nothing when the provider is unavailable.
    ref.read(socialLoginControllerProvider.notifier).login(provider);
  }

  @override
  Widget build(BuildContext context) {
    final social = ref.watch(socialLoginControllerProvider);
    final locked = social.loading;
    final unavailable = switch (_asked) {
      _ when !social.checked => null,
      SocialLoginProvider.google when !social.googleAvailable => 'Google',
      SocialLoginProvider.apple when !social.appleAvailable => 'Apple',
      _ => null,
    };
    final message = unavailable == null
        ? social.errorMessage
        : '$unavailable sign-in is unavailable in this build.';
    final account = TextStyle(
      fontFamily: CherryMilk.brandTextFont,
      fontSize: 15.5,
      fontWeight: FontWeight.w400,
      color: CherryMilk.tagline(context),
      letterSpacing: 0,
    );
    return _Entrance(
      order: 3,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (message != null) InlineError(message),
          for (final provider in SocialLoginProvider.values) ...[
            ProviderButton(
              provider,
              loading: social.loadingProvider == provider,
              onPressed: locked ? null : () => _continueWith(provider),
            ),
            const SizedBox(height: 12),
          ],
          OutlinedButton(
            onPressed: locked ? null : () => context.go('/register'),
            child: WelcomeLabel(
              icon: CustomPaint(
                size: const Size(26, 20.4),
                painter: _EnvelopePainter(CherryMilk.brandText(context)),
              ),
              text: 'Create an account',
            ),
          ),
          const SizedBox(height: 10),
          Center(
            child: TextButton(
              onPressed: locked ? null : () => context.go('/sign-in'),
              child: Text.rich(
                TextSpan(
                  text: 'Already have an account?',
                  children: [
                    const TextSpan(
                      text: ' ',
                      style: TextStyle(letterSpacing: 7),
                    ),
                    TextSpan(
                      text: 'Sign in',
                      style: TextStyle(
                        color: CherryMilk.accent(context),
                        fontSize: 17.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                textAlign: TextAlign.center,
                style: account,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Fades content in with a short rise. Flutter shortens the animation to almost
/// nothing when the system asks for reduced motion.
class _Entrance extends StatelessWidget {
  const _Entrance({this.order = 0, this.grow = false, required this.child});
  final int order;
  final bool grow;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: Duration(milliseconds: 360 + order * 80),
    curve: Interval(order * 0.12, 1, curve: Curves.easeOutCubic),
    builder: (context, value, child) => Opacity(
      opacity: value,
      child: Transform.translate(
        offset: Offset(0, grow ? 0 : 10 * (1 - value)),
        child: Transform.scale(
          scale: grow ? 0.9 + 0.1 * value : 1,
          child: child,
        ),
      ),
    ),
    child: child,
  );
}

class _HeartPainter extends CustomPainter {
  const _HeartPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // Drawn on a 120 by 120 grid. The three rays reach past the top right.
    canvas.scale(size.width / 120);
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      Path()
        ..moveTo(59, 36)
        ..cubicTo(54, 16, 42, 6, 28, 7)
        ..cubicTo(12, 8, 4, 21, 5, 37)
        ..cubicTo(7, 63, 35, 92, 60, 116)
        ..cubicTo(82, 95, 113, 62, 115, 34)
        ..cubicTo(116, 17, 105, 5, 90, 5)
        ..cubicTo(74, 5, 63, 18, 59, 36)
        ..close(),
      pen,
    );
    pen.strokeWidth = 9;
    canvas
      ..drawLine(const Offset(121, -24), const Offset(135, -50), pen)
      ..drawLine(const Offset(145, -8), const Offset(170, -25), pen)
      ..drawLine(const Offset(155, 22), const Offset(184, 14), pen);
  }

  @override
  bool shouldRepaint(_HeartPainter old) => old.color != color;
}

class _EnvelopePainter extends CustomPainter {
  const _EnvelopePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // Drawn on a 28 by 22 grid.
    canvas.scale(size.width / 28);
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas
      ..drawRRect(
        RRect.fromLTRBR(1.1, 1.1, 26.9, 20.9, const Radius.circular(3.6)),
        pen,
      )
      ..drawPath(
        Path()
          ..moveTo(5.4, 6.4)
          ..lineTo(14, 12)
          ..lineTo(22.6, 6.4),
        pen,
      );
  }

  @override
  bool shouldRepaint(_EnvelopePainter old) => old.color != color;
}
