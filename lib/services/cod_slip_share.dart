import 'package:flutter/services.dart';
import 'package:printing/printing.dart';
import '../models/transaction.dart';
import 'api_service.dart';
import 'cod_slip_pdf.dart';

/// Opens the phone's share sheet with a PDF. Tests replace it.
Future<void> Function(Uint8List bytes, String filename) sharePdf = _sharePdf;

// The answer only says whether the driver shared or cancelled: both are fine.
Future<void> _sharePdf(Uint8List bytes, String filename) =>
    Printing.sharePdf(bytes: bytes, filename: filename);

/// Makes the slip of the hand-in [t] and opens the share sheet. Throws when it
/// cannot, also when [t] has no statement (an older server).
Future<void> shareCodSlip(ApiService api, Transaction t) async {
  final driver = await api.getProfile();
  final logo = await rootBundle.load('assets/images/ezzygo_logo.png');
  final font = await rootBundle.load('assets/fonts/Inter-Regular.ttf');
  final bytes = await buildCodSlip(
    transaction: t,
    driverName: canPrint(driver.name, font) ? driver.name : driver.code,
    logo: Uint8List.sublistView(logo),
    font: font,
    boldFont: await rootBundle.load('assets/fonts/Inter-Bold.ttf'),
  );
  await sharePdf(bytes, codSlipFileName(t.code));
}
