import 'dart:io';

import 'package:flutter/material.dart';

import '../data/book_repository.dart';
import '../models/book.dart';
import '../services/cover_service.dart';
import '../services/pdf_import_service.dart';
import '../widgets/liquid_widgets.dart';
import 'add_book_sheet.dart';
import 'pdf_reader_screen.dart';

const _coverPalette = [
  Color(0xFF6D4C41),
  Color(0xFF3E5C76),
  Color(0xFF5B7B6A),
  Color(0xFF8E5A75),
  Color(0xFF7A6A4F),
  Color(0xFF4A4E69),
];

/// Picks a placeholder cover colour from the title. Uses a fixed sum instead
/// of String.hashCode, so the colour stays the same between app launches.
Color _coverColorFor(String title) {
  final sum = title.codeUnits.fold<int>(0, (a, b) => a + b);
  return _coverPalette[sum % _coverPalette.length];
}

class BookshelfScreen extends StatefulWidget {
  const BookshelfScreen({super.key});

  @override
  State<BookshelfScreen> createState() => _BookshelfScreenState();
}

class _BookshelfScreenState extends State<BookshelfScreen> {
  static const _filters = ['All', 'Reading', 'PDFs', 'Physical'];

  final BookRepository _repository = BookRepository();
  final CoverService _covers = CoverService();

  String _selectedFilter = 'All';
  bool _isImporting = false;
  bool _loading = true;
  List<Book> _books = const [];

  @override
  void initState() {
    super.initState();
    _loadBooks();
  }

  Future<void> _loadBooks() async {
    try {
      final books = await _repository.getAll();
      if (!mounted) return;
      setState(() {
        _books = books;
        _loading = false;
      });
    } catch (e, st) {
      debugPrint('Load failed: $e\n$st');
      if (!mounted) return;
      setState(() => _loading = false);
      _showMessage('Could not load your books.');
    }
  }

  List<Book> get _filteredBooks {
    switch (_selectedFilter) {
      case 'Reading':
        return _books.where((b) => b.status == ReadingStatus.reading).toList();
      case 'PDFs':
        return _books.where((b) => b.type == BookType.pdf).toList();
      case 'Physical':
        return _books.where((b) => b.type == BookType.physical).toList();
      default:
        return _books;
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  // -------------------------------------------------------------------------
  // Add Book: show the bottom sheet, then run the chosen flow
  // -------------------------------------------------------------------------

  Future<void> _addBook() async {
    if (_isImporting) return;

    final choice = await showModalBottomSheet<AddBookChoice>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => const AddBookSheet(),
    );
    if (choice == null || !mounted) return;

    switch (choice) {
      case AddBookChoice.importPdf:
        await _importPdf();
      case AddBookChoice.physical:
        await _addPhysicalBook();
    }
  }

  Future<void> _importPdf() async {
    setState(() => _isImporting = true);

    ImportedPdf? imported;
    try {
      imported = await PdfImportService().pickAndImportPdf();
    } on PdfImportException catch (e) {
      _showMessage(e.message);
    } catch (e, st) {
      debugPrint('Import failed: $e\n$st');
      _showMessage('Could not import the PDF.');
    }

    if (!mounted) return;
    setState(() => _isImporting = false);

    if (imported == null) return; // cancelled, or failed (message shown)

    final now = DateTime.now();
    final book = Book(
      id: now.millisecondsSinceEpoch.toString(),
      title: imported.title,
      author: 'Local PDF',
      type: BookType.pdf,
      status: ReadingStatus.reading,
      filePath: imported.localPath,
      currentPage: 1,
      totalPages: 0,
      lastReadAt: now,
    );

    try {
      await _repository.insert(book);
    } catch (e, st) {
      debugPrint('Insert failed: $e\n$st');
      _showMessage('Could not save the book.');
      return;
    }

    if (!mounted) return;
    setState(() => _books = [book, ..._books]);
    await _openReader(book);
  }

  Future<void> _addPhysicalBook() async {
    // Open the form. It sends back a PhysicalBookDraft, or null if cancelled.
    final draft = await Navigator.of(context).push<PhysicalBookDraft>(
      MaterialPageRoute(builder: (_) => const PhysicalBookForm()),
    );
    if (draft == null || !mounted) return;

    final now = DateTime.now();
    final id = now.millisecondsSinceEpoch.toString();

    try {
      // Copy the cover into the app folder, if the user picked one.
      String? coverPath;
      final temp = draft.tempCoverPath;
      if (temp != null) {
        coverPath = await _covers.saveCover(id, temp);
      }

      final book = Book(
        id: id,
        title: draft.title,
        author: draft.author,
        type: BookType.physical,
        status: ReadingStatus.toRead,
        coverPath: coverPath,
        lastReadAt: now,
      );

      await _repository.insert(book);

      if (!mounted) return;
      setState(() => _books = [book, ..._books]);
      _showMessage('"${book.title}" added to your shelf.');
    } catch (e, st) {
      debugPrint('Physical book save failed: $e\n$st');
      _showMessage('Could not save the physical book.');
    }
  }

  // -------------------------------------------------------------------------
  // Opening and editing books
  // -------------------------------------------------------------------------

  Future<void> _openBook(Book book) async {
    if (book.type == BookType.physical) {
      _showMessage(
        '"${book.title}" is a physical book. Long-press to remove it.',
      );
      return;
    }

    final path = book.filePath;
    if (path == null) {
      _showMessage('${book.title} has no PDF attached.');
      return;
    }
    if (!File(path).existsSync()) {
      _showMessage('The PDF for "${book.title}" is no longer on this device.');
      return;
    }
    await _openReader(book);
  }

  Future<void> _openReader(Book book) async {
    final id = book.id;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PdfReaderScreen(
          title: book.title,
          filePath: book.filePath!,
          initialPage: book.currentPage > 0 ? book.currentPage : 1,
          onDocumentReady: (pages) => _saveProgress(id, totalPages: pages),
          onPageChanged: (page) => _saveProgress(id, currentPage: page),
        ),
      ),
    );

    // Reload so the shelf shows the latest progress and order.
    if (!mounted) return;
    await _loadBooks();
  }

  Future<void> _saveProgress(
    String id, {
    int? currentPage,
    int? totalPages,
  }) async {
    try {
      await _repository.updateProgress(
        id,
        currentPage: currentPage,
        totalPages: totalPages,
      );
    } catch (e, st) {
      debugPrint('Progress save failed: $e\n$st');
    }
  }

  Future<void> _confirmDelete(Book book) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove book?'),
        content: Text('"${book.title}" will be removed from your shelf.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await _repository.delete(book);
      await _loadBooks();
    } catch (e, st) {
      debugPrint('Delete failed: $e\n$st');
      _showMessage('Could not remove the book.');
    }
  }

  // -------------------------------------------------------------------------
  // Screen layout
  // -------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return LiquidBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          title: Text(
            'Marginalia',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
        floatingActionButton: _AddBookButton(
          importing: _isImporting,
          onPressed: _isImporting ? null : _addBook,
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              SizedBox(
                height: 52,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  scrollDirection: Axis.horizontal,
                  itemCount: _filters.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final label = _filters[index];
                    return _FilterChip(
                      label: label,
                      selected: _selectedFilter == label,
                      onTap: () => setState(() => _selectedFilter = label),
                    );
                  },
                ),
              ),
              Expanded(child: _buildBody()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_books.isEmpty) {
      return const _EmptyShelf();
    }

    final books = _filteredBooks;
    if (books.isEmpty) {
      return Center(
        child: Text(
          'No books in this filter yet.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        childAspectRatio: 0.66,
        crossAxisSpacing: 14,
        mainAxisSpacing: 14,
      ),
      itemCount: books.length,
      itemBuilder: (context, index) {
        final book = books[index];
        return _BookCard(
          book: book,
          onTap: () => _openBook(book),
          onLongPress: () => _confirmDelete(book),
        );
      },
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return GlassCard(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      blur: 12,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      tint: selected ? theme.colorScheme.primary.withValues(alpha: 0.30) : null,
      child: Text(
        label,
        style: theme.textTheme.labelLarge?.copyWith(
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
    );
  }
}

class _AddBookButton extends StatelessWidget {
  final bool importing;
  final VoidCallback? onPressed;

  const _AddBookButton({required this.importing, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return GlassCard(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(30),
      blur: 20,
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
      tint: theme.colorScheme.primary.withValues(alpha: 0.28),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          importing
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.add),
          const SizedBox(width: 10),
          Text(
            importing ? 'Importing...' : 'Add Book',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyShelf extends StatelessWidget {
  const _EmptyShelf();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: GlassCard(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.auto_stories_outlined,
                size: 56,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(height: 16),
              Text(
                'Your shelf is empty',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Tap "Add Book" to import a PDF or add a physical book.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BookCard extends StatelessWidget {
  final Book book;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const _BookCard({
    required this.book,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final coverPath = book.coverPath;
    final hasCover = coverPath != null && File(coverPath).existsSync();

    return GlassCard(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(24),
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: hasCover
                ? Image.file(File(coverPath), fit: BoxFit.cover)
                : _CoverPlaceholder(book: book),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  book.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  book.author,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
                if (book.type == BookType.pdf && book.totalPages > 0) ...[
                  const SizedBox(height: 8),
                  LinearProgressIndicator(value: book.progress, minHeight: 4),
                  const SizedBox(height: 4),
                  Text(
                    '${book.currentPage} / ${book.totalPages}',
                    style: theme.textTheme.labelSmall,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CoverPlaceholder extends StatelessWidget {
  final Book book;

  const _CoverPlaceholder({required this.book});

  @override
  Widget build(BuildContext context) {
    final color = _coverColorFor(book.title);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color, color.withValues(alpha: 0.55)],
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              book.type == BookType.pdf
                  ? Icons.picture_as_pdf_outlined
                  : Icons.menu_book_outlined,
              size: 34,
              color: Colors.white.withValues(alpha: 0.92),
            ),
            const SizedBox(height: 10),
            Text(
              book.title,
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
