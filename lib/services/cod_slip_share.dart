import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart' show TtfParser;
import 'package:printing/printing.dart';
import '../models/transaction.dart';
import 'api_service.dart';
import 'cod_slip_pdf.dart';

/// Opens the phone's share sheet with a PDF. Tests replace it.
Future<void> Function(Uint8List bytes, String filename) sharePdf = _sharePdf;

// The answer only says whether the driver shared or cancelled: both are fine.
Future<void> _sharePdf(Uint8List bytes, String filename) =>
    Printing.sharePdf(bytes: bytes, filename: filename);

/// Deletes the slips in [folder]. Errors are ignored: it is only tidying up.
void deleteOldSlips(Directory folder) {
  try {
    for (final f in folder.listSync().whereType<File>()) {
      if (RegExp(r'^cod-slip-.*\.pdf$').hasMatch(f.uri.pathSegments.last)) f.deleteSync();
    }
  } catch (_) {}
}

/// Where the plugin leaves the PDFs it shared on Android. On iOS it uses a folder that
/// path_provider does not give, so nothing is found there. Tests replace it.
Future<Directory> Function() shareFolder = _shareFolder;

Future<Directory> _shareFolder() async => Directory('${(await getTemporaryDirectory()).path}/share');

/// Makes the slip of the hand-in [t] and opens the share sheet, unless it is no
/// longer [wanted] by then. Throws when it cannot, also when [t] has no statement
/// (an older server).
Future<void> shareCodSlip(ApiService api, Transaction t, {required bool Function() wanted}) async {
  final driver = await api.getProfile();
  final logo = await rootBundle.load('assets/images/ezzygo_logo.png');
  final font = await rootBundle.load('assets/fonts/Inter-Regular.ttf');
  final bytes = await buildCodSlip(
    transaction: t,
    driverName: canPrint(driver.name, TtfParser(font)) ? driver.name : driver.code,
    logo: Uint8List.sublistView(logo),
    font: font,
    boldFont: await rootBundle.load('assets/fonts/Inter-Bold.ttf'),
  );
  // Tidied before the next slip, never right after sharing: the receiving app may
  // still be reading it.
  Directory? folder;
  try {
    folder = await shareFolder();
  } catch (_) {}
  if (!wanted()) return; // a newer slip may be in the folder by now
  if (folder != null) deleteOldSlips(folder);
  await sharePdf(bytes, codSlipFileName(t.code));
}
