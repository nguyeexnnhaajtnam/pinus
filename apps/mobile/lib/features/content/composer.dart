import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pinus_mobile/app/cherry_milk.dart';
import 'package:pinus_mobile/app/squircle.dart';
import 'package:pinus_mobile/app/widgets.dart';
import 'package:pinus_mobile/features/auth/auth_form.dart';
import 'package:pinus_mobile/features/content/content_api.dart';
import 'package:pinus_mobile/features/content/memory_media.dart';
import 'package:pinus_mobile/features/map/place_picker.dart';

Future<bool?> showComposer(
  BuildContext context,
  String space, {
  Map<String, dynamic>? memory,
}) => Navigator.of(context).push(
  MaterialPageRoute<bool>(
    fullscreenDialog: true,
    builder: (context) => _Composer(space, memory),
  ),
);

class _DraftAttachment {
  _DraftAttachment({required this.label, this.file, this.id, this.saved});
  final String label;
  final XFile? file;
  final Map<String, dynamic>? saved;
  String? id;

  late final Future<Uint8List>? preview =
      file == null || file!.name.toLowerCase().endsWith('.mp4')
      ? null
      : file!.readAsBytes();
}

class _Composer extends ConsumerStatefulWidget {
  const _Composer(this.space, this.memory);
  final String space;
  final Map<String, dynamic>? memory;

  @override
  ConsumerState<_Composer> createState() => _ComposerState();
}

class _ComposerState extends ConsumerState<_Composer> {
  late final TextEditingController _body;
  late final TextEditingController _lat;
  late final TextEditingController _lon;
  late final TextEditingController _place;
  late final List<_DraftAttachment> _attachments;
  late bool _locating;
  int? _version;
  CancelToken? _cancel;
  double? _progress;
  String? _error;
  bool _conflict = false;
  bool _reloading = false;
  bool _uploading = false;

  @override
  void initState() {
    super.initState();
    final memory = widget.memory;
    final location = memory?['location'] as Map?;
    _locating = location != null;
    _version = memory?['version'] as int?;
    _body = TextEditingController(text: memory?['body'] as String?);
    _lat = TextEditingController(text: location?['latitude']?.toString());
    _lon = TextEditingController(text: location?['longitude']?.toString());
    _place = TextEditingController(text: location?['place_name'] as String?);
    _attachments = [
      for (final media in (memory?['media'] as List? ?? []))
        _DraftAttachment(
          label: (media['mime_type'] as String).startsWith('video/')
              ? 'Video'
              : 'Image',
          id: media['id'] as String,
          saved: media as Map<String, dynamic>,
        ),
    ];
  }

  @override
  void dispose() {
    _cancel?.cancel();
    for (final controller in [_body, _lat, _lon, _place]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _pick() async {
    try {
      final files = await openFiles(
        acceptedTypeGroups: const [
          XTypeGroup(
            label: 'Photos and videos',
            extensions: ['jpg', 'jpeg', 'png', 'webp', 'mp4'],
            uniformTypeIdentifiers: [
              'public.jpeg',
              'public.png',
              'org.webmproject.webp',
              'public.mpeg-4',
            ],
          ),
        ],
      );
      if (!mounted) return;
      setState(() {
        _attachments.addAll(
          files.map((file) => _DraftAttachment(label: file.name, file: file)),
        );
      });
    } catch (error) {
      if (mounted) setState(() => _error = contentError(error));
    }
  }

  Future<void> _choosePlace() async {
    FocusScope.of(context).unfocus();
    final latitude = double.tryParse(_lat.text);
    final longitude = double.tryParse(_lon.text);
    final valid =
        latitude != null &&
        longitude != null &&
        latitude.abs() <= 90 &&
        longitude.abs() <= 180;
    final point = await pickPlace(
      context,
      widget.space,
      current: valid ? (latitude: latitude, longitude: longitude) : null,
    );
    if (point == null || !mounted) return;
    // Six decimals are about ten centimeters. A map moved past the date line
    // can report a longitude beyond 180.
    final wrapped = (point.longitude + 180) % 360 - 180;
    _lat.text = point.latitude.toStringAsFixed(6);
    _lon.text = wrapped.toStringAsFixed(6);
  }

  Map<String, dynamic>? _location() {
    if (_lat.text.trim().isEmpty &&
        _lon.text.trim().isEmpty &&
        _place.text.trim().isEmpty) {
      return null;
    }
    final latitude = double.tryParse(_lat.text);
    final longitude = double.tryParse(_lon.text);
    if (latitude == null ||
        longitude == null ||
        !latitude.isFinite ||
        !longitude.isFinite ||
        latitude.abs() > 90 ||
        longitude.abs() > 180) {
      throw const FormatException('Enter a valid latitude and longitude.');
    }
    return {
      'latitude': latitude,
      'longitude': longitude,
      'place_name': _place.text.trim().isEmpty ? null : _place.text.trim(),
    };
  }

  Future<void> _save() async {
    final cancel = CancelToken();
    setState(() {
      _cancel = cancel;
      _error = null;
      _progress = null;
      _uploading = _attachments.any((attachment) => attachment.id == null);
    });
    try {
      final location = _location();
      final body = _body.text.trim();
      if (location == null && body.isEmpty && _attachments.isEmpty) {
        throw const FormatException('Add a note, location, or media file.');
      }
      final api = ref.read(contentApiProvider);
      for (final attachment in _attachments) {
        if (attachment.id != null) continue;
        attachment.id = await api.upload(
          widget.space,
          attachment.file!,
          cancel,
          (sent, total) {
            if (mounted && total > 0) setState(() => _progress = sent / total);
          },
        );
      }
      if (cancel.isCancelled) return;
      if (mounted) {
        setState(() {
          _progress = null;
          _uploading = false;
        });
      }
      await api.save(widget.space, widget.memory?['id'] as String?, {
        'body': body,
        'location': location,
        'media_ids': _attachments.map((attachment) => attachment.id!).toList(),
        if (_version != null) 'version': _version,
      });
      if (!mounted) return;
      ref.read(contentRevisionProvider.notifier).bump();
      Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = contentError(error);
          _conflict =
              error is DioException && error.response?.statusCode == 409;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _cancel = null;
          _progress = null;
          _uploading = false;
        });
      }
    }
  }

  Future<void> _rebase() async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Keep your draft?'),
        content: const Text(
          'Use the current version so saving can replace the other edit.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Keep draft'),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    setState(() => _reloading = true);
    try {
      final current = await ref
          .read(contentApiProvider)
          .getItem(widget.space, widget.memory!['id'] as String);
      if (mounted) {
        setState(() {
          _version = current['version'] as int;
          _conflict = false;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = contentError(error));
    } finally {
      if (mounted) setState(() => _reloading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: CherryMilk.authentication(Theme.of(context)),
    child: Builder(builder: _page),
  );

  Widget _page(BuildContext context) {
    final busy = _cancel != null || _reloading;
    return Scaffold(
      appBar: PageBar(
        title: widget.memory == null ? 'New memory' : 'Edit memory',
        leading: IconButton(
          tooltip: 'Close',
          style: roundButtonStyle(context),
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    children: [
                      if (_attachments.isEmpty)
                        _addMedia(context, busy)
                      else
                        _mediaGrid(context, busy),
                      const SizedBox(height: 12),
                      _field(
                        context,
                        controller: _body,
                        label: 'Write a note',
                        enabled: !busy,
                        minLines: 4,
                        maxLines: 8,
                        maxLength: 20000,
                      ),
                      const SizedBox(height: 12),
                      if (_locating)
                        ..._locationFields(context, busy)
                      else
                        _addLocation(context, busy),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_error case final error?) InlineError(error),
                      if (_conflict)
                        TextButton(
                          onPressed: busy ? null : _rebase,
                          child: const Text('Use current version'),
                        ),
                      if (_uploading) ...[
                        LinearProgressIndicator(
                          value: _progress,
                          borderRadius: BorderRadius.circular(2),
                          semanticsLabel: 'Uploading',
                        ),
                        TextButton(
                          onPressed: () => _cancel?.cancel(),
                          child: const Text('Cancel upload'),
                        ),
                      ],
                      PrimaryAction(
                        label: _error == null ? 'Save memory' : 'Retry save',
                        icon: Icons.check_rounded,
                        busy: busy,
                        onPressed: _conflict ? null : _save,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _addMedia(BuildContext context, bool busy) {
    final theme = Theme.of(context);
    return _panel(
      context,
      onTap: busy ? null : _pick,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 44),
        child: Column(
          children: [
            Icon(
              Icons.add_photo_alternate_outlined,
              size: 40,
              color: CherryMilk.accent(context),
            ),
            const SizedBox(height: 12),
            Text(
              'Add photos or videos',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
          ],
        ),
      ),
    );
  }

  /// The same three columns as Space, ending with a tile that adds more.
  Widget _mediaGrid(BuildContext context, bool busy) => GridView.count(
    crossAxisCount: 3,
    mainAxisSpacing: 12,
    crossAxisSpacing: 12,
    shrinkWrap: true,
    primary: false,
    padding: EdgeInsets.zero,
    children: [
      for (final attachment in _attachments) _mediaTile(attachment, busy),
      SquircleClip(
        child: Material(
          color: CherryMilk.panel(context),
          child: IconButton(
            tooltip: 'Add photos or videos',
            onPressed: busy ? null : _pick,
            icon: const Icon(Icons.add_rounded, size: 32),
          ),
        ),
      ),
    ],
  );

  Widget _mediaTile(_DraftAttachment attachment, bool busy) {
    final colors = Theme.of(context).colorScheme;
    return Stack(
      fit: StackFit.expand,
      children: [
        Semantics(
          image: true,
          label: attachment.label,
          child: SquircleClip(
            child: ColoredBox(
              color: colors.surfaceContainerHighest,
              child: _preview(attachment),
            ),
          ),
        ),
        Align(
          alignment: Alignment.topRight,
          child: IconButton(
            tooltip: 'Remove attachment',
            padding: EdgeInsets.zero,
            onPressed: busy
                ? null
                : () => setState(() => _attachments.remove(attachment)),
            icon: Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: colors.surface,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.close_rounded,
                size: 18,
                color: colors.onSurface,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _addLocation(BuildContext context, bool busy) => _row(
    context,
    icon: Icons.place_outlined,
    label: 'Add a location',
    trailing: Icons.add_rounded,
    onTap: busy ? null : () => setState(() => _locating = true),
  );

  Widget _row(
    BuildContext context, {
    required IconData icon,
    required String label,
    required IconData trailing,
    required VoidCallback? onTap,
  }) {
    final theme = Theme.of(context);
    return _panel(
      context,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(icon, color: CherryMilk.accent(context)),
            const SizedBox(width: 12),
            Expanded(child: Text(label, style: theme.textTheme.titleMedium)),
            Icon(trailing, color: theme.colorScheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }

  List<Widget> _locationFields(BuildContext context, bool busy) {
    Widget coordinate(
      TextEditingController controller,
      String label,
      String prefix,
    ) => _field(
      context,
      controller: controller,
      label: label,
      prefix: prefix,
      enabled: !busy,
      keyboardType: const TextInputType.numberWithOptions(
        decimal: true,
        signed: true,
      ),
    );
    final latitude = coordinate(_lat, 'Latitude', 'Lat ');
    final longitude = coordinate(_lon, 'Longitude', 'Long ');
    return [
      _row(
        context,
        icon: Icons.map_outlined,
        label: 'Choose on the map',
        trailing: Icons.chevron_right_rounded,
        onTap: busy ? null : _choosePlace,
      ),
      const SizedBox(height: 12),
      _field(
        context,
        controller: _place,
        label: 'Place name',
        enabled: !busy,
        maxLength: 240,
      ),
      const SizedBox(height: 12),
      LayoutBuilder(
        builder: (context, constraints) {
          // Side by side only if a full coordinate and the padding fit in half.
          // Scales the font size itself, since Android enlarges big sizes less.
          final needed = MediaQuery.textScalerOf(context).scale(16) * 8 + 40;
          return (constraints.maxWidth - 12) / 2 < needed
              ? Column(
                  children: [latitude, const SizedBox(height: 12), longitude],
                )
              : Row(
                  children: [
                    Expanded(child: latitude),
                    const SizedBox(width: 12),
                    Expanded(child: longitude),
                  ],
                );
        },
      ),
    ];
  }

  Widget _panel(
    BuildContext context, {
    required VoidCallback? onTap,
    required Widget child,
  }) => Semantics(
    button: true,
    child: Material(
      color: CherryMilk.panel(context),
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: child),
    ),
  );

  Widget _field(
    BuildContext context, {
    required TextEditingController controller,
    required String label,

    /// Names a short value once it replaces the label.
    String? prefix,
    required bool enabled,
    int? minLines,
    int maxLines = 1,
    int? maxLength,
    TextInputType? keyboardType,
  }) => Semantics(
    label: label,
    child: ListenableBuilder(
      listenable: controller,
      builder: (context, _) => TextField(
        controller: controller,
        enabled: enabled,
        minLines: minLines,
        maxLines: maxLines,
        maxLength: maxLength,
        keyboardType: keyboardType,
        textCapitalization: TextCapitalization.sentences,
        buildCounter: _counter,
        decoration: InputDecoration(
          fillColor: CherryMilk.panel(context),
          prefixText: controller.text.isEmpty ? null : prefix,
          prefixStyle: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          hint: ExcludeSemantics(
            child: Text(
              label,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    ),
  );

  /// Shows the counter only near the limit.
  Widget? _counter(
    BuildContext context, {
    required int currentLength,
    required bool isFocused,
    required int? maxLength,
  }) => maxLength == null || currentLength < maxLength * 0.9
      ? null
      : Text('$currentLength / $maxLength');

  Widget _preview(_DraftAttachment attachment) {
    const placeholder = Icon(Icons.image_outlined);
    return switch (attachment) {
      _DraftAttachment(saved: final asset?) => MemoryMedia(
        space: widget.space,
        asset: asset,
        controls: MediaControls.none,
      ),
      _DraftAttachment(preview: final bytes?) => FutureBuilder(
        future: bytes,
        builder: (context, snapshot) => snapshot.hasData
            ? Image.memory(
                snapshot.data!,
                fit: BoxFit.cover,
                cacheWidth: 480,
                errorBuilder: (_, _, _) => placeholder,
              )
            : placeholder,
      ),
      _ => const Icon(Icons.videocam_outlined),
    };
  }
}
