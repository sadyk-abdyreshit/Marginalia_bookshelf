import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

class PdfReaderScreen extends StatefulWidget {
  final String title;
  final String filePath;
  final int initialPage;
  final ValueChanged<int>? onPageChanged;
  final ValueChanged<int>? onDocumentReady;

  const PdfReaderScreen({
    super.key,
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
  final PdfViewerController _controller = PdfViewerController();
  int _currentPage = 1;
  int _pageCount = 0;

  @override
  void initState() {
    super.initState();
    _currentPage = widget.initialPage;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title, overflow: TextOverflow.ellipsis),
        actions: [
          if (_pageCount > 0)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Text('$_currentPage / $_pageCount'),
              ),
            ),
        ],
      ),
      body: PdfViewer.file(
        widget.filePath,
        controller: _controller,
        params: PdfViewerParams(
          onViewerReady: (document, controller) {
            if (!mounted) return;
            setState(() => _pageCount = document.pages.length);
            widget.onDocumentReady?.call(document.pages.length);
            if (widget.initialPage > 1 &&
                widget.initialPage <= document.pages.length) {
              controller.goToPage(pageNumber: widget.initialPage);
            }
          },
          onPageChanged: (pageNumber) {
            if (pageNumber == null || !mounted) return;
            setState(() => _currentPage = pageNumber);
            widget.onPageChanged?.call(pageNumber);
          },
          errorBannerBuilder: (context, error, stackTrace, documentRef) {
            debugPrint('PdfReaderScreen document error: $error');
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.picture_as_pdf_outlined, size: 48),
                    const SizedBox(height: 12),
                    const Text(
                      'Could not open this PDF',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '$error',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
