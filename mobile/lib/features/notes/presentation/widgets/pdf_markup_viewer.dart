import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/motion/haptics.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/context_extensions.dart';
import 'spen_canvas_screen.dart';

/// Opens a PDF viewer with S-Pen page markup. Returns the saved annotated PNG
/// path if the user marks up a page and saves it, or `null` otherwise.
Future<String?> showPdfMarkupViewer(
  BuildContext context, {
  required String filePath,
  required String filename,
  required bool canEdit,
}) {
  return Navigator.of(context, rootNavigator: true).push<String>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _PdfMarkupViewer(
        filePath: filePath,
        filename: filename,
        canEdit: canEdit,
      ),
    ),
  );
}

class _PdfMarkupViewer extends StatefulWidget {
  const _PdfMarkupViewer({
    required this.filePath,
    required this.filename,
    required this.canEdit,
  });

  final String filePath;
  final String filename;
  final bool canEdit;

  @override
  State<_PdfMarkupViewer> createState() => _PdfMarkupViewerState();
}

class _PdfMarkupViewerState extends State<_PdfMarkupViewer> {
  final PdfViewerController _controller = PdfViewerController();
  int _currentPage = 1;
  int _pageCount = 0;
  bool _rendering = false;

  Future<void> _markupCurrentPage() async {
    if (_rendering) return;
    setState(() => _rendering = true);
    try {
      final doc = await PdfDocument.openFile(widget.filePath);
      try {
        final pageIdx = _currentPage.clamp(1, doc.pages.length) - 1;
        final page = doc.pages[pageIdx];
        const scale = 2.0;
        final pageImg = await page.render(
          fullWidth: page.width * scale,
          fullHeight: page.height * scale,
        );
        if (pageImg == null) return;
        final uiImg = await pageImg.createImage();
        final byteData = await uiImg.toByteData(format: ui.ImageByteFormat.png);
        uiImg.dispose();
        pageImg.dispose();
        if (byteData == null || !mounted) return;
        final Uint8List pngBytes = byteData.buffer.asUint8List();

        final annotatedPath = await showSpenCanvasScreen(
          context,
          backgroundBytes: pngBytes,
          title: 'Markup Page $_currentPage',
        );
        if (annotatedPath != null && mounted) {
          Navigator.of(context).pop(annotatedPath);
        }
      } finally {
        await doc.dispose();
      }
    } finally {
      if (mounted) setState(() => _rendering = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.anchor;
    return Scaffold(
      backgroundColor: const Color(0xFF1A1A1A),
      appBar: AppBar(
        backgroundColor: colors.appSurface,
        foregroundColor: colors.appText,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.filename,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.row.copyWith(fontWeight: FontWeight.w600),
            ),
            if (_pageCount > 0)
              Text(
                'Page $_currentPage of $_pageCount',
                style: AppTypography.footnote.copyWith(color: colors.appMuted),
              ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Share PDF',
            icon: const Icon(LucideIcons.share2),
            onPressed: () => SharePlus.instance.share(
              ShareParams(files: [XFile(widget.filePath)]),
            ),
          ),
          if (widget.canEdit)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilledButton.icon(
                onPressed: _rendering ? null : _markupCurrentPage,
                icon: _rendering
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(LucideIcons.penTool, size: 16),
                label: const Text('Markup'),
              ),
            ),
        ],
      ),
      body: PdfViewer.file(
        widget.filePath,
        controller: _controller,
        params: PdfViewerParams(
          onViewerReady: (doc, controller) {
            if (mounted) {
              setState(() => _pageCount = doc.pages.length);
            }
          },
          onPageChanged: (pageNumber) {
            if (pageNumber != null && mounted) {
              setState(() => _currentPage = pageNumber);
            }
          },
        ),
      ),
      bottomNavigationBar: _pageCount > 1
          ? SafeArea(
              top: false,
              child: Container(
                color: colors.appSurface,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      onPressed: _currentPage > 1
                          ? () {
                              Haptics.selection();
                              unawaited(
                                _controller.goToPage(
                                  pageNumber: _currentPage - 1,
                                ),
                              );
                            }
                          : null,
                      icon: const Icon(LucideIcons.chevronLeft),
                    ),
                    Text(
                      '$_currentPage / $_pageCount',
                      style: AppTypography.footnote.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    IconButton(
                      onPressed: _currentPage < _pageCount
                          ? () {
                              Haptics.selection();
                              unawaited(
                                _controller.goToPage(
                                  pageNumber: _currentPage + 1,
                                ),
                              );
                            }
                          : null,
                      icon: const Icon(LucideIcons.chevronRight),
                    ),
                  ],
                ),
              ),
            )
          : null,
    );
  }
}
