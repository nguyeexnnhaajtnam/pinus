import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pinus_mobile/features/content/content_api.dart';
import 'package:video_player/video_player.dart';

final _accessUrl = FutureProvider.autoDispose
    .family<String, (String, String, bool)>(
      (ref, key) => ref
          .watch(contentApiProvider)
          .access(key.$1, key.$2, original: key.$3),
      retry: (_, _) => null,
    );

/// What a preview offers besides the picture.
enum MediaControls {
  /// Playback and retry.
  full,

  /// A play mark and retry, for tiles that open the memory when tapped.
  tile,

  /// Nothing, for small previews.
  none,
}

/// Fills its parent with one attachment. Thumbnails load by default and
/// [original] requests the full image. Videos always show their thumbnail.
class MemoryMedia extends ConsumerWidget {
  const MemoryMedia({
    super.key,
    required this.space,
    required this.asset,
    this.original = false,
    this.controls = MediaControls.full,
  });
  final String space;
  final Map<String, dynamic> asset;
  final bool original;
  final MediaControls controls;

  static bool isVideo(Map<String, dynamic> asset) =>
      (asset['mime_type'] as String? ?? '').startsWith('video/');

  static double aspectRatio(Map<String, dynamic> asset) {
    final width = asset['width'] as num? ?? 4;
    final height = asset['height'] as num? ?? 3;
    return width > 0 && height > 0 ? width / height : 4 / 3;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final id = asset['id'] as String;
    final video = isVideo(asset);
    final key = (space, id, original && !video);
    final placeholder = ColoredBox(color: colors.surfaceContainerHighest);
    final failed = ColoredBox(
      color: colors.surfaceContainerHighest,
      child: Center(
        child: switch (controls) {
          MediaControls.full => TextButton(
            onPressed: () => ref.invalidate(_accessUrl(key)),
            child: const Text('Retry preview'),
          ),
          MediaControls.tile => IconButton(
            tooltip: 'Retry preview',
            onPressed: () => ref.invalidate(_accessUrl(key)),
            icon: const Icon(Icons.refresh),
          ),
          MediaControls.none => Icon(
            Icons.broken_image_outlined,
            color: colors.onSurfaceVariant,
          ),
        },
      ),
    );
    return ref
        .watch(_accessUrl(key))
        .when(
          loading: () => placeholder,
          error: (_, _) => failed,
          data: (url) => LayoutBuilder(
            builder: (context, constraints) {
              final pixels =
                  constraints.maxWidth * MediaQuery.devicePixelRatioOf(context);
              final image = Image.network(
                url,
                fit: BoxFit.cover,
                cacheWidth: key.$3 && pixels.isFinite && pixels >= 1
                    ? pixels.round()
                    : 384,
                excludeFromSemantics: controls != MediaControls.full,
                semanticLabel: video ? 'Video preview' : 'Photo',
                loadingBuilder: (_, child, progress) =>
                    progress == null ? child : placeholder,
                errorBuilder: (_, _, _) => failed,
              );
              if (!video || controls == MediaControls.none) return image;
              return Stack(
                fit: StackFit.expand,
                children: [
                  image,
                  if (controls == MediaControls.tile)
                    Center(
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: colors.surface,
                        ),
                        child: Icon(
                          Icons.play_arrow,
                          size: 20,
                          color: colors.onSurface,
                        ),
                      ),
                    )
                  else
                    Center(
                      child: IconButton.filled(
                        tooltip: 'Play video',
                        style: IconButton.styleFrom(
                          backgroundColor: colors.surface,
                          foregroundColor: colors.onSurface,
                          minimumSize: const Size.square(48),
                        ),
                        icon: const Icon(Icons.play_arrow),
                        onPressed: () => showDialog<void>(
                          context: context,
                          builder: (context) => _VideoPreview(space, id),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        );
  }
}

class _VideoPreview extends ConsumerStatefulWidget {
  const _VideoPreview(this.space, this.id);
  final String space;
  final String id;

  @override
  ConsumerState<_VideoPreview> createState() => _VideoPreviewState();
}

class _VideoPreviewState extends ConsumerState<_VideoPreview> {
  VideoPlayerController? _player;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    final previous = _player;
    setState(() {
      _player = null;
      _failed = false;
    });
    await previous?.dispose();
    if (!mounted) return;
    try {
      final url = await ref
          .read(contentApiProvider)
          .access(widget.space, widget.id, original: true);
      if (!mounted) return;
      final player = VideoPlayerController.networkUrl(Uri.parse(url));
      _player = player;
      await player.initialize();
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final player = _player;
    return AlertDialog(
      content: _failed
          ? TextButton(onPressed: _open, child: const Text('Retry video'))
          : player == null || !player.value.isInitialized
          ? const SizedBox(
              height: 80,
              child: Center(child: CircularProgressIndicator()),
            )
          : ValueListenableBuilder(
              valueListenable: player,
              builder: (context, value, _) {
                if (value.hasError) {
                  return TextButton(
                    onPressed: _open,
                    child: const Text('Retry video'),
                  );
                }
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AspectRatio(
                      aspectRatio: value.aspectRatio,
                      child: VideoPlayer(player),
                    ),
                    IconButton(
                      tooltip: value.isPlaying ? 'Pause' : 'Play',
                      icon: Icon(
                        value.isPlaying ? Icons.pause : Icons.play_arrow,
                      ),
                      onPressed: () =>
                          value.isPlaying ? player.pause() : player.play(),
                    ),
                  ],
                );
              },
            ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
