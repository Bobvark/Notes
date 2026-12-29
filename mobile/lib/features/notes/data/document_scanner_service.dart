import 'package:flutter/services.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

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
      // Fallback to standard camera capture + OCR if GMS doc scanner fails to start.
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
        } catch (_) {
          // Keep the scanned image even if OCR fails on a page.
        }
      }
    } finally {
      await recognizer.close();
    }

    return (imagePaths: images, ocrText: buffer.toString().trim());
  }
}
