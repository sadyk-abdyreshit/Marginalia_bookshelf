import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/cover_service.dart';
import '../widgets/liquid_widgets.dart';

/// Which option the user picked in the bottom sheet.
enum AddBookChoice { importPdf, physical }

/// The data the form sends back to the shelf.
class PhysicalBookDraft {
  final String title;
  final String author;
  final String? tempCoverPath;

  const PhysicalBookDraft({
    required this.title,
    required this.author,
    this.tempCoverPath,
  });
}

// ---------------------------------------------------------------------------
// The bottom sheet with two choices
// ---------------------------------------------------------------------------

class AddBookSheet extends StatelessWidget {
  const AddBookSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: GlassCard(
          borderRadius: BorderRadius.circular(28),
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Add a book',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 16),
              _OptionTile(
                icon: Icons.picture_as_pdf_outlined,
                title: 'Import PDF',
                subtitle: 'Read a PDF file from your phone',
                onTap: () => Navigator.of(context).pop(AddBookChoice.importPdf),
              ),
              const SizedBox(height: 12),
              _OptionTile(
                icon: Icons.menu_book_outlined,
                title: 'Physical book',
                subtitle: 'A paper book you own, with a cover photo',
                onTap: () => Navigator.of(context).pop(AddBookChoice.physical),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OptionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _OptionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return GlassCard(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Icon(icon, size: 30, color: theme.colorScheme.primary),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(subtitle, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          const Icon(Icons.chevron_right),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// The form for a physical book
// ---------------------------------------------------------------------------

class PhysicalBookForm extends StatefulWidget {
  const PhysicalBookForm({super.key});

  @override
  State<PhysicalBookForm> createState() => _PhysicalBookFormState();
}

class _PhysicalBookFormState extends State<PhysicalBookForm> {
  final _titleController = TextEditingController();
  final _authorController = TextEditingController();
  final _covers = CoverService();

  String? _coverPath;
  String? _titleError;
  bool _busy = false;

  @override
  void dispose() {
    _titleController.dispose();
    _authorController.dispose();
    super.dispose();
  }

  Future<void> _pickCover(ImageSource source) async {
    setState(() => _busy = true);
    try {
      final path = await _covers.pickCover(source);
      if (!mounted) return;
      if (path != null) {
        setState(() => _coverPath = path);
      }
    } catch (e, st) {
      debugPrint('Cover pick failed: $e\n$st');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the camera or gallery.')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _save() {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      setState(() => _titleError = 'Please enter a title.');
      return;
    }

    final author = _authorController.text.trim();
    Navigator.of(context).pop(
      PhysicalBookDraft(
        title: title,
        author: author.isEmpty ? 'Unknown author' : author,
        tempCoverPath: _coverPath,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LiquidBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          title: const Text('Physical book'),
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _CoverPreview(path: _coverPath),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _PillButton(
                      icon: Icons.photo_camera_outlined,
                      label: 'Camera',
                      onTap: _busy
                          ? null
                          : () => _pickCover(ImageSource.camera),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _PillButton(
                      icon: Icons.photo_library_outlined,
                      label: 'Gallery',
                      onTap: _busy
                          ? null
                          : () => _pickCover(ImageSource.gallery),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              GlassCard(
                child: Column(
                  children: [
                    TextField(
                      controller: _titleController,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        labelText: 'Title',
                        errorText: _titleError,
                        border: InputBorder.none,
                      ),
                      onChanged: (_) {
                        if (_titleError != null) {
                          setState(() => _titleError = null);
                        }
                      },
                    ),
                    const Divider(),
                    TextField(
                      controller: _authorController,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Author (optional)',
                        border: InputBorder.none,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _busy ? null : _save,
                child: const Text('Save book'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CoverPreview extends StatelessWidget {
  final String? path;

  const _CoverPreview({required this.path});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AspectRatio(
      aspectRatio: 2 / 3,
      child: GlassCard(
        padding: EdgeInsets.zero,
        borderRadius: BorderRadius.circular(24),
        child: path != null
            ? Image.file(File(path!), fit: BoxFit.cover)
            : Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.menu_book_outlined,
                      size: 48,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'No cover photo yet',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _PillButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const _PillButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [Icon(icon), const SizedBox(width: 8), Text(label)],
      ),
    );
  }
}
