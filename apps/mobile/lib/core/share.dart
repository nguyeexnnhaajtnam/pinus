import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

/// Opens the system share sheet with a text. An iPad points the sheet at the
/// given area.
final shareTextProvider = Provider<Future<void> Function(String, Rect?)>(
  (ref) =>
      (text, origin) => SharePlus.instance.share(
        ShareParams(text: text, sharePositionOrigin: origin),
      ),
);
