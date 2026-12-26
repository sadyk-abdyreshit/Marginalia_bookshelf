import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../data/book_repository.dart';
import '../models/book.dart';
import '../services/cover_service.dart';
import '../services/pdf_import_service.dart';
import '../services/pdf_scanner.dart';
import '../services/storage_access.dart';
import '../widgets/app_wallpaper.dart';
import '../widgets/liquid_widgets.dart';
import '../widgets/shelf_decor.dart';
import 'add_book_sheet.dart';
import 'pdf_reader_screen.dart';

/// How many books fit on one shelf.
const _booksPerShelf = 4;

const _coverPalette = [
  Color(0xFF6D4C41),
  Color(0xFF3E5C76),
  Color(0xFF5B7B6A),
  Color(0xFF8E5A75),
  Color(0xFF7A6A4F),
  Color(0xFF4A4E69),
];

/// A number made from the title's letters. It stays the same between app
/// launches, so a book always gets the same colour.
int _titleSum(String title) => title.codeUnits.fold<int>(0, (a, b) => a + b);

Color _coverColorFor(String title) =>
    _coverPalette[_titleSum(title) % _coverPalette.length];

/// A PDF is "in progress" once it has been opened and not read to the end.
bool _isInProgress(Book book) =>
    book.type == BookType.pdf &&
    book.totalPages > 0 &&
    book.currentPage < book.totalPages;

class BookshelfScreen extends StatefulWidget {
  const BookshelfScreen({super.key});

  @override
  State<BookshelfScreen> createState() => _BookshelfScreenState();
}

class _BookshelfScreenState extends State<BookshelfScreen>
    with WidgetsBindingObserver {
  final BookRepository _repository = BookRepository();
  final CoverService _covers = CoverService();
  final PdfScanner _scanner = PdfScanner();
  final StorageAccess _storage = StorageAccess();

  /// 0 Home, 1 PDFs, 2 Library, 3 Profile.
  int _tab = 0;
  bool _isImporting = false;
  bool _loading = true;
  List<Book> _books = const [];

  // Phone-wide PDF search.
  bool _hasAccess = false;
  bool _scanning = false;
  bool _scanDone = false;
  List<File> _scanned = const <File>[];
  Map<String, String> _coverFor = const <String, String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadBooks();
    _checkAccessAndScan();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Runs when the user comes back from the "allow access" settings page.
    if (state == AppLifecycleState.resumed) {
      _checkAccessAndScan();
    }
  }

  // -------------------------------------------------------------------------
  // Loading saved books
  // -------------------------------------------------------------------------

  Future<void> _loadBooks() async {
    try {
      final books = await _repository.getAll();
      if (!mounted) return;
      setState(() {
        _books = books;
        _loading = false;
      });
      _fillMissingCovers(); // runs in the background, no await
    } catch (e, st) {
      debugPrint('Load failed: $e\n$st');
      if (!mounted) return;
      setState(() => _loading = false);
      _showMessage('Could not load your books.');
    }
  }

  /// Makes covers for imported PDFs that do not have one yet.
  Future<void> _fillMissingCovers() async {
    for (final book in List<Book>.of(_books)) {
      if (!mounted) return;
      if (book.type != BookType.pdf || book.coverPath != null) continue;

      final path = book.filePath;
      if (path == null || !File(path).existsSync()) continue;

      final cover = await _covers.renderPdfCover(book.id, path);
      if (cover == null || !mounted) continue;

      final updated = book.copyWith(coverPath: cover);
      await _repository.insert(updated); // same id, so it replaces the row
      if (!mounted) return;
      setState(() {
        _books = [for (final b in _books) b.id == book.id ? updated : b];
      });
    }
  }

  Book? _findBook(String id) {
    for (final book in _books) {
      if (book.id == id) return book;
    }
    return null;
  }

  // -------------------------------------------------------------------------
  // Finding PDFs on the phone
  // -------------------------------------------------------------------------

  Future<void> _checkAccessAndScan() async {
    final allowed = await _storage.hasAllFilesAccess();
    if (!mounted) return;
    setState(() => _hasAccess = allowed);
    if (allowed && !_scanDone && !_scanning) {
      _scan();
    }
  }

  Future<void> _requestAccess() async {
    await _storage.requestAllFilesAccess();
    _showMessage('Turn on "Allow access to manage all files", then come back.');
  }

  Future<void> _scan() async {
    if (_scanning) return;
    setState(() => _scanning = true);
    try {
      final files = await _scanner.scan();
      if (!mounted) return;

      // Check which PDFs already have a cover from an earlier run.
      final covers = <String, String>{};
      for (final file in files) {
        final id = scannedBookId(file.path);
        final existing = await _covers.existingPdfCover(id);
        if (existing != null) covers[id] = existing;
      }
      if (!mounted) return;

      setState(() {
        _scanned = files;
        _coverFor = covers;
        _scanDone = true;
      });
      _renderMissingScanCovers(); // runs in the background, no await
    } catch (e, st) {
      debugPrint('Scan failed: $e\n$st');
      _showMessage('Could not search your phone for PDFs.');
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  /// Makes covers for found PDFs one at a time, with short pauses,
  /// so the screen stays responsive.
  Future<void> _renderMissingScanCovers() async {
    for (final file in List<File>.of(_scanned)) {
      if (!mounted) return;
      final id = scannedBookId(file.path);
      if (_coverFor.containsKey(id)) continue;

      final cover = await _covers.renderPdfCover(id, file.path);
      if (cover == null || !mounted) continue;

      setState(() => _coverFor = {..._coverFor, id: cover});
      await Future<void>.delayed(const Duration(milliseconds: 120));
    }
  }

  /// Every PDF to show on the PDFs tab: the ones found on the phone, plus
  /// PDFs imported with the + button.
  List<Book> get _allPdfs {
    final list = <Book>[];

    for (final file in _scanned) {
      final id = scannedBookId(file.path);
      final saved = _findBook(id);
      if (saved != null) {
        list.add(saved.copyWith(coverPath: saved.coverPath ?? _coverFor[id]));
      } else {
        list.add(
          Book(
            id: id,
            title: p.basenameWithoutExtension(file.path),
            author: 'On this phone',
            type: BookType.pdf,
            status: ReadingStatus.toRead,
            filePath: file.path,
            coverPath: _coverFor[id],
            lastReadAt: DateTime.fromMillisecondsSinceEpoch(0),
          ),
        );
      }
    }

    for (final book in _books) {
      if (book.type == BookType.pdf && !isScannedId(book.id)) {
        list.add(book);
      }
    }
    return list;
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  // -------------------------------------------------------------------------
  // Add Book: the + button opens the sheet, then runs the chosen flow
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
    try {
      ImportedPdf? imported;
      try {
        imported = await PdfImportService().pickAndImportPdf();
      } on PdfImportException catch (e) {
        _showMessage(e.message);
        return;
      }
      if (imported == null || !mounted) return; // cancelled

      final now = DateTime.now();
      final id = now.millisecondsSinceEpoch.toString();
      final coverPath = await _covers.renderPdfCover(id, imported.localPath);

      final book = Book(
        id: id,
        title: imported.title,
        author: 'Local PDF',
        type: BookType.pdf,
        status: ReadingStatus.reading,
        coverPath: coverPath,
        filePath: imported.localPath,
        currentPage: 1,
        totalPages: 0,
        lastReadAt: now,
      );

      await _repository.insert(book);
      if (!mounted) return;
      setState(() {
        _books = [book, ..._books];
        _isImporting = false; // stop the spinner before the reader opens
      });
      await _openReader(book);
    } catch (e, st) {
      debugPrint('Import failed: $e\n$st');
      _showMessage('Could not import the PDF.');
    } finally {
      if (mounted) setState(() => _isImporting = false);
    }
  }

  Future<void> _addPhysicalBook() async {
    final draft = await Navigator.of(context).push<PhysicalBookDraft>(
      MaterialPageRoute(builder: (_) => const PhysicalBookForm()),
    );
    if (draft == null || !mounted) return;

    final now = DateTime.now();
    final id = now.millisecondsSinceEpoch.toString();

    try {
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
      _showMessage('"${book.title}" added to your library.');
    } catch (e, st) {
      debugPrint('Physical book save failed: $e\n$st');
      _showMessage('Could not save the physical book.');
    }
  }

  // -------------------------------------------------------------------------
  // Opening, progress and removing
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

    // A PDF from the phone is saved to the database the first time it is
    // opened, so its reading progress is kept.
    if (isScannedId(book.id) && _findBook(book.id) == null) {
      final saved = book.copyWith(lastReadAt: DateTime.now());
      try {
        await _repository.insert(saved);
        if (!mounted) return;
        setState(() => _books = [saved, ..._books]);
      } catch (e, st) {
        debugPrint('Saving phone PDF failed: $e\n$st');
        _showMessage('Could not open "${book.title}".');
        return;
      }
      await _openReader(saved);
      return;
    }

    await _openReader(_findBook(book.id) ?? book);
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

    if (!mounted) return;
    await _loadBooks(); // refresh progress and order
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
    if (isScannedId(book.id)) {
      _showMessage("PDFs from your phone can't be removed from here.");
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove book?'),
        content: Text('"${book.title}" will be removed.'),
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
  // Layout
  // -------------------------------------------------------------------------

  static const _destinations = [
    NavigationDestination(
      icon: Icon(Icons.home_outlined),
      selectedIcon: Icon(Icons.home),
      label: 'Home',
    ),
    NavigationDestination(
      icon: Icon(Icons.picture_as_pdf_outlined),
      selectedIcon: Icon(Icons.picture_as_pdf),
      label: 'PDFs',
    ),
    NavigationDestination(
      icon: Icon(Icons.local_library_outlined),
      selectedIcon: Icon(Icons.local_library),
      label: 'Library',
    ),
    NavigationDestination(
      icon: Icon(Icons.person_outline),
      selectedIcon: Icon(Icons.person),
      label: 'Profile',
    ),
  ];

  ThemeData _navTheme(ThemeData base) => base.copyWith(
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: const Color(0xE61F3129),
      indicatorColor: const Color(0x66F6E7C1),
      labelTextStyle: const WidgetStatePropertyAll(
        TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
      iconTheme: const WidgetStatePropertyAll(
        IconThemeData(color: Colors.white),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AppWallpaper(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          title: const Text(
            'Marginalia',
            style: TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.w700,
              shadows: [Shadow(color: Color(0x88000000), blurRadius: 8)],
            ),
          ),
        ),
        body: SafeArea(top: false, bottom: false, child: _buildTab()),
        floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
        floatingActionButton: _tab == 3
            ? null
            : FloatingActionButton(
                tooltip: 'Add book',
                backgroundColor: const Color(0xFFF6E7C1),
                foregroundColor: const Color(0xFF3E2723),
                onPressed: _isImporting ? null : _addBook,
                child: _isImporting
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.add),
              ),
        bottomNavigationBar: Theme(
          data: _navTheme(theme),
          child: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: _destinations,
          ),
        ),
      ),
    );
  }

  Widget _buildTab() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white),
      );
    }

    switch (_tab) {
      case 0:
        return _shelfList(
          title: 'Continue reading',
          books: _books.where(_isInProgress).toList(),
          emptyIcon: Icons.auto_stories_outlined,
          emptyText: 'Nothing in progress.\nOpen a PDF to start reading.',
        );
      case 1:
        return _pdfsTab();
      case 2:
        return _shelfList(
          title: 'Physical books',
          books: _books.where((b) => b.type == BookType.physical).toList(),
          emptyIcon: Icons.menu_book_outlined,
          emptyText: 'No physical books yet.\nTap + to add one.',
        );
      default:
        return const _ProfilePage();
    }
  }

  Widget _pdfsTab() {
    if (!_hasAccess) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: _AccessPrompt(onAllow: _requestAccess),
        ),
      );
    }

    return Column(
      children: [
        _ScanBar(scanning: _scanning, found: _scanned.length, onRescan: _scan),
        Expanded(
          child: _shelfList(
            title: 'My PDFs',
            books: _allPdfs,
            emptyIcon: Icons.picture_as_pdf_outlined,
            emptyText: _scanDone
                ? 'No PDFs found on your phone.\nTap Rescan to search again.'
                : 'Searching your phone...',
          ),
        ),
      ],
    );
  }

  /// A section title and its shelves, or an empty message.
  Widget _shelfList({
    required String title,
    required List<Book> books,
    required IconData emptyIcon,
    required String emptyText,
  }) {
    if (books.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: _EmptyMessage(icon: emptyIcon, text: emptyText),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 110),
      children: [
        _SectionTitle(title: title, count: books.length),
        for (var start = 0; start < books.length; start += _booksPerShelf)
          _Shelf(
            books: books.skip(start).take(_booksPerShelf).toList(),
            onOpen: _openBook,
            onDelete: _confirmDelete,
          ),
      ],
    );
  }
}

/// Shows how many PDFs were found, with a Rescan button.
class _ScanBar extends StatelessWidget {
  final bool scanning;
  final int found;
  final VoidCallback onRescan;

  const _ScanBar({
    required this.scanning,
    required this.found,
    required this.onRescan,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: GlassCard(
        borderRadius: BorderRadius.circular(16),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        child: Row(
          children: [
            if (scanning) ...[
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Text(
                scanning
                    ? 'Searching your phone...'
                    : '$found PDFs found on your phone',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
            TextButton(
              onPressed: scanning ? null : onRescan,
              child: const Text('Rescan'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Asks for the "all files" permission.
class _AccessPrompt extends StatelessWidget {
  final VoidCallback onAllow;

  const _AccessPrompt({required this.onAllow});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return GlassCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.folder_open, size: 48, color: theme.colorScheme.primary),
          const SizedBox(height: 14),
          Text(
            'To show all PDFs on your phone, Marginalia needs access to the files on this device.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: onAllow, child: const Text('Allow access')),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  final int count;

  const _SectionTitle({required this.title, required this.count});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 10, 4, 12),
      child: Row(
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              shadows: [Shadow(color: Color(0x88000000), blurRadius: 6)],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '$count',
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// One shelf: up to 4 frontal covers standing on a plank.
class _Shelf extends StatelessWidget {
  final List<Book> books;
  final void Function(Book book) onOpen;
  final void Function(Book book) onDelete;

  const _Shelf({
    required this.books,
    required this.onOpen,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: List.generate(_booksPerShelf, (slot) {
                if (slot >= books.length) {
                  return const Expanded(child: SizedBox.shrink());
                }
                final book = books[slot];
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: _BookCover(
                      book: book,
                      onTap: () => onOpen(book),
                      onLongPress: () => onDelete(book),
                    ),
                  ),
                );
              }),
            ),
            const ShelfPlank(),
          ],
        ),
      ),
    );
  }
}

/// A frontal book cover with its title below it.
class _BookCover extends StatelessWidget {
  final Book book;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const _BookCover({
    required this.book,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final coverPath = book.coverPath;
    final progress = book.type == BookType.pdf && book.totalPages > 0
        ? book.progress
        : 0.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          aspectRatio: 2 / 3,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 6,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onTap,
                onLongPress: onLongPress,
                borderRadius: BorderRadius.circular(6),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      coverPath != null
                          ? Image.file(
                              File(coverPath),
                              fit: BoxFit.cover,
                              cacheWidth: 360,
                              errorBuilder: (_, __, ___) =>
                                  _CoverPlaceholder(book: book),
                            )
                          : _CoverPlaceholder(book: book),
                      if (progress > 0)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          height: 4,
                          child: FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor: progress,
                            child: const ColoredBox(color: Colors.white),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 30,
          child: Text(
            book.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              shadows: [Shadow(color: Color(0x99000000), blurRadius: 4)],
            ),
          ),
        ),
      ],
    );
  }
}

class _CoverPlaceholder extends StatelessWidget {
  final Book book;

  const _CoverPlaceholder({required this.book});

  @override
  Widget build(BuildContext context) {
    final color = _coverColorFor(book.title);

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color, color.withValues(alpha: 0.6)],
        ),
      ),
      child: Center(
        child: Icon(
          book.type == BookType.pdf
              ? Icons.picture_as_pdf_outlined
              : Icons.menu_book_outlined,
          size: 30,
          color: Colors.white.withValues(alpha: 0.92),
        ),
      ),
    );
  }
}

class _EmptyMessage extends StatelessWidget {
  final IconData icon;
  final String text;

  const _EmptyMessage({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return GlassCard(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 56, color: theme.colorScheme.primary),
          const SizedBox(height: 16),
          Text(
            text,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}

class _ProfilePage extends StatelessWidget {
  const _ProfilePage();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Text(
        'Profile',
        style: TextStyle(
          color: Colors.white,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
