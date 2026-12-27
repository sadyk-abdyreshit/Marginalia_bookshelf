import 'dart:io';

import 'package:flutter/material.dart';

import '../services/reader_prefs.dart';

/// The panel with page direction, scroll speed and colour mode.
void showReaderSettings(
  BuildContext context, {
  required ReaderPrefs prefs,
  required ValueChanged<ReaderPrefs> onChanged,
}) {
  var current = prefs;
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheetState) {
        void apply(ReaderPrefs next) {
          setSheetState(() => current = next);
          onChanged(next);
        }

        final title = Theme.of(ctx).textTheme.titleSmall;
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Page flipping', style: title),
                const SizedBox(height: 8),
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: false,
                      icon: Icon(Icons.swap_vert),
                      label: Text('Vertical'),
                    ),
                    ButtonSegment(
                      value: true,
                      icon: Icon(Icons.swap_horiz),
                      label: Text('Horizontal'),
                    ),
                  ],
                  selected: {current.horizontal},
                  onSelectionChanged: (s) =>
                      apply(current.copyWith(horizontal: s.first)),
                ),
                const SizedBox(height: 20),
                Text('Scroll speed (vertical)', style: title),
                const SizedBox(height: 8),
                SegmentedButton<ReaderScrollSpeed>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: ReaderScrollSpeed.normal,
                      label: Text('Normal'),
                    ),
                    ButtonSegment(
                      value: ReaderScrollSpeed.fast,
                      label: Text('Fast'),
                    ),
                    ButtonSegment(
                      value: ReaderScrollSpeed.veryFast,
                      label: Text('Very fast'),
                    ),
                  ],
                  selected: {current.scrollSpeed},
                  onSelectionChanged: (s) =>
                      apply(current.copyWith(scrollSpeed: s.first)),
                ),
                const SizedBox(height: 6),
                Text(
                  'Faster means one flick carries you further. '
                  'To jump many pages, drag the slider at the bottom.',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: 20),
                Text('Color mode', style: title),
                const SizedBox(height: 8),
                SegmentedButton<ReaderColorMode>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: ReaderColorMode.day,
                      icon: Icon(Icons.light_mode_outlined),
                      label: Text('Day'),
                    ),
                    ButtonSegment(
                      value: ReaderColorMode.night,
                      icon: Icon(Icons.dark_mode_outlined),
                      label: Text('Night'),
                    ),
                    ButtonSegment(
                      value: ReaderColorMode.sepia,
                      icon: Icon(Icons.local_cafe_outlined),
                      label: Text('Sepia'),
                    ),
                  ],
                  selected: {current.colorMode},
                  onSelectionChanged: (s) =>
                      apply(current.copyWith(colorMode: s.first)),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

String _formatSize(int bytes) {
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

/// The "About document" window.
Future<void> showAboutDocument(
  BuildContext context, {
  required String title,
  required String path,
  required int pageCount,
  required int currentPage,
  required int highlightCount,
}) async {
  FileStat? stat;
  try {
    final result = await File(path).stat();
    if (result.type != FileSystemEntityType.notFound) stat = result;
  } on FileSystemException catch (e) {
    debugPrint('File info failed: $e');
  }
  if (!context.mounted) return;

  final modified = stat?.modified.toString().split('.').first ?? '-';
  final rows = <String, String>{
    'Name': title,
    'Pages': '$pageCount',
    'Current page': '$currentPage',
    'Highlights': '$highlightCount',
    'Size': stat == null ? '-' : _formatSize(stat.size),
    'Modified': modified,
    'Location': path,
  };

  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('About document'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final row in rows.entries) ...[
              Text(row.key, style: Theme.of(ctx).textTheme.labelMedium),
              SelectableText(row.value),
              const SizedBox(height: 10),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}
