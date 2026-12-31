import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../theme/app_theme.dart';

/// Exports render the on-screen Flutter widget to an image, so Hindi and other scripts and the
/// ₹ sign print exactly as shown, without bundling PDF fonts.
class ExportService {
  static Future<Uint8List> capture(BuildContext context, Widget child, {double width = 320}) async {
    final key = GlobalKey();
    final overlay = Overlay.of(context, rootOverlay: true);
    final entry = OverlayEntry(
      builder: (_) => Positioned(
        left: -10000,
        top: 0,
        width: width,
        child: Theme(
          data: AppTheme.light(),
          child: RepaintBoundary(key: key, child: Material(color: Colors.white, child: child)),
        ),
      ),
    );
    overlay.insert(entry);
    try {
      await WidgetsBinding.instance.endOfFrame;
      await Future<void>.delayed(const Duration(milliseconds: 80));
      final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      return data!.buffer.asUint8List();
    } finally {
      entry.remove();
    }
  }

  /// One A6 card per page.
  static Future<Uint8List> cardsPdf(List<Uint8List> images) {
    final doc = pw.Document();
    for (final bytes in images) {
      doc.addPage(pw.Page(
        pageFormat: PdfPageFormat.a6,
        margin: const pw.EdgeInsets.all(16),
        build: (_) => pw.Center(child: pw.Image(pw.MemoryImage(bytes), fit: pw.BoxFit.contain)),
      ));
    }
    return doc.save();
  }

  static Future<void> sharePdf(Uint8List bytes, String filename) =>
      Printing.sharePdf(bytes: bytes, filename: filename);

  static Future<void> sharePng(Uint8List bytes, String filename) async {
    await SharePlus.instance.share(ShareParams(
      files: [XFile.fromData(bytes, mimeType: 'image/png')],
      fileNameOverrides: [filename],
    ));
  }

  /// Opens the system print dialog with an 80 mm receipt page sized to the ticket.
  static Future<void> printTicket(Uint8List png, String name) async {
    final image = pw.MemoryImage(png);
    const width = 80 * PdfPageFormat.mm;
    const margin = 3 * PdfPageFormat.mm;
    final height = (width - 2 * margin) * image.height! / image.width! + 2 * margin;
    final format = PdfPageFormat(width, height, marginAll: margin);
    await Printing.layoutPdf(
      name: name,
      format: format,
      onLayout: (_) {
        final doc = pw.Document();
        doc.addPage(pw.Page(pageFormat: format, build: (_) => pw.Image(image, fit: pw.BoxFit.contain)));
        return doc.save();
      },
    );
  }
}
