import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../config/settle_methods.dart';
import '../models/transaction.dart';
import '../widgets/cod_statement_card.dart';

/// `cod-slip-<code>.pdf`, with only characters that are safe in a file name.
String codSlipFileName(String code) =>
    'cod-slip-${code.replaceAll(RegExp('[^A-Za-z0-9_-]'), '')}.pdf';

/// True when [font] has every letter of [text]. The bundled one has no Arabic.
bool canPrint(String text, TtfParser font) =>
    text.runes.every(font.charToGlyphIndexMap.containsKey);

/// The PDF slip of the COD hand-in [transaction], which must have a statement.
///
/// It leaves the app, so orders are named by order or task number only: no customer
/// name, phone or address, no note and no description. Payment references are on it,
/// for the office to match the payments; one the font cannot print is left to the app.
Future<Uint8List> buildCodSlip({
  required Transaction transaction,
  required String driverName,
  required Uint8List logo,
  required ByteData font,
  required ByteData boldFont,
}) {
  final statement = transaction.statement!;
  final at = transaction.createdAt;
  final method = transaction.paymentMethod;
  final glyphs = TtfParser(font);
  final bold = pw.TextStyle(fontWeight: pw.FontWeight.bold);

  pw.Widget row(String label, String? value, {pw.TextStyle? style, bool indent = false}) =>
      pw.Padding(
        padding: pw.EdgeInsets.fromLTRB(indent ? 12 : 0, 3, 0, 3),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(child: pw.Text(label, style: style)),
            if (value != null) ...[pw.SizedBox(width: 12), pw.Text(value, style: style)],
          ],
        ),
      );

  final doc = pw.Document(
    theme: pw.ThemeData.withFont(base: pw.Font.ttf(font), bold: pw.Font.ttf(boldFont)),
  );
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    maxPages: 1000, // the default stops at 20
    footer: (context) => pw.Align(
      alignment: pw.Alignment.centerRight,
      child: pw.Text('${transaction.code}  ${context.pageNumber} / ${context.pagesCount}',
          style: const pw.TextStyle(fontSize: 9)),
    ),
    build: (_) => [
      pw.Row(children: [
        pw.Image(pw.MemoryImage(logo), width: 56, height: 56),
        pw.SizedBox(width: 16),
        pw.Text('COD settlement slip', style: bold.copyWith(fontSize: 20)),
      ]),
      pw.SizedBox(height: 16),
      row('Transaction', transaction.code),
      if (at != null) row('Date', DateFormat('MMM d, yyyy h:mm a').format(at.toLocal())),
      row('Driver', driverName),
      if (statement.isConfirmation)
        row('Electronic payments confirmed', null, style: bold)
      else if (method.isNotEmpty)
        row('Handed in as', kMethodNames[method] ?? method),
      for (final section in statementSections(statement)) ...[
        pw.Divider(height: 20, color: PdfColors.grey400),
        if (section.title.isNotEmpty)
          pw.Text(section.title, style: const pw.TextStyle(color: PdfColors.grey700)),
        for (final l in section.lines) ...[
          row(l.label, l.amount, style: l.strong ? bold : null, indent: l.indent),
          if (l.reference.isNotEmpty)
            pw.Padding(
              padding: const pw.EdgeInsets.only(left: 12, bottom: 3),
              child: pw.Text('Ref ${canPrint(l.reference, glyphs) ? l.reference : '(see app)'}',
                  style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
            ),
        ],
      ],
      pw.SizedBox(height: 16),
      pw.Text('Submitted by the driver. Final after the office checks it.'),
    ],
  ));
  return doc.save();
}
