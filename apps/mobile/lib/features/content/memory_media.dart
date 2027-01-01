import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pinus_mobile/app/cherry_milk.dart';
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
  /// Retry only.
  full,

  /// A large play mark and retry, for pages that open when tapped.
  page,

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
    this.fit = BoxFit.cover,
    this.sharp = false,
  });
  final String space;
  final Map<String, dynamic> asset;
  final bool original;
  final MediaControls controls;
  final BoxFit fit;

  /// Adds the picture in more detail, for zooming in.
  final bool sharp;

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
    final placeholder = fit == BoxFit.contain
        ? const Center(child: CircularProgressIndicator())
        : ColoredBox(color: colors.surfaceContainerHighest);
    final failed = ColoredBox(
      color: fit == BoxFit.contain
          ? Colors.transparent
          : colors.surfaceContainerHighest,
      child: Center(
        child: switch (controls) {
          MediaControls.full || MediaControls.page => TextButton(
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
          data: (url) {
            // Large pictures are decoded for the width of the screen, so that a
            // page and the full screen share one copy.
            final screen =
                (MediaQuery.sizeOf(context).width *
                        MediaQuery.devicePixelRatioOf(context))
                    .round();
            Widget picture(int width, {bool over = false}) => Image.network(
              url,
              fit: fit,
              width: double.infinity,
              height: double.infinity,
              cacheWidth: width,
              excludeFromSemantics: over || controls != MediaControls.full,
              semanticLabel: video ? 'Video preview' : 'Photo',
              loadingBuilder: (_, child, progress) => progress == null
                  ? child
                  : over
                  ? const SizedBox.shrink()
                  : placeholder,
              errorBuilder: (_, _, _) =>
                  over ? const SizedBox.shrink() : failed,
            );
            final image = picture(key.$3 ? screen : 384);
            final mark = video ? _playMark(colors) : null;
            if (mark == null && !sharp) return image;
            return Stack(
              fit: StackFit.expand,
              children: [
                image,
                if (sharp) picture(screen * 3, over: true),
                ?mark,
              ],
            );
          },
        );
  }

  Widget? _playMark(ColorScheme colors) {
    final size = switch (controls) {
      MediaControls.page => 64.0,
      MediaControls.tile => 32.0,
      MediaControls.full || MediaControls.none => null,
    };
    if (size == null) return null;
    return Center(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: colors.surface,
        ),
        child: Icon(
          Icons.play_arrow_rounded,
          size: size * 0.625,
          color: colors.onSurface,
        ),
      ),
    );
  }
}

/// Plays one video, filling its parent. Tapping plays or pauses it.
class MemoryVideo extends ConsumerStatefulWidget {
  const MemoryVideo({
    super.key,
    required this.space,
    required this.asset,
    required this.active,
    this.play = false,
  });
  final String space;
  final Map<String, dynamic> asset;

  /// False when another page is showing, which pauses the video.
  final bool active;

  /// Starts playing once it is ready.
  final bool play;

  @override
  ConsumerState<MemoryVideo> createState() => _MemoryVideoState();
}

class _MemoryVideoState extends ConsumerState<MemoryVideo> {
  VideoPlayerController? _player;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _open();
  }

  @override
  void didUpdateWidget(MemoryVideo old) {
    super.didUpdateWidget(old);
    if (!widget.active) _player?.pause();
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
          .access(widget.space, widget.asset['id'] as String, original: true);
      if (!mounted) return;
      final player = VideoPlayerController.networkUrl(Uri.parse(url));
      _player = player;
      await player.initialize();
      if (!mounted) return;
      setState(() {});
      if (widget.play && widget.active) await player.play();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _player?.dispose();
    super.dispose();
  }

  void _toggle(VideoPlayerController player) {
    final value = player.value;
    if (value.isPlaying) {
      player.pause();
    } else {
      // A finished video starts again.
      if (value.position >= value.duration) player.seekTo(Duration.zero);
      player.play();
    }
  }

  @override
  Widget build(BuildContext context) {
    final retry = Center(
      child: TextButton(onPressed: _open, child: const Text('Retry video')),
    );
    final player = _player;
    if (_failed) return retry;
    if (player == null || !player.value.isInitialized) {
      return const Center(
        child: CircularProgressIndicator(semanticsLabel: 'Loading video'),
      );
    }
    return ValueListenableBuilder(
      valueListenable: player,
      builder: (context, value, _) {
        if (value.hasError) return retry;
        final colors = Theme.of(context).colorScheme;
        return Semantics(
          button: true,
          label: value.isPlaying ? 'Pause video' : 'Play video',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _toggle(player),
            child: Center(
              child: AspectRatio(
                aspectRatio: value.aspectRatio,
                child: Stack(
                  alignment: Alignment.bottomCenter,
                  children: [
                    VideoPlayer(player),
                    if (!value.isPlaying)
                      Positioned.fill(
                        child: Center(
                          child: Container(
                            width: 64,
                            height: 64,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: colors.surface,
                            ),
                            child: Icon(
                              Icons.play_arrow_rounded,
                              size: 40,
                              color: colors.onSurface,
                            ),
                          ),
                        ),
                      ),
                    VideoProgressIndicator(
                      player,
                      allowScrubbing: true,
                      padding: const EdgeInsets.only(top: 20),
                      colors: VideoProgressColors(
                        playedColor: CherryMilk.accent(context),
                        bufferedColor: colors.onSurface.withValues(alpha: 0.4),
                        backgroundColor: colors.onSurface.withValues(
                          alpha: 0.2,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
