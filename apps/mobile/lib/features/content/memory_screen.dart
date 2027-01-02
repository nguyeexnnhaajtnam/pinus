import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pinus_mobile/app/cherry_milk.dart';
import 'package:pinus_mobile/app/widgets.dart';
import 'package:pinus_mobile/features/auth/auth_form.dart';
import 'package:pinus_mobile/features/content/composer.dart';
import 'package:pinus_mobile/features/content/content_api.dart';
import 'package:pinus_mobile/features/content/media_viewer.dart';
import 'package:pinus_mobile/features/space/space_state.dart';

/// Opens a memory, fetching it first when the caller only has its ID.
Future<void> openMemory(
  BuildContext context,
  String space,
  String id, {
  Map<String, dynamic>? row,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (context) => MemoryScreen(space: space, id: id, row: row),
  ),
);

List<Map<String, dynamic>> memoryMedia(Map<String, dynamic> row) =>
    (row['media'] as List? ?? const []).cast<Map<String, dynamic>>();

String? memoryDate(BuildContext context, Map<String, dynamic> row) {
  final created = DateTime.tryParse(row['created_at'] as String? ?? '');
  return created == null
      ? null
      : MaterialLocalizations.of(context).formatFullDate(created.toLocal());
}

/// The heading a memory falls under: today, the last seven days, or its month.
String? memoryPeriod(
  BuildContext context,
  Map<String, dynamic> row,
  DateTime now,
) {
  final created = DateTime.tryParse(
    row['created_at'] as String? ?? '',
  )?.toLocal();
  if (created == null) return null;
  if (!created.isBefore(DateTime(now.year, now.month, now.day))) return 'Today';
  if (!created.isBefore(DateTime(now.year, now.month, now.day - 6))) {
    return 'This week';
  }
  return MaterialLocalizations.of(context).formatMonthYear(created);
}

String? placeLabel(Map? location) => location == null
    ? null
    : location['place_name'] as String? ??
          '${location['latitude']}, ${location['longitude']}';

class PlaceLine extends StatelessWidget {
  const PlaceLine(this.place, {super.key});
  final String place;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    return Row(
      children: [
        Icon(Icons.place_outlined, size: 18, color: color),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            place,
            style: theme.textTheme.bodyMedium?.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}

/// Who added the memory, and when.
class _Byline extends StatelessWidget {
  const _Byline({required this.author, required this.date});
  final Member? author;
  final String? date;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final when = date == null
        ? null
        : Text(
            date!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          );
    final author = this.author;
    if (author == null) return when ?? const SizedBox.shrink();
    return MergeSemantics(
      child: Row(
        children: [
          PersonAvatar(author.name, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  author.isMe ? 'You' : author.name,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                ?when,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A button label that shrinks instead of breaking inside the word.
class _OneLine extends StatelessWidget {
  const _OneLine(this.text);
  final String text;

  @override
  Widget build(BuildContext context) =>
      FittedBox(fit: BoxFit.scaleDown, child: Text(text));
}

class MemoryScreen extends ConsumerStatefulWidget {
  const MemoryScreen({
    super.key,
    required this.space,
    required this.id,
    this.row,
  });
  final String space;
  final String id;
  final Map<String, dynamic>? row;

  @override
  ConsumerState<MemoryScreen> createState() => _MemoryScreenState();
}

class _MemoryScreenState extends ConsumerState<MemoryScreen> {
  late Map<String, dynamic>? _row = widget.row;
  String? _error;
  bool _working = false;

  @override
  void initState() {
    super.initState();
    if (_row == null) _load();
  }

  Future<void> _load() async {
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final row = await ref
          .read(contentApiProvider)
          .getItem(widget.space, widget.id);
      if (mounted) setState(() => _row = row);
    } catch (error) {
      if (mounted) setState(() => _error = contentError(error));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _edit() async {
    final saved = await showComposer(context, widget.space, memory: _row);
    if (mounted && saved == true) await _load();
  }

  Future<void> _delete() async {
    final confirmed = await confirm(
      context,
      'Delete this memory?',
      message: 'It will be removed for both of you.',
      action: 'Delete',
      destructive: true,
    );
    if (!mounted || !confirmed) return;
    setState(() => _working = true);
    try {
      await ref
          .read(contentApiProvider)
          .delete(widget.space, widget.id, _row!['version'] as int);
      if (!mounted) return;
      ref.read(contentRevisionProvider.notifier).bump();
      Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(contentError(error)),
          action: SnackBarAction(label: 'Refresh', onPressed: _refresh),
        ),
      );
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  void _refresh() {
    if (!mounted) return;
    ref.read(contentRevisionProvider.notifier).bump();
    _load();
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: CherryMilk.authentication(Theme.of(context)),
    child: Builder(builder: _page),
  );

  Widget _page(BuildContext context) {
    final row = _row;
    final date = row == null ? null : memoryDate(context, row);
    return Scaffold(
      appBar: const PageBar(title: 'Memory', leading: RoundBackButton()),
      body: _error != null
          ? Center(
              child: StatusView(
                icon: Icons.cloud_off_outlined,
                title: 'This memory could not be opened',
                message: _error,
                onRetry: _load,
              ),
            )
          : row == null
          ? const Center(
              child: CircularProgressIndicator(
                semanticsLabel: 'Loading memory',
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                if (memoryMedia(row) case final media
                    when media.isNotEmpty) ...[
                  MediaPager(space: widget.space, media: media),
                  const SizedBox(height: 12),
                ],
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Byline(
                        author: ref
                            .watch(membersProvider(widget.space))
                            .value
                            ?.where((member) => member.id == row['created_by'])
                            .firstOrNull,
                        date: date,
                      ),
                      if (row['body'] case final String body) ...[
                        const SizedBox(height: 16),
                        SelectableText(
                          body,
                          style: Theme.of(context).textTheme.bodyLarge,
                        ),
                      ],
                      if (placeLabel(row['location'] as Map?)
                          case final place?) ...[
                        const SizedBox(height: 12),
                        PlaceLine(place),
                      ],
                    ],
                  ),
                ),
              ],
            ),
      bottomNavigationBar: row == null || _error != null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _working ? null : _edit,
                        icon: const Icon(Icons.edit_outlined),
                        label: const _OneLine('Edit'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextButton.icon(
                        style: CherryMilk.destructive(context).copyWith(
                          backgroundColor: WidgetStatePropertyAll(
                            Theme.of(
                              context,
                            ).colorScheme.error.withValues(alpha: 0.1),
                          ),
                          shape: const WidgetStatePropertyAll(StadiumBorder()),
                          minimumSize: const WidgetStatePropertyAll(
                            Size(48, 52),
                          ),
                          textStyle: Theme.of(
                            context,
                          ).outlinedButtonTheme.style?.textStyle,
                        ),
                        onPressed: _working ? null : _delete,
                        icon: const Icon(Icons.delete_outline),
                        label: const _OneLine('Delete'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
