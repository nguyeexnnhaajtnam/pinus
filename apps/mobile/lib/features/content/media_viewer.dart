import 'package:flutter/material.dart';
import 'package:pinus_mobile/app/cherry_milk.dart';
import 'package:pinus_mobile/app/widgets.dart';
import 'package:pinus_mobile/features/auth/auth_form.dart';
import 'package:pinus_mobile/features/content/memory_media.dart';

/// Shows a memory's photos and videos one at a time. Tapping opens them on the
/// whole screen.
class MediaPager extends StatefulWidget {
  const MediaPager({super.key, required this.space, required this.media});
  final String space;
  final List<Map<String, dynamic>> media;

  @override
  State<MediaPager> createState() => _MediaPagerState();
}

class _MediaPagerState extends State<MediaPager> {
  final _pages = PageController();
  int _index = 0;

  @override
  void didUpdateWidget(MediaPager old) {
    super.didUpdateWidget(old);
    // An edit may have removed the attachment that was showing.
    final last = widget.media.length - 1;
    if (_index > last) _index = last;
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Future<void> _open(int index, {bool play = false}) async {
    final last = await Navigator.of(context).push(
      PageRouteBuilder<int>(
        fullscreenDialog: true,
        pageBuilder: (_, _, _) => MediaViewer(
          space: widget.space,
          media: widget.media,
          initial: index,
          play: play,
        ),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
    if (mounted && last != null && _pages.hasClients) _pages.jumpToPage(last);
  }

  @override
  Widget build(BuildContext context) {
    final media = widget.media;
    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: AspectRatio(
            // Keeps the note in view below very tall photos.
            aspectRatio: MemoryMedia.aspectRatio(media.first).clamp(0.75, 1.9),
            child: PageView.builder(
              controller: _pages,
              itemCount: media.length,
              onPageChanged: (index) => setState(() => _index = index),
              itemBuilder: (context, index) =>
                  _KeepAlive(child: _page(media[index], index)),
            ),
          ),
        ),
        if (media.length > 1) ...[
          const SizedBox(height: 12),
          PageDots(index: _index, count: media.length),
        ],
      ],
    );
  }

  Widget _page(Map<String, dynamic> asset, int index) {
    final video = MemoryMedia.isVideo(asset);
    return Semantics(
      button: true,
      label: [
        video ? 'Video' : 'Photo',
        if (widget.media.length > 1) '${index + 1} of ${widget.media.length}',
      ].join(' '),
      hint: 'Opens full screen',
      child: GestureDetector(
        onTap: () => _open(index, play: video),
        child: MemoryMedia(
          space: widget.space,
          asset: asset,
          original: true,
          controls: MediaControls.page,
        ),
      ),
    );
  }
}

/// Keeps a visited page loaded while the others are on screen.
class _KeepAlive extends StatefulWidget {
  const _KeepAlive({required this.child});
  final Widget child;

  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

/// Marks the current page with a longer dot.
class PageDots extends StatelessWidget {
  const PageDots({super.key, required this.index, required this.count});
  final int index;
  final int count;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      label: '${index + 1} of $count',
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 6,
        runSpacing: 6,
        children: [
          for (var dot = 0; dot < count; dot++)
            AnimatedContainer(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 200),
              width: dot == index ? 20 : 7,
              height: 7,
              decoration: ShapeDecoration(
                shape: const StadiumBorder(),
                color: dot == index
                    ? CherryMilk.accent(context)
                    : colors.onSurface.withValues(alpha: 0.3),
              ),
            ),
        ],
      ),
    );
  }
}

/// The attachments on the whole screen, always dark so that they stand out.
/// Pops with the index that was showing.
class MediaViewer extends StatefulWidget {
  const MediaViewer({
    super.key,
    required this.space,
    required this.media,
    this.initial = 0,
    this.play = false,
  });
  final String space;
  final List<Map<String, dynamic>> media;
  final int initial;

  /// Starts the first video shown.
  final bool play;

  @override
  State<MediaViewer> createState() => _MediaViewerState();
}

class _MediaViewerState extends State<MediaViewer> {
  late final _pages = PageController(initialPage: widget.initial);
  late int _index = widget.initial;
  final _fingers = <int>{};
  bool _zoomed = false;
  double _pulled = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _close() => Navigator.pop(context, _index);

  void _touch(PointerEvent event, {required bool down}) => setState(
    () => down ? _fingers.add(event.pointer) : _fingers.remove(event.pointer),
  );

  void _release(DragEndDetails details) {
    if (_pulled > 120 || (details.primaryVelocity ?? 0) > 700) {
      _close();
    } else {
      setState(() => _pulled = 0);
    }
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: CherryMilk.authentication(CherryMilk.theme(CherryMilk.dark)),
    child: Builder(builder: _page),
  );

  Widget _page(BuildContext context) {
    final count = widget.media.length;
    // A pinch or a zoomed photo must not turn the page or close it.
    final still = !_zoomed && _fingers.length < 2;
    return PopScope<int>(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _close();
      },
      child: Scaffold(
        extendBodyBehindAppBar: true,
        appBar: PageBar(
          title: count > 1 ? '${_index + 1} of $count' : '',
          leading: IconButton(
            tooltip: 'Close',
            style: roundButtonStyle(context),
            icon: const Icon(Icons.close_rounded),
            onPressed: _close,
          ),
        ),
        body: Listener(
          onPointerDown: (event) => _touch(event, down: true),
          onPointerUp: (event) => _touch(event, down: false),
          onPointerCancel: (event) => _touch(event, down: false),
          child: GestureDetector(
            onVerticalDragUpdate: still
                ? (details) => setState(
                    () => _pulled = (_pulled + details.delta.dy).clamp(
                      0,
                      double.infinity,
                    ),
                  )
                : null,
            onVerticalDragEnd: still ? _release : null,
            onVerticalDragCancel: () => setState(() => _pulled = 0),
            child: Transform.translate(
              offset: Offset(0, _pulled),
              child: PageView.builder(
                controller: _pages,
                physics: still ? null : const NeverScrollableScrollPhysics(),
                itemCount: count,
                onPageChanged: (index) => setState(() => _index = index),
                itemBuilder: (context, index) {
                  final asset = widget.media[index];
                  return MemoryMedia.isVideo(asset)
                      ? SafeArea(
                          child: MemoryVideo(
                            space: widget.space,
                            asset: asset,
                            active: index == _index,
                            play: widget.play && index == widget.initial,
                          ),
                        )
                      : _ZoomablePhoto(
                          space: widget.space,
                          asset: asset,
                          onZoomed: (zoomed) =>
                              setState(() => _zoomed = zoomed),
                        );
                },
              ),
            ),
          ),
        ),
        bottomNavigationBar: count < 2
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: PageDots(index: _index, count: count),
                ),
              ),
        extendBody: true,
      ),
    );
  }
}

class _ZoomablePhoto extends StatefulWidget {
  const _ZoomablePhoto({
    required this.space,
    required this.asset,
    required this.onZoomed,
  });
  final String space;
  final Map<String, dynamic> asset;
  final ValueChanged<bool> onZoomed;

  @override
  State<_ZoomablePhoto> createState() => _ZoomablePhotoState();
}

class _ZoomablePhotoState extends State<_ZoomablePhoto>
    with SingleTickerProviderStateMixin {
  final _view = TransformationController();
  late final AnimationController _motion;
  Animatable<Matrix4>? _path;
  Offset _tap = Offset.zero;
  bool _zoomed = false;

  @override
  void initState() {
    super.initState();
    _motion = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    )..addListener(() => _view.value = _path!.evaluate(_motion));
    _view.addListener(() {
      final zoomed = _view.value.getMaxScaleOnAxis() > 1.01;
      if (zoomed == _zoomed) return;
      setState(() => _zoomed = zoomed);
      widget.onZoomed(zoomed);
    });
  }

  @override
  void dispose() {
    _motion.dispose();
    _view.dispose();
    super.dispose();
  }

  void _toggle() {
    const scale = 2.5;
    final target = _zoomed
        ? Matrix4.identity()
        : (Matrix4.identity()
            ..translateByDouble(
              -_tap.dx * (scale - 1),
              -_tap.dy * (scale - 1),
              0,
              1,
            )
            ..scaleByDouble(scale, scale, 1, 1));
    if (MediaQuery.disableAnimationsOf(context)) {
      _view.value = target;
      return;
    }
    _path = Matrix4Tween(
      begin: _view.value,
      end: target,
    ).chain(CurveTween(curve: Curves.easeOutCubic));
    _motion.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    onDoubleTapDown: (details) => _tap = details.localPosition,
    onDoubleTap: _toggle,
    child: InteractiveViewer(
      transformationController: _view,
      maxScale: 5,
      minScale: 1,
      panEnabled: _zoomed,
      onInteractionStart: (_) => _motion.stop(),
      child: MemoryMedia(
        space: widget.space,
        asset: widget.asset,
        original: true,
        fit: BoxFit.contain,
        sharp: _zoomed,
      ),
    ),
  );
}
