import 'package:flutter/material.dart';
import 'package:pinus_mobile/app/squircle.dart';
import 'package:pinus_mobile/features/content/memory_media.dart';
import 'package:pinus_mobile/features/content/memory_screen.dart';

/// One square memory in the Space grid. Media fills the tile, and text-only or
/// location-only memories use a neutral surface in the same shape.
class MemoryTile extends StatelessWidget {
  const MemoryTile({super.key, required this.space, required this.row});
  final String space;
  final Map<String, dynamic> row;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final media = memoryMedia(row);
    final body = row['body'] as String?;
    final place = placeLabel(row['location'] as Map?);
    final kind = media.isEmpty
        ? null
        : MemoryMedia.isVideo(media.first)
        ? 'Video'
        : 'Photo';
    return Semantics(
      button: true,
      label: [
        ?kind,
        if (media.length > 1) '1 of ${media.length}',
        ?body,
        ?place,
        ?memoryDate(context, row),
      ].join(', '),
      child: Material(
        color: colors.surfaceContainerHighest,
        shape: const SquircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () =>
              openMemory(context, space, row['id'] as String, row: row),
          child: media.isNotEmpty
              ? MemoryMedia(
                  space: space,
                  asset: media.first,
                  controls: MediaControls.tile,
                )
              : ExcludeSemantics(
                  child: _TextTile(body ?? place ?? '', isPlace: body == null),
                ),
        ),
      ),
    );
  }
}

class _TextTile extends StatelessWidget {
  const _TextTile(this.text, {required this.isPlace});
  final String text;
  final bool isPlace;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyMedium!.copyWith(
      color: theme.colorScheme.onSurface,
      height: 1.3,
    );
    // The tile is a small preview, so its text grows only a little. Opening it
    // shows the text at full size.
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4);
    return LayoutBuilder(
      builder: (context, constraints) {
        // The curve narrows the corners, so text stays in the middle.
        final inset = constraints.maxWidth * 0.14;
        final icon = isPlace ? 24.0 : 0.0;
        final line = scaler.scale(style.fontSize!) * style.height!;
        final lines = ((constraints.maxHeight - inset * 2 - icon) / line)
            .floor()
            .clamp(1, 5);
        return Padding(
          padding: EdgeInsets.all(inset),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (isPlace)
                SizedBox(
                  height: icon,
                  child: Icon(
                    Icons.place_outlined,
                    size: 20,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              Flexible(
                child: Text(
                  text,
                  textScaler: scaler,
                  maxLines: lines,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: style,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
