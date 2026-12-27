import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';

import '../data/highlight_repository.dart';
import '../models/highlight.dart';
import '../services/screen_service.dart';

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
  static const _readerBackground = Color(0xFF1E1E1E);

  final PdfViewerController _controller = PdfViewerController();
  final HighlightRepository _highlightRepo = HighlightRepository();
  final ScreenService _screen = ScreenService();

  bool _controlsVisible = true;
  int _currentPage = 1;
  int _pageCount = 0;

  /// The page number while the user drags the slider, otherwise null.
  double? _dragPage;

  bool _autoBrightness = true;
  double _brightness = 0.5;

  List<Highlight> _highlights = const [];
  Map<int, List<Highlight>> _byPage = const {};

  // The viewer is built once and reused. Showing or hiding the bars then
  // does not rebuild the PDF.
  late final PdfViewerParams _viewerParams = PdfViewerParams(
    backgroundColor: _readerBackground,
    textSelectionParams: const PdfTextSelectionParams(),
    onViewerReady: _onViewerReady,
    onPageChanged: _onPageChanged,
    onGeneralTap: _onGeneralTap,
    pagePaintCallbacks: [_paintHighlights],
    customizeContextMenuItems: _customizeMenu,
    errorBannerBuilder: (context, error, stackTrace, documentRef) {
      debugPrint('PdfReaderScreen document error: $error');
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.picture_as_pdf_outlined,
                size: 48,
                color: Colors.white70,
              ),
              const SizedBox(height: 12),
              const Text(
                'Could not open this PDF',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '$error',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ],
          ),
        ),
      );
    },
  );

  late final Widget _viewer = PdfViewer.file(
    widget.filePath,
    controller: _controller,
    initialPageNumber: widget.initialPage < 1 ? 1 : widget.initialPage,
    params: _viewerParams,
  );

  @override
  void initState() {
    super.initState();
    _currentPage = widget.initialPage < 1 ? 1 : widget.initialPage;
    _loadHighlights();
    _loadSystemBrightness();
  }

  @override
  void dispose() {
    // Put everything back the way the bookshelf expects it.
    unawaited(_screen.setWindowBrightness(null));
    unawaited(SystemChrome.setPreferredOrientations(DeviceOrientation.values));
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    super.dispose();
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

  /// Tap logic: clear a selection, open a highlight, or show/hide the bars.
  bool _onGeneralTap(
    BuildContext context,
    PdfViewerController controller,
    PdfViewerGeneralTapHandlerDetails details,
  ) {
    // Long-press and others: let the viewer do its usual thing.
    if (details.type != PdfViewerGeneralTapType.tap) return false;

    // A tap while text is selected only clears the selection.
    if (controller.textSelectionDelegate.hasSelectedText) return false;

    final tapped = _highlightAt(controller, details.documentPosition);
    if (tapped != null) {
      _showHighlightActions(tapped);
      return true;
    }

    _toggleControls();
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

  void _repaintPages() {
    if (_controller.isReady) _controller.invalidate();
  }

  Rect _toRect(HighlightRect r, PdfPage page, Rect pageRect) {
    return PdfRect(
      r.left,
      r.top,
      r.right,
      r.bottom,
    ).toRectInDocument(page: page, pageRect: pageRect);
  }

  /// Draws the yellow highlights over a page. The viewer calls this for
  /// every visible page.
  void _paintHighlights(Canvas canvas, Rect pageRect, PdfPage page) {
    final list = _byPage[page.pageNumber];
    if (list == null) return;

    for (final h in list) {
      // Multiply keeps dark text dark and turns the white page yellow.
      final paint = Paint()
        ..color = Color(h.color)
        ..blendMode = BlendMode.multiply;
      for (final r in h.rects) {
        canvas.drawRect(_toRect(r, page, pageRect), paint);
      }
    }
  }

  /// Finds the highlight under a tap, if there is one.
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

  /// Adds a "Highlight" button to the menu that appears over selected text.
  void _customizeMenu(
    PdfViewerContextMenuBuilderParams params,
    List<ContextMenuButtonItem> items,
  ) {
    if (!params.isTextSelectionEnabled ||
        !params.textSelectionDelegate.hasSelectedText) {
      return;
    }
    items.insert(
      items.isEmpty ? 0 : 1, // right after Copy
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

    // Close the menu and clear the blue selection first.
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

        final text = range.text.replaceAll(RegExp(r'\s+'), ' ').trim();
        final highlight = await _highlightRepo.insert(
          Highlight(
            bookId: widget.bookId,
            pageNumber: range.pageNumber,
            text: text,
            rects: rects,
            color: _highlightColor,
            createdAt: DateTime.now(),
          ),
        );
        saved.add(highlight);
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
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Text(
                highlight.text,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(ctx).textTheme.bodyMedium,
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
  // Brightness, orientation, page jump
  // -------------------------------------------------------------------------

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

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: _readerBackground,
        body: Stack(
          children: [
            Positioned.fill(child: _viewer),
            _slidingBar(top: true, child: _buildTopBar()),
            _slidingBar(top: false, child: _buildBottomBar()),
          ],
        ),
      ),
    );
  }

  /// Wraps a bar so it slides and fades in and out, and ignores touches
  /// while hidden.
  Widget _slidingBar({required bool top, required Widget child}) {
    const duration = Duration(milliseconds: 180);
    return Positioned(
      top: top ? 0 : null,
      bottom: top ? null : 0,
      left: 0,
      right: 0,
      child: IgnorePointer(
        ignoring: !_controlsVisible,
        child: AnimatedSlide(
          offset: _controlsVisible ? Offset.zero : Offset(0, top ? -1 : 1),
          duration: duration,
          curve: Curves.easeOut,
          child: AnimatedOpacity(
            opacity: _controlsVisible ? 1 : 0,
            duration: duration,
            child: child,
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return Material(
      color: _barColor,
      child: SafeArea(
        bottom: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: 'Back',
                  icon: const Icon(Icons.arrow_back, color: Colors.white),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
                Expanded(
                  child: Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
              ],
            ),
            Row(
              children: [
                IconButton(
                  tooltip: _autoBrightness
                      ? 'Brightness: automatic'
                      : 'Use automatic brightness',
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
                  const SizedBox(width: 48), // balances the button on the right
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
                  onChangeStart: (v) => setState(() => _dragPage = v),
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
