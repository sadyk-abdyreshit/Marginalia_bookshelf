import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../data/book_repository.dart';
import '../l10n/app_strings.dart';
import '../models/book.dart';
import '../services/app_settings.dart';
import '../services/cover_service.dart';
import '../services/pdf_import_service.dart';
import '../services/pdf_scanner.dart';
import '../services/phone_pdf_library.dart';
import '../widgets/app_wallpaper.dart';
import '../widgets/shelf_decor.dart';
import 'add_book_sheet.dart';
import 'pdf_reader_screen.dart';
import 'profile_page.dart';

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

class _BookshelfScreenState extends State<BookshelfScreen> {
  final BookRepository _repository = BookRepository();
  final CoverService _covers = CoverService();

  /// 0 Home, 1 PDFs, 2 Library, 3 Profile.
  int _tab = 0;
  bool _isImporting = false;
  bool _loading = true;
  List<Book> _books = const [];

  @override
  void initState() {
    super.initState();
    _loadBooks();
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
      _say('errLoadBooks');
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

  /// Every PDF for the PDFs tab: the ones found on the phone (when that is
  /// switched on in Settings) plus every PDF saved in the app.
  List<Book> get _allPdfs {
    final list = <Book>[];
    final library = PhonePdfLibrary.instance;

    if (AppSettings.instance.scanPhonePdfs) {
      for (final file in library.files) {
        final id = scannedBookId(file.path);
        final saved = _findBook(id);
        if (saved != null) {
          list.add(
            saved.copyWith(coverPath: saved.coverPath ?? library.covers[id]),
          );
        } else {
          list.add(
            Book(
              id: id,
              title: p.basenameWithoutExtension(file.path),
              author: 'On this phone',
              type: BookType.pdf,
              status: ReadingStatus.toRead,
              filePath: file.path,
              coverPath: library.covers[id],
              lastReadAt: DateTime.fromMillisecondsSinceEpoch(0),
            ),
          );
        }
      }
    }

    final shown = list.map((b) => b.id).toSet();
    for (final book in _books) {
      if (book.type == BookType.pdf && !shown.contains(book.id)) {
        list.add(book);
      }
    }
    return list;
  }

  /// Shows a translated message. [key] is a key from app_strings.dart.
  void _say(String key, [Map<String, String>? args]) {
    if (!mounted) return;
    _sayText(context.tr(key, args));
  }

  void _sayText(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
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
        _sayText(e.message);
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
      _say('errImport');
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
      _say('addedToLibrary', {'title': book.title});
    } catch (e, st) {
      debugPrint('Physical book save failed: $e\n$st');
      _say('errSavePhysical');
    }
  }

  // -------------------------------------------------------------------------
  // Opening, progress and removing
  // -------------------------------------------------------------------------

  Future<void> _openBook(Book book) async {
    final args = {'title': book.title};

    if (book.type == BookType.physical) {
      _say('physicalHint', args);
      return;
    }

    final path = book.filePath;
    if (path == null) {
      _say('noPdfAttached', args);
      return;
    }
    if (!File(path).existsSync()) {
      _say('pdfMissing', args);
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
        _say('errOpenBook', args);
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
          bookId: book.id,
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
      _say('phonePdfNoRemove');
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('removeBookTitle')),
        content: Text(ctx.tr('removeBookBody', {'title': book.title})),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tr('remove')),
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
      _say('errLoadBooks');
    }
  }

  // -------------------------------------------------------------------------
  // Layout
  // -------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    // Rebuild when the wallpaper, theme or phone PDF list changes.
    return ListenableBuilder(
      listenable: Listenable.merge([
        AppSettings.instance,
        PhonePdfLibrary.instance,
      ]),
      builder: (context, _) => _buildScreen(context),
    );
  }

  Widget _buildScreen(BuildContext context) {
    final theme = Theme.of(context);
    final preset = wallpaperById(AppSettings.instance.wallpaperId);
    final onProfile = _tab == 3;

    // The Profile tab uses the app theme; the shelves use the wallpaper.
    final lightText = onProfile
        ? theme.brightness == Brightness.dark
        : preset.isDark;
    final titleColor = onProfile
        ? theme.colorScheme.onSurface
        : preset.textColor;

    return AppWallpaper(
      child: Scaffold(
        backgroundColor: onProfile
            ? theme.colorScheme.surface
            : Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          systemOverlayStyle: lightText
              ? SystemUiOverlayStyle.light
              : SystemUiOverlayStyle.dark,
          title: Text(
            onProfile ? context.tr('profile') : 'Marginalia',
            style: TextStyle(
              color: titleColor,
              fontSize: 24,
              fontWeight: FontWeight.w700,
              shadows: onProfile
                  ? null
                  : [Shadow(color: preset.shadowColor, blurRadius: 8)],
            ),
          ),
        ),
        body: SafeArea(
          top: false,
          bottom: false,
          child: _buildTab(context, preset),
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
        floatingActionButton: onProfile
            ? null
            : FloatingActionButton(
                tooltip: context.tr('addBook'),
                backgroundColor: preset.accentColor,
                foregroundColor: preset.onAccentColor,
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
          data: theme.copyWith(
            navigationBarTheme: NavigationBarThemeData(
              backgroundColor: preset.barColor,
              indicatorColor: preset.accentColor.withValues(alpha: 0.35),
              labelTextStyle: WidgetStatePropertyAll(
                TextStyle(
                  color: preset.textColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              iconTheme: WidgetStatePropertyAll(
                IconThemeData(color: preset.textColor),
              ),
            ),
          ),
          child: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: [
              NavigationDestination(
                icon: const Icon(Icons.home_outlined),
                selectedIcon: const Icon(Icons.home),
                label: context.tr('home'),
              ),
              NavigationDestination(
                icon: const Icon(Icons.picture_as_pdf_outlined),
                selectedIcon: const Icon(Icons.picture_as_pdf),
                label: context.tr('pdfs'),
              ),
              NavigationDestination(
                icon: const Icon(Icons.local_library_outlined),
                selectedIcon: const Icon(Icons.local_library),
                label: context.tr('library'),
              ),
              NavigationDestination(
                icon: const Icon(Icons.person_outline),
                selectedIcon: const Icon(Icons.person),
                label: context.tr('profile'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTab(BuildContext context, WallpaperPreset preset) {
    if (_loading) {
      return Center(
        child: CircularProgressIndicator(
          color: _tab == 3 ? null : preset.textColor,
        ),
      );
    }

    switch (_tab) {
      case 0:
        return _shelfList(
          preset,
          title: context.tr('continueReading'),
          books: _books.where(_isInProgress).toList(),
          emptyIcon: Icons.auto_stories_outlined,
          emptyText: context.tr('emptyHome'),
        );
      case 1:
        return _shelfList(
          preset,
          title: context.tr('myPdfs'),
          books: _allPdfs,
          emptyIcon: Icons.picture_as_pdf_outlined,
          emptyText: context.tr('emptyPdfs'),
        );
      case 2:
        return _shelfList(
          preset,
          title: context.tr('physicalBooks'),
          books: _books.where((b) => b.type == BookType.physical).toList(),
          emptyIcon: Icons.menu_book_outlined,
          emptyText: context.tr('emptyLibrary'),
        );
      default:
        return ProfilePage(
          pdfCount: _books.where((b) => b.type == BookType.pdf).length,
          physicalCount: _books
              .where((b) => b.type == BookType.physical)
              .length,
          readingCount: _books.where(_isInProgress).length,
        );
    }
  }

  /// A section title and its shelves, or an empty message.
  Widget _shelfList(
    WallpaperPreset preset, {
    required String title,
    required List<Book> books,
    required IconData emptyIcon,
    required String emptyText,
  }) {
    if (books.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: _EmptyMessage(
            preset: preset,
            icon: emptyIcon,
            text: emptyText,
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 110),
      children: [
        _SectionTitle(preset: preset, title: title, count: books.length),
        for (var start = 0; start < books.length; start += _booksPerShelf)
          _Shelf(
            preset: preset,
            books: books.skip(start).take(_booksPerShelf).toList(),
            onOpen: _openBook,
            onDelete: _confirmDelete,
          ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final WallpaperPreset preset;
  final String title;
  final int count;

  const _SectionTitle({
    required this.preset,
    required this.title,
    required this.count,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 10, 4, 12),
      child: Row(
        children: [
          Text(
            title,
            style: TextStyle(
              color: preset.textColor,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              shadows: [Shadow(color: preset.shadowColor, blurRadius: 6)],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '$count',
            style: TextStyle(
              color: preset.mutedTextColor,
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
  final WallpaperPreset preset;
  final List<Book> books;
  final void Function(Book book) onOpen;
  final void Function(Book book) onDelete;

  const _Shelf({
    required this.preset,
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
                      preset: preset,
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
  final WallpaperPreset preset;
  final Book book;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const _BookCover({
    required this.preset,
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
            style: TextStyle(
              color: preset.textColor,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              shadows: [Shadow(color: preset.shadowColor, blurRadius: 4)],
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
  final WallpaperPreset preset;
  final IconData icon;
  final String text;

  const _EmptyMessage({
    required this.preset,
    required this.icon,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: preset.barColor,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: preset.accentColor),
            const SizedBox(height: 16),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(color: preset.textColor, fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }
}
