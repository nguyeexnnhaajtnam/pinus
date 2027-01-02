import 'package:flutter/material.dart';
import 'package:pinus_mobile/app/cherry_milk.dart';
import 'package:pinus_mobile/app/squircle.dart';

class InlineError extends StatelessWidget {
  const InlineError(this.message, {super.key});
  final String message;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.error;
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.error_outline, size: 20, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(message, style: TextStyle(color: color)),
            ),
          ],
        ),
      ),
    );
  }
}

/// A centered status with an optional retry, used for whole-view states.
class StatusView extends StatelessWidget {
  const StatusView({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.onRetry,
  });
  final IconData icon;
  final String title;
  final String? message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 32, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(height: 12),
          Text(
            title,
            style: theme.textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          if (message case final message?) ...[
            const SizedBox(height: 4),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (onRetry != null)
            TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

/// The bar of a page opened above Home: a round button and a centered title.
class PageBar extends StatelessWidget implements PreferredSizeWidget {
  const PageBar({super.key, required this.title, required this.leading});
  final String title;
  final Widget leading;

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context) => AppBar(
    toolbarHeight: 64,
    centerTitle: true,
    leadingWidth: 64,
    leading: Padding(
      padding: const EdgeInsets.only(left: 16),
      child: Center(child: leading),
    ),
    // The bar has one line, so a long title shrinks instead of being cut off.
    title: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        title,
        style: Theme.of(context).textTheme.headlineSmall?.copyWith(
          fontFamily: CherryMilk.brandFont,
          fontWeight: FontWeight.w700,
          letterSpacing: 0,
        ),
      ),
    ),
  );
}

/// The title at the top of Map and Space.
class ViewTitle extends StatelessWidget {
  const ViewTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: Theme.of(context).textTheme.headlineSmall?.copyWith(
          fontFamily: CherryMilk.brandFont,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}

/// Centers a status between the title and the navigation. Map and Space share
/// it so that switching tabs does not move the message.
class SliverStatus extends StatelessWidget {
  const SliverStatus({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => SliverFillRemaining(
    hasScrollBody: false,
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        MediaQuery.paddingOf(context).bottom + 16,
      ),
      child: Center(child: child),
    ),
  );
}

/// A squircle with a person's initial, or a figure when the name is unknown.
class PersonAvatar extends StatelessWidget {
  const PersonAvatar(this.name, {super.key, required this.size});
  final String? name;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SquircleClip(
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: CherryMilk.avatarFill,
          ),
        ),
        child: SizedBox.square(
          dimension: size,
          child: Center(
            child: switch (name) {
              final name? when name.isNotEmpty => Text(
                name.characters.first.toUpperCase(),
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  fontSize: size * 0.43,
                  height: 1.2,
                  fontWeight: FontWeight.w700,
                  color: CherryMilk.onAvatar,
                ),
              ),
              _ => Icon(
                Icons.person_rounded,
                size: size * 0.5,
                color: CherryMilk.onAvatar,
              ),
            },
          ),
        ),
      ),
    ),
  );
}

class MemberAvatars extends StatelessWidget {
  const MemberAvatars({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final avatar = Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: colors.surfaceContainerHighest,
        border: Border.all(
          color: Theme.of(context).scaffoldBackgroundColor,
          width: 2,
        ),
      ),
      child: Icon(Icons.person, size: 16, color: colors.onSurface),
    );
    return Semantics(
      label: 'Two members',
      child: SizedBox(
        width: 48,
        height: 28,
        child: Stack(
          children: [
            avatar,
            Positioned(left: 20, child: avatar),
          ],
        ),
      ),
    );
  }
}
