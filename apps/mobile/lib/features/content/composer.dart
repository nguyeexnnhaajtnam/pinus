import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pinus_mobile/app/squircle.dart';
import 'package:pinus_mobile/app/widgets.dart';
import 'package:pinus_mobile/features/content/content_api.dart';
import 'package:pinus_mobile/features/content/memory_media.dart';

Future<bool?> showComposer(
  BuildContext context,
  String space, {
  Map<String, dynamic>? memory,
}) => showModalBottomSheet<bool>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (context) => _Composer(space, memory),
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
  Widget build(BuildContext context) {
    final busy = _cancel != null || _reloading;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              children: [
                Text(
                  widget.memory == null ? 'New memory' : 'Edit memory',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 16),
                for (final attachment in _attachments)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: _preview(attachment),
                    title: Text(
                      attachment.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: IconButton(
                      tooltip: 'Remove attachment',
                      icon: const Icon(Icons.close),
                      onPressed: busy
                          ? null
                          : () =>
                                setState(() => _attachments.remove(attachment)),
                    ),
                  ),
                if (_attachments.isNotEmpty) const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: busy ? null : _pick,
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                  label: const Text('Select photos or videos'),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _body,
                  enabled: !busy,
                  minLines: 3,
                  maxLines: 6,
                  maxLength: 20000,
                  buildCounter: _counter,
                  decoration: const InputDecoration(
                    labelText: 'Note',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Location (optional)',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _place,
                  enabled: !busy,
                  maxLength: 240,
                  buildCounter: _counter,
                  decoration: const InputDecoration(labelText: 'Place name'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: _coordinate(_lat, 'Latitude', busy)),
                    const SizedBox(width: 12),
                    Expanded(child: _coordinate(_lon, 'Longitude', busy)),
                  ],
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_error case final error?) InlineError(error),
                  if (_conflict)
                    TextButton(
                      onPressed: busy ? null : _rebase,
                      child: const Text('Use current version'),
                    ),
                  if (busy)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: LinearProgressIndicator(
                        value: _progress,
                        semanticsLabel: _uploading ? 'Uploading' : 'Saving',
                      ),
                    ),
                  if (_uploading)
                    TextButton(
                      onPressed: () => _cancel?.cancel(),
                      child: const Text('Cancel upload'),
                    ),
                  FilledButton(
                    onPressed: busy || _conflict ? null : _save,
                    child: Text(_error == null ? 'Save memory' : 'Retry save'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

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
    return SizedBox.square(
      dimension: 48,
      child: SquircleClip(
        child: switch (attachment) {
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
                    cacheWidth: 144,
                    errorBuilder: (_, _, _) => placeholder,
                  )
                : placeholder,
          ),
          _ => const Icon(Icons.videocam_outlined),
        },
      ),
    );
  }

  Widget _coordinate(
    TextEditingController controller,
    String label,
    bool busy,
  ) => TextField(
    controller: controller,
    enabled: !busy,
    keyboardType: const TextInputType.numberWithOptions(
      decimal: true,
      signed: true,
    ),
    decoration: InputDecoration(labelText: label),
  );
}
