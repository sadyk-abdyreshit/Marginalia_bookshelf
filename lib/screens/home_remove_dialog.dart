import 'package:flutter/material.dart';

/// Asks before taking a book off the Home shelf. The PDF is not deleted.
Future<bool> confirmRemoveFromHome(BuildContext context, String title) async {
  final russian = Localizations.localeOf(context).languageCode == 'ru';

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(russian ? 'Убрать с главной?' : 'Remove from Home?'),
      content: Text(
        russian
            ? '«$title» исчезнет с главной. Файл останется в разделе PDF.'
            : '"$title" will leave Home. The file stays in PDFs.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(russian ? 'Отмена' : 'Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(russian ? 'Убрать' : 'Remove'),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}
