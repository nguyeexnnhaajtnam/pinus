import 'package:flutter/material.dart';
import 'package:pinus_mobile/app/cherry_milk.dart';

/// Floating navigation in the Material 3 Expressive toolbar style, with the
/// create button beside it. Content scrolls behind and fades into the page.
class ShellNavigation extends StatelessWidget {
  const ShellNavigation({
    super.key,
    required this.index,
    required this.onSelected,
    required this.onCreate,
  });
  final int index;
  final ValueChanged<int> onSelected;
  final VoidCallback onCreate;

  static const _height = 64.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final page = theme.scaffoldBackgroundColor;
    final shadow = BoxShadow(
      color: colors.shadow.withValues(alpha: 0.16),
      blurRadius: 24,
      offset: const Offset(0, 8),
    );
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [page.withValues(alpha: 0), page],
                  stops: const [0, 0.75],
                ),
              ),
            ),
          ),
        ),
        SafeArea(
          top: false,
          minimum: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 4),
            // The bar has a fixed height, so its labels grow only a little.
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Container(
                      height: _height,
                      padding: const EdgeInsets.all(6),
                      decoration: ShapeDecoration(
                        color: Color.alphaBlend(
                          CherryMilk.panel(context),
                          page,
                        ),
                        shape: const StadiumBorder(),
                        shadows: [shadow],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _Destination(
                            icon: Icons.map_outlined,
                            selectedIcon: Icons.map_rounded,
                            label: 'Map',
                            selected: index == 0,
                            onTap: () => onSelected(0),
                          ),
                          const SizedBox(width: 4),
                          _Destination(
                            icon: Icons.photo_library_outlined,
                            selectedIcon: Icons.photo_library_rounded,
                            label: 'Space',
                            selected: index == 1,
                            onTap: () => onSelected(1),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox.square(
                    dimension: _height,
                    child: FloatingActionButton(
                      tooltip: 'New memory',
                      onPressed: onCreate,
                      shape: const RoundedSuperellipseBorder(
                        borderRadius: BorderRadius.all(Radius.circular(24)),
                      ),
                      child: const Icon(Icons.add_rounded, size: 30),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Destination extends StatelessWidget {
  const _Destination({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = CherryMilk.accent(context);
    return Flexible(
      child: Semantics(
        button: true,
        selected: selected,
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
          clipBehavior: Clip.antiAlias,
          decoration: ShapeDecoration(
            color: accent.withValues(alpha: selected ? 0.2 : 0),
            shape: const StadiumBorder(),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              customBorder: const StadiumBorder(),
              child: SizedBox(
                height: double.infinity,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      children: [
                        Icon(
                          selected ? selectedIcon : icon,
                          size: 24,
                          color: selected ? accent : colors.onSurfaceVariant,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          label,
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontFamily: CherryMilk.brandTextFont,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0,
                            color: selected
                                ? colors.onSurface
                                : colors.onSurfaceVariant,
                          ),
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
    );
  }
}
