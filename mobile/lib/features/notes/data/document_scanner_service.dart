import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

typedef ScanResult = ({List<String> imagePaths, String ocrText});

abstract final class DocumentScannerService {
  /// Launches the paper-framing document scanner and runs offline OCR on each
  /// scanned page. Returns `null` if cancelled.
  static Future<ScanResult?> scanAndOcr() async {
    final scanner = DocumentScanner(
      options: DocumentScannerOptions(
        documentFormats: {DocumentFormat.jpeg},
        mode: ScannerMode.full,
        isGalleryImport: true,
        pageLimit: 10,
      ),
    );
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);

    try {
      final result = await scanner.scanDocument();
      final images = result.images;
      if (images == null || images.isEmpty) return null;

      final buffer = StringBuffer();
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

      return (imagePaths: images, ocrText: buffer.toString().trim());
    } finally {
      await scanner.close();
      await recognizer.close();
    }
  }
}
