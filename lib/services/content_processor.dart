import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:path/path.dart' as p;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf_pdf;
import 'package:temp_wallet/models/wallet_item.dart';
import 'package:temp_wallet/services/metadata_extractor.dart';
import 'package:temp_wallet/services/wallet_repository.dart';
import 'package:uuid/uuid.dart';

/// Imports screenshots, PDFs, and text snippets, running offline OCR/QR/PDF
/// extraction and persisting them into the local vault.
class ContentProcessor {
  ContentProcessor(this._repository);

  final WalletRepository _repository;
  static const _uuid = Uuid();

  bool get _supportsMlKit =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  Future<WalletItem> processImageFile(String sourcePath) async {
    final id = _uuid.v4();
    final now = DateTime.now();
    final storedPath = await _repository.copyIntoVault(sourcePath, id);
    final originalName = p.basename(sourcePath);

    String ocrText = '';
    String? qrPayload;

    if (_supportsMlKit) {
      final inputImage = InputImage.fromFilePath(storedPath);
      final textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);
      final barcodeScanner = BarcodeScanner(formats: [BarcodeFormat.all]);

      try {
        final results = await Future.wait([
          textRecognizer.processImage(inputImage),
          barcodeScanner.processImage(inputImage),
        ]);
        final recognized = results[0] as RecognizedText;
        final barcodes = results[1] as List<Barcode>;

        ocrText = recognized.text;
        for (final barcode in barcodes) {
          final raw = barcode.rawValue?.trim();
          if (raw != null && raw.isNotEmpty) {
            qrPayload = raw;
            break;
          }
        }
      } catch (_) {
        // Fallback cleanly if ML Kit fails on a particular image or emulator.
      } finally {
        await textRecognizer.close();
        await barcodeScanner.close();
      }
    }

    final meta = MetadataExtractor.extract(
      rawText: ocrText,
      fallbackTitle: originalName,
      itemType: WalletItemType.image,
      now: now,
    );

    // If a QR code was detected on a screenshot with sparse OCR text,
    // upgrade category to ticket/pass so it gets Ticket Mode treatment.
    final resolvedCategory =
        (qrPayload != null && meta.category == WalletCategory.note)
        ? WalletCategory.ticket
        : meta.category;

    final item = WalletItem(
      id: id,
      title: meta.title,
      type: WalletItemType.image,
      category: resolvedCategory,
      filePath: storedPath,
      textContent: ocrText.isEmpty ? null : ocrText,
      qrPayload: qrPayload,
      eventDateTime: meta.eventDateTime,
      venueOrDetail: meta.venueOrDetail,
      createdAt: now,
      expiresAt: meta.expiresAt,
    );

    await _repository.upsertItem(item);
    return item;
  }

  Future<WalletItem> processPdfFile(String sourcePath) async {
    final id = _uuid.v4();
    final now = DateTime.now();
    final storedPath = await _repository.copyIntoVault(sourcePath, id);
    final originalName = p.basename(sourcePath);

    final pdfText = await _extractPdfText(storedPath);
    final meta = MetadataExtractor.extract(
      rawText: pdfText,
      fallbackTitle: originalName,
      itemType: WalletItemType.pdf,
      now: now,
    );

    final item = WalletItem(
      id: id,
      title: meta.title,
      type: WalletItemType.pdf,
      category: meta.category,
      filePath: storedPath,
      textContent: pdfText.isEmpty ? null : pdfText,
      eventDateTime: meta.eventDateTime,
      venueOrDetail: meta.venueOrDetail,
      createdAt: now,
      expiresAt: meta.expiresAt,
    );

    await _repository.upsertItem(item);
    return item;
  }

  Future<WalletItem> processTextNote({
    required String text,
    String? titleOverride,
    WalletCategory? categoryOverride,
    DateTime? eventDateTimeOverride,
    String? venueOverride,
  }) async {
    final id = _uuid.v4();
    final now = DateTime.now();
    final meta = MetadataExtractor.extract(
      rawText: text,
      itemType: WalletItemType.note,
      now: now,
    );

    final effectiveEventDt = eventDateTimeOverride ?? meta.eventDateTime;
    final expiresAt = MetadataExtractor.computeDefaultExpiry(
      createdAt: now,
      eventDateTime: effectiveEventDt,
    );

    final item = WalletItem(
      id: id,
      title: (titleOverride != null && titleOverride.trim().isNotEmpty)
          ? titleOverride.trim()
          : meta.title,
      type: WalletItemType.note,
      category: categoryOverride ?? meta.category,
      textContent: text.trim(),
      eventDateTime: effectiveEventDt,
      venueOrDetail: (venueOverride != null && venueOverride.trim().isNotEmpty)
          ? venueOverride.trim()
          : meta.venueOrDetail,
      createdAt: now,
      expiresAt: expiresAt,
    );

    await _repository.upsertItem(item);
    return item;
  }

  Future<String> _extractPdfText(String path) async {
    sf_pdf.PdfDocument? document;
    try {
      final bytes = await File(path).readAsBytes();
      document = sf_pdf.PdfDocument(inputBytes: bytes);
      if (document.pages.count == 0) return '';
      final endIndex = document.pages.count < 5 ? document.pages.count - 1 : 4;
      final extracted = sf_pdf.PdfTextExtractor(document).extractText(
        startPageIndex: 0,
        endPageIndex: endIndex,
      );
      return extracted.trim();
    } catch (_) {
      return '';
    } finally {
      document?.dispose();
    }
  }
}
