import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';

import '../data/highlight_repository.dart';
import '../models/highlight.dart';
import '../services/reader_prefs.dart';
import '../services/screen_service.dart';
import '../services/share_service.dart';
import 'reader_sheets.dart';

/// The highlight colour (yellow) as an ARGB number.
const _highlightColor = 0xFFFFF176;

class PdfReaderScreen extends StatefulWidget {
  final String bookId;
  final String title;
  final String filePath;
  final int initialPage;
  final ValueChanged<int>? onPageChanged;
  final ValueChanged<int>? onDocumentReady;

  const PdfReaderScreen({
    super.key,
    required this.bookId,
    required this.title,
    required this.filePath,
    this.initialPage = 1,
    this.onPageChanged,
    this.onDocumentReady,
  });

  @override
  State<PdfReaderScreen> createState() => _PdfReaderScreenState();
}

class _PdfReaderScreenState extends State<PdfReaderScreen> {
  static const _barColor = Color(0xF21F3129);
  static const _accent = Color(0xFFF6E7C1);

  final HighlightRepository _highlightRepo = HighlightRepository();
  final ReaderPrefsStore _prefsStore = ReaderPrefsStore();
  final ScreenService _screen = ScreenService();
  final ShareService _share = ShareService();

  // The controller, searcher and viewer are replaced together whenever a
  // setting that is fixed at creation time changes.
  PdfViewerController _controller = PdfViewerController();
  late PdfTextSearcher _searcher = _newSearcher();
  Widget? _viewer;
  int _viewerGeneration = 0;

  ReaderPrefs _prefs = const ReaderPrefs();

  bool _controlsVisible = true;
  bool _searching = false;
  final TextEditingController _searchText = TextEditingController();

  late int _currentPage = max(1, widget.initialPage);
  int _pageCount = 0;
  double? _dragPage;
  int _swipeStartPage = 1;

  bool _autoBrightness = true;
  double _brightness = 0.5;

  List<Highlight> _highlights = const [];
  Map<int, List<Highlight>> _byPage = const {};

  @override
  void initState() {
    super.initState();
    _openViewer();
    _loadHighlights();
    _loadSystemBrightness();
  }

  @override
  void dispose() {
    _searcher.removeListener(_onSearchChanged);
    _searcher.dispose();
    _searchText.dispose();
    unawaited(_screen.setWindowBrightness(null));
    unawaited(SystemChrome.setPreferredOrientations(DeviceOrientation.values));
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    super.dispose();
  }

  // -------------------------------------------------------------------------
  // Building and rebuilding the viewer
  // -------------------------------------------------------------------------

  PdfTextSearcher _newSearcher() =>
      PdfTextSearcher(_controller)..addListener(_onSearchChanged);

  Future<void> _openViewer() async {
    final prefs = await _prefsStore.load(widget.bookId);
    if (!mounted) return;
    setState(() {
      _prefs = prefs;
      _viewer = _createViewer();
    });
  }

  Widget _createViewer() {
    final horizontal = _prefs.horizontal;

    return PdfViewer.file(
      widget.filePath,
      key: ValueKey(_viewerGeneration),
      controller: _controller,
      initialPageNumber: _currentPage,
      params: PdfViewerParams(
        backgroundColor: Colors.transparent,
        textSelectionParams: const PdfTextSelectionParams(),
        // Vertical: the chosen speed. Horizontal: a short glide, so the
        // page snap decides where the swipe stops.
        interactionEndFrictionCoefficient: horizontal
            ? ReaderScrollSpeed.normal.friction
            : _prefs.scrollSpeed.friction,
        layoutPages: horizontal ? _horizontalLayout : null,
        pageAnchor: horizontal ? PdfPageAnchor.center : PdfPageAnchor.top,
        // Horizontal: only left and right drags move the view.
        panAxis: horizontal ? PanAxis.horizontal : PanAxis.free,
        calculateInitialZoom: horizontal
            ? (document, controller, fitZoom, coverZoom) => fitZoom
            : null,
        onInteractionStart: horizontal ? _onSwipeStart : null,
        onInteractionEnd: horizontal ? _onSwipeEnd : null,
        onViewerReady: _onViewerReady,
        onPageChanged: _onPageChanged,
        onGeneralTap: _onGeneralTap,
        // Order matters: page colours first, then highlights, then search.
        pagePaintCallbacks: [_paintColorMode, _paintHighlights, _paintSearch],
        customizeContextMenuItems: _customizeMenu,
        errorBannerBuilder: (context, error, stackTrace, documentRef) {
          debugPrint('PdfReaderScreen document error: $error');
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Could not open this PDF\n\n$error',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white),
              ),
            ),
          );
        },
      ),
    );
  }

  /// Places the pages side by side.
  PdfPageLayout _horizontalLayout(List<PdfPage> pages, PdfViewerParams params) {
    final height =
        pages.fold<double>(0, (h, page) => max(h, page.height)) +
            params.margin * 2;
    final rects = <Rect>[];
    var x = params.margin;
    for (final page in pages) {
      rects.add(
        Rect.fromLTWH(x, (height - page.height) / 2, page.width, page.height),
      );
      x += page.width + params.margin;
    }
    return PdfPageLayout(pageLayouts: rects, documentSize: Size(x, height));
  }

  void _onSwipeStart(ScaleStartDetails details) {
    _swipeStartPage = _currentPage;
  }

  /// Horizontal mode: after a swipe, settle on exactly one page.
  void _onSwipeEnd(ScaleEndDetails details) {
    final speed = details.velocity.pixelsPerSecond.dx;

    // Run a moment later, after pdfrx has started its own glide,
    // so this final position is the one the user sees.
    Future<void>.delayed(const Duration(milliseconds: 40), () {
      if (!mounted || !_controller.isReady) return;
      final rects = _controller.layout.pageLayouts;
      if (rects.isEmpty) return;

      final visible = _controller.visibleRect;
      final current = _swipeStartPage.clamp(1, rects.length).toInt();

      // Zoomed in: let the user move around the page freely.
      if (visible.width < rects[current - 1].width * 0.9) return;

      var target = current;
      if (speed < -300) {
        target = current + 1;
      } else if (speed > 300) {
        target = current - 1;
      } else {
        // Slow drag: go to the page nearest the middle of the screen.
        var best = double.infinity;
        for (var i = 0; i < rects.length; i++) {
          final distance = (rects[i].center.dx - visible.center.dx).abs();
          if (distance < best) {
            best = distance;
            target = i + 1;
          }
        }
      }

      _controller.goToPage(
        pageNumber: target.clamp(1, rects.length).toInt(),
        anchor: PdfPageAnchor.center,
        duration: const Duration(milliseconds: 250),
      );
    });
  }

  void _applyPrefs(ReaderPrefs next) {
    // Direction and speed are fixed when the viewer is created, so the viewer
    // is rebuilt when they change. The current page is kept.
    final needsNewViewer = next.horizontal != _prefs.horizontal ||
        next.scrollSpeed != _prefs.scrollSpeed;

    setState(() => _prefs = next);
    if (needsNewViewer) {
      _rebuildViewer();
    } else {
      _repaintPages();
    }
    unawaited(_prefsStore.save(widget.bookId, next));
  }

  void _rebuildViewer() {
    _searcher.removeListener(_onSearchChanged);
    _searcher.dispose();
    _controller = PdfViewerController();
    _searcher = _newSearcher();
    _viewerGeneration++;
    setState(() => _viewer = _createViewer());
  }

  // -------------------------------------------------------------------------
  // Viewer events
  // -------------------------------------------------------------------------

  void _onViewerReady(PdfDocument document, PdfViewerController controller) {
    if (!mounted) return;
    final count = document.pages.length;
    setState(() => _pageCount = count);
    widget.onDocumentReady?.call(count);
  }

  void _onPageChanged(int? pageNumber) {
    if (pageNumber == null || !mounted) return;
    setState(() => _currentPage = pageNumber);
    widget.onPageChanged?.call(pageNumber);
  }

  bool _onGeneralTap(
    BuildContext context,
    PdfViewerController controller,
    PdfViewerGeneralTapHandlerDetails details,
  ) {
    if (details.type != PdfViewerGeneralTapType.tap) return false;
    if (controller.textSelectionDelegate.hasSelectedText) return false;

    final tapped = _highlightAt(controller, details.documentPosition);
    if (tapped != null) {
      _showHighlightActions(tapped);
      return true;
    }
    if (!_searching) _toggleControls();
    return true;
  }

  void _toggleControls() {
    final show = !_controlsVisible;
    setState(() => _controlsVisible = show);
    SystemChrome.setEnabledSystemUIMode(
      show ? SystemUiMode.edgeToEdge : SystemUiMode.immersiveSticky,
    );
  }

  // -------------------------------------------------------------------------
  // Search
  // -------------------------------------------------------------------------

  void _onSearchChanged() {
    if (!mounted) return;
    setState(() {});
    _repaintPages();
  }

  void _search(String text) {
    if (!_controller.isReady) return;
    _searcher.startTextSearch(text, caseInsensitive: true);
  }

  void _closeSearch() {
    _searchText.clear();
    _searcher.resetTextSearch();
    setState(() => _searching = false);
  }

  // -------------------------------------------------------------------------
  // Painting on the pages
  // -------------------------------------------------------------------------

  void _repaintPages() {
    if (_controller.isReady) _controller.invalidate();
  }

  void _paintColorMode(Canvas canvas, Rect pageRect, PdfPage page) {
    switch (_prefs.colorMode) {
      case ReaderColorMode.day:
        return;
      case ReaderColorMode.night:
        // Flips the colours: white paper becomes dark, black text light.
        canvas.drawRect(
          pageRect,
          Paint()
            ..color = const Color(0xFFE0E0E0)
            ..blendMode = BlendMode.difference,
        );
      case ReaderColorMode.sepia:
        canvas.drawRect(
          pageRect,
          Paint()
            ..color = const Color(0xFFF4E4C1)
            ..blendMode = BlendMode.multiply,
        );
    }
  }

  void _paintSearch(Canvas canvas, Rect pageRect, PdfPage page) {
    _searcher.pageTextMatchPaintCallback(canvas, pageRect, page);
  }

  Rect _toRect(HighlightRect r, PdfPage page, Rect pageRect) {
    return PdfRect(r.left, r.top, r.right, r.bottom)
        .toRectInDocument(page: page, pageRect: pageRect);
  }

  void _paintHighlights(Canvas canvas, Rect pageRect, PdfPage page) {
    final list = _byPage[page.pageNumber];
    if (list == null) return;

    final night = _prefs.colorMode == ReaderColorMode.night;
    for (final h in list) {
      final paint = Paint()
        ..color = night ? const Color(0xFF5C5200) : Color(h.color)
        ..blendMode = night ? BlendMode.screen : BlendMode.multiply;
      for (final r in h.rects) {
        canvas.drawRect(_toRect(r, page, pageRect), paint);
      }
    }
  }

  // -------------------------------------------------------------------------
  // Highlights
  // -------------------------------------------------------------------------

  Future<void> _loadHighlights() async {
    try {
      final list = await _highlightRepo.forBook(widget.bookId);
      if (!mounted) return;
      setState(() => _setHighlights(list));
      _repaintPages();
    } catch (e, st) {
      debugPrint('Highlights load failed: $e\n$st');
    }
  }

  void _setHighlights(List<Highlight> list) {
    _highlights = list;
    final map = <int, List<Highlight>>{};
    for (final h in list) {
      (map[h.pageNumber] ??= []).add(h);
    }
    _byPage = map;
  }

  Highlight? _highlightAt(PdfViewerController controller, Offset position) {
    if (_highlights.isEmpty || !controller.isReady) return null;
    try {
      final layouts = controller.layout.pageLayouts;
      final pages = controller.pages;
      for (final h in _highlights.reversed) {
        final index = h.pageNumber - 1;
        if (index < 0 || index >= layouts.length || index >= pages.length) {
          continue;
        }
        for (final r in h.rects) {
          final rect = _toRect(r, pages[index], layouts[index]).inflate(6);
          if (rect.contains(position)) return h;
        }
      }
    } catch (e) {
      debugPrint('Highlight hit test failed: $e');
    }
    return null;
  }

  void _customizeMenu(
    PdfViewerContextMenuBuilderParams params,
    List<ContextMenuButtonItem> items,
  ) {
    if (!params.isTextSelectionEnabled ||
        !params.textSelectionDelegate.hasSelectedText) {
      return;
    }
    items.insert(
      items.isEmpty ? 0 : 1,
      ContextMenuButtonItem(
        label: 'Highlight',
        onPressed: () => _highlightSelection(params),
      ),
    );
  }

  Future<void> _highlightSelection(
    PdfViewerContextMenuBuilderParams params,
  ) async {
    final delegate = params.textSelectionDelegate;

    List<PdfPageTextRange> ranges = const [];
    try {
      ranges = await delegate.getSelectedTextRanges();
    } catch (e) {
      debugPrint('Reading the selection failed: $e');
    }
    await delegate.clearTextSelection();
    params.dismissContextMenu();

    final saved = <Highlight>[];
    try {
      for (final range in ranges) {
        final rects = <HighlightRect>[];
        for (final part in range.enumerateFragmentBoundingRects()) {
          final b = part.bounds;
          if (b.isEmpty) continue;
          rects.add(HighlightRect(b.left, b.top, b.right, b.bottom));
        }
        if (rects.isEmpty) continue;

        saved.add(
          await _highlightRepo.insert(
            Highlight(
              bookId: widget.bookId,
              pageNumber: range.pageNumber,
              text: range.text.replaceAll(RegExp(r'\s+'), ' ').trim(),
              rects: rects,
              color: _highlightColor,
              createdAt: DateTime.now(),
            ),
          ),
        );
      }
    } catch (e, st) {
      debugPrint('Saving highlight failed: $e\n$st');
    }

    if (!mounted) return;
    if (saved.isEmpty) {
      _showMessage('Could not highlight this text.');
      return;
    }
    setState(() => _setHighlights([..._highlights, ...saved]));
    _repaintPages();
  }

  Future<void> _showHighlightActions(Highlight highlight) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Text(
                highlight.text,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            ListTile(
              leading: const Icon(Icons.copy),
              title: const Text('Copy text'),
              onTap: () => Navigator.pop(ctx, 'copy'),
            ),
            ListTile(
              leading: const Icon(Icons.highlight_off),
              title: const Text('Remove highlight'),
              onTap: () => Navigator.pop(ctx, 'remove'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;

    if (action == 'copy') {
      await Clipboard.setData(ClipboardData(text: highlight.text));
      _showMessage('Copied');
      return;
    }

    final id = highlight.id;
    if (id == null) return;
    try {
      await _highlightRepo.delete(id);
      if (!mounted) return;
      setState(
        () => _setHighlights(_highlights.where((h) => h.id != id).toList()),
      );
      _repaintPages();
    } catch (e, st) {
      debugPrint('Removing highlight failed: $e\n$st');
      _showMessage('Could not remove the highlight.');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
      );
  }

  // -------------------------------------------------------------------------
  // Menu, brightness, orientation, page jump
  // -------------------------------------------------------------------------

  Future<void> _onMenu(String choice) async {
    if (choice == 'share') {
      final name = widget.title.toLowerCase().endsWith('.pdf')
          ? widget.title
          : '${widget.title}.pdf';
      final ok = await _share.sharePdf(widget.filePath, name);
      if (!ok) _showMessage('Could not share this file.');
      return;
    }
    await showAboutDocument(
      context,
      title: widget.title,
      path: widget.filePath,
      pageCount: _pageCount,
      currentPage: _currentPage,
      highlightCount: _highlights.length,
    );
  }

  Future<void> _loadSystemBrightness() async {
    final value = await _screen.getSystemBrightness();
    if (!mounted) return;
    setState(() => _brightness = value);
  }

  void _onBrightnessChanged(double value) {
    setState(() {
      _brightness = value;
      _autoBrightness = false;
    });
    _screen.setWindowBrightness(value);
  }

  void _toggleAutoBrightness() {
    setState(() => _autoBrightness = !_autoBrightness);
    _screen.setWindowBrightness(_autoBrightness ? null : _brightness);
  }

  Future<void> _toggleOrientation() async {
    final isPortrait =
        MediaQuery.orientationOf(context) == Orientation.portrait;
    await SystemChrome.setPreferredOrientations(
      isPortrait
          ? const [
              DeviceOrientation.landscapeLeft,
              DeviceOrientation.landscapeRight,
            ]
          : const [DeviceOrientation.portraitUp],
    );
  }

  void _jumpToPage(int pageNumber) {
    if (!_controller.isReady) return;
    _controller.goToPage(pageNumber: pageNumber, duration: Duration.zero);
  }

  // -------------------------------------------------------------------------
  // Layout
  // -------------------------------------------------------------------------

  Color get _background {
    switch (_prefs.colorMode) {
      case ReaderColorMode.day:
        return const Color(0xFF1E1E1E);
      case ReaderColorMode.night:
        return Colors.black;
      case ReaderColorMode.sepia:
        return const Color(0xFF3A3124);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: _background,
        resizeToAvoidBottomInset: false,
        body: Stack(
          children: [
            Positioned.fill(
              child: _viewer ?? const Center(child: CircularProgressIndicator()),
            ),
            _slidingBar(
              top: true,
              visible: _controlsVisible || _searching,
              child: _searching ? _buildSearchBar() : _buildTopBar(),
            ),
            _slidingBar(
              top: false,
              visible: _controlsVisible && !_searching,
              child: _buildBottomBar(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _slidingBar({
    required bool top,
    required bool visible,
    required Widget child,
  }) {
    const duration = Duration(milliseconds: 180);
    return Positioned(
      top: top ? 0 : null,
      bottom: top ? null : 0,
      left: 0,
      right: 0,
      child: IgnorePointer(
        ignoring: !visible,
        child: AnimatedSlide(
          offset: visible ? Offset.zero : Offset(0, top ? -1 : 1),
          duration: duration,
          curve: Curves.easeOut,
          child: AnimatedOpacity(
            opacity: visible ? 1 : 0,
            duration: duration,
            child: child,
          ),
        ),
      ),
    );
  }

  Widget _barButton(IconData icon, String tooltip, VoidCallback? onPressed) {
    return IconButton(
      tooltip: tooltip,
      icon: Icon(icon),
      color: Colors.white,
      disabledColor: Colors.white30,
      onPressed: onPressed,
    );
  }

  Widget _buildSearchBar() {
    final total = _searcher.matches.length;
    final index = _searcher.currentIndex;
    var status = '';
    if (_searchText.text.isNotEmpty) {
      if (total > 0) {
        status = '${(index ?? 0) + 1}/$total';
      } else {
        status = _searcher.isSearching ? '...' : '0';
      }
    }

    return Material(
      color: _barColor,
      child: SafeArea(
        bottom: false,
        child: Row(
          children: [
            _barButton(Icons.close, 'Close search', _closeSearch),
            Expanded(
              child: TextField(
                controller: _searchText,
                autofocus: true,
                textInputAction: TextInputAction.search,
                style: const TextStyle(color: Colors.white),
                cursorColor: _accent,
                decoration: const InputDecoration(
                  hintText: 'Search in document',
                  hintStyle: TextStyle(color: Colors.white54),
                  border: InputBorder.none,
                ),
                onChanged: _search,
              ),
            ),
            Text(status, style: const TextStyle(color: Colors.white70)),
            _barButton(
              Icons.keyboard_arrow_up,
              'Previous',
              total > 0 ? () => _searcher.goToPrevMatch() : null,
            ),
            _barButton(
              Icons.keyboard_arrow_down,
              'Next',
              total > 0 ? () => _searcher.goToNextMatch() : null,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    final ready = _pageCount > 0;

    return Material(
      color: _barColor,
      child: SafeArea(
        bottom: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                _barButton(
                  Icons.arrow_back,
                  'Back',
                  () => Navigator.of(context).maybePop(),
                ),
                Expanded(
                  child: Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                _barButton(
                  Icons.search,
                  'Search',
                  ready ? () => setState(() => _searching = true) : null,
                ),
                _barButton(
                  Icons.settings_outlined,
                  'Reading settings',
                  () => showReaderSettings(
                    context,
                    prefs: _prefs,
                    onChanged: _applyPrefs,
                  ),
                ),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert, color: Colors.white),
                  onSelected: _onMenu,
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'share',
                      child: ListTile(
                        leading: Icon(Icons.share),
                        title: Text('Share file'),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'about',
                      child: ListTile(
                        leading: Icon(Icons.info_outline),
                        title: Text('About document'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            Row(
              children: [
                IconButton(
                  tooltip: 'Automatic brightness',
                  icon: Icon(
                    _autoBrightness
                        ? Icons.brightness_auto
                        : Icons.brightness_medium,
                    color: _autoBrightness ? _accent : Colors.white,
                  ),
                  onPressed: _toggleAutoBrightness,
                ),
                Expanded(
                  child: Slider(
                    min: 0.05,
                    max: 1.0,
                    value: _brightness.clamp(0.05, 1.0).toDouble(),
                    activeColor: _accent,
                    inactiveColor: Colors.white24,
                    onChanged: _onBrightnessChanged,
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomBar() {
    final shown = _dragPage?.round() ?? _currentPage;
    final label = _pageCount > 0 ? '$shown of $_pageCount' : '';

    return Material(
      color: _barColor,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const SizedBox(width: 48),
                  Expanded(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Rotate screen',
                    icon: const Icon(Icons.screen_rotation, color: _accent),
                    onPressed: _toggleOrientation,
                  ),
                ],
              ),
              if (_pageCount > 1)
                Slider(
                  min: 1,
                  max: _pageCount.toDouble(),
                  divisions: _pageCount - 1,
                  value: (_dragPage ?? _currentPage.toDouble())
                      .clamp(1.0, _pageCount.toDouble())
                      .toDouble(),
                  activeColor: _accent,
                  inactiveColor: Colors.white24,
                  onChanged: (v) => setState(() => _dragPage = v),
                  onChangeEnd: (v) {
                    setState(() => _dragPage = null);
                    _jumpToPage(v.round());
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}
