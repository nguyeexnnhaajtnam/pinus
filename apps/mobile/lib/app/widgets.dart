import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pinus_mobile/app/cherry_milk.dart';
import 'package:pinus_mobile/app/squircle.dart';
import 'package:pinus_mobile/features/space/space_state.dart';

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
          SquircleClip(
            child: ColoredBox(
              color: CherryMilk.tile(context),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Icon(icon, size: 28, color: CherryMilk.accent(context)),
              ),
            ),
          ),
          const SizedBox(height: 16),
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
          if (onRetry != null) ...[
            const SizedBox(height: 20),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(horizontal: 32),
              ),
              onPressed: onRetry,
              child: const Text('Retry'),
            ),
          ],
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

/// The two members' initials, overlapping.
class MemberAvatars extends ConsumerWidget {
  const MemberAvatars(this.space, {super.key});
  final String space;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(membersProvider(space));
    final members = state.value ?? const [];
    final page = Theme.of(context).scaffoldBackgroundColor;
    Widget avatar(int index) => SquircleClip(
      child: ColoredBox(
        color: page,
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: PersonAvatar(members.elementAtOrNull(index)?.name, size: 30),
        ),
      ),
    );
    return Semantics(
      label: members.isEmpty ? 'Two members' : memberNames(members),
      child: SizedBox(
        width: 58,
        height: 34,
        // Empty while loading, so figures do not flash before the initials.
        child: state.isLoading && members.isEmpty
            ? null
            : Stack(
                children: [
                  avatar(0),
                  Positioned(left: 24, child: avatar(1)),
                ],
              ),
      ),
    );
  }
}

/// Asks before something that is hard to undo. Returns whether to go on.
Future<bool> confirm(
  BuildContext context,
  String title, {
  String? message,
  required String action,
  bool destructive = false,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => Theme(
        data: CherryMilk.authentication(Theme.of(context)),
        child: Builder(
          builder: (context) {
            final theme = Theme.of(context);
            final colors = theme.colorScheme;
            return AlertDialog(
              scrollable: true,
              constraints: const BoxConstraints(minWidth: 280, maxWidth: 400),
              insetPadding: const EdgeInsets.all(28),
              titlePadding: const EdgeInsets.fromLTRB(24, 28, 24, 0),
              contentPadding: const EdgeInsets.fromLTRB(24, 10, 24, 0),
              actionsPadding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
              title: Text(title, textAlign: TextAlign.center),
              titleTextStyle: theme.textTheme.titleLarge?.copyWith(
                fontFamily: CherryMilk.brandFont,
                fontWeight: FontWeight.w700,
                color: colors.onSurface,
              ),
              content: message == null
                  ? null
                  : Text(
                      message,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                        height: 1.5,
                      ),
                    ),
              actions: [
                SizedBox(
                  width: double.maxFinite,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      FilledButton(
                        style: destructive
                            ? FilledButton.styleFrom(
                                backgroundColor: colors.error,
                                foregroundColor: colors.onError,
                              )
                            : null,
                        onPressed: () => Navigator.pop(context, true),
                        child: Text(action, textAlign: TextAlign.center),
                      ),
                      const SizedBox(height: 4),
                      TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('Cancel'),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    ) ??
    false;
