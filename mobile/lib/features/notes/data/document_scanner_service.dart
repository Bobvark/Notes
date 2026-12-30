import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';

typedef ScanResult = ({List<String> imagePaths, String ocrText});

abstract final class DocumentScannerService {
  /// Launches the paper-framing document scanner (with camera fallback if Play
  /// Services' document scanner module is unavailable) and runs offline OCR on
  /// each page. Returns `null` if cancelled.
  static Future<ScanResult?> scanAndOcr() async {
    List<String>? images;

    final scanner = DocumentScanner(
      options: DocumentScannerOptions(
        documentFormats: {DocumentFormat.jpeg},
        mode: ScannerMode.full,
        isGalleryImport: true,
        pageLimit: 10,
      ),
    );

    try {
      final result = await scanner.scanDocument();
      images = result.images;
    } on PlatformException catch (e) {
      final msg = (e.message ?? '').toLowerCase();
      if (msg.contains('cancel')) return null;
      final photo = await ImagePicker().pickImage(source: ImageSource.camera);
      if (photo == null) return null;
      images = [photo.path];
    } finally {
      await scanner.close();
    }

    if (images == null || images.isEmpty) return null;

    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    final buffer = StringBuffer();
    try {
      for (final imagePath in images) {
        try {
          final input = InputImage.fromFilePath(imagePath);
          final recognized = await recognizer.processImage(input);
          final text = recognized.text.trim();
          if (text.isNotEmpty) {
            if (buffer.isNotEmpty) buffer.writeln('\n');
            buffer.write(text);
          }
        } catch (_) {}
      }
    } finally {
      await recognizer.close();
    }

    return (imagePaths: images, ocrText: buffer.toString().trim());
  }

  /// Extracts text offline from an image (OCR) or a PDF (embedded text first,
  /// falling back to page-render OCR for scanned PDFs).
  static Future<String> extractTextFromFile(
    String filePath, {
    required bool isPdf,
  }) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      if (!isPdf) {
        final recognized = await recognizer.processImage(
          InputImage.fromFilePath(filePath),
        );
        return recognized.text.trim();
      }

      await pdfrxFlutterInitialize();
      final doc = await PdfDocument.openFile(filePath);
      final buffer = StringBuffer();
      final tempDir = await getTemporaryDirectory();
      try {
        final count = doc.pages.length.clamp(0, 20);
        for (var i = 0; i < count; i++) {
          final page = doc.pages[i];
          var pageText = '';
          try {
            final loaded = await page.loadText();
            pageText = loaded?.fullText.trim() ?? '';
          } catch (_) {}

          if (pageText.isEmpty) {
            final rendered = await page.render(
              fullWidth: page.width * 2.0,
              fullHeight: page.height * 2.0,
            );
            if (rendered != null) {
              final uiImg = await rendered.createImage();
              final bytes = await uiImg.toByteData(
                format: ui.ImageByteFormat.png,
              );
              uiImg.dispose();
              rendered.dispose();
              if (bytes != null) {
                final tmpFile = File(
                  p.join(
                    tempDir.path,
                    'pdf_ocr_${DateTime.now().millisecondsSinceEpoch}_$i.png',
                  ),
                );
                await tmpFile.writeAsBytes(bytes.buffer.asUint8List());
                try {
                  final recognized = await recognizer.processImage(
                    InputImage.fromFilePath(tmpFile.path),
                  );
                  pageText = recognized.text.trim();
                } finally {
                  if (tmpFile.existsSync()) await tmpFile.delete();
                }
              }
            }
          }

          if (pageText.isNotEmpty) {
            if (buffer.isNotEmpty) buffer.writeln('\n');
            buffer.write(pageText);
          }
        }
      } finally {
        await doc.dispose();
      }
      return buffer.toString().trim();
    } finally {
      await recognizer.close();
    }
  }
}
