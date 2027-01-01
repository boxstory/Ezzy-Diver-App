import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/services/cod_slip_share.dart';

/// What was given to the share sheet, by file name. With [error] sharing fails.
/// [folder] stands for the plugin's share folder; without one it cannot be reached.
Map<String, Uint8List> fakeShareSheet({Object? error, Directory? folder}) {
  final shared = <String, Uint8List>{};
  final (real, realFolder) = (sharePdf, shareFolder);
  addTearDown(() {
    sharePdf = real;
    shareFolder = realFolder;
  });
  shareFolder = () async => folder ?? (throw const FileSystemException('no folder'));
  sharePdf = (bytes, name) async {
    if (error != null) throw error;
    shared[name] = bytes;
  };
  return shared;
}

final shareButton = find.ancestor(
    of: find.text('Share slip'), matching: find.bySubtype<OutlinedButton>());

bool shareEnabled(WidgetTester tester) => tester.widget<OutlinedButton>(shareButton).onPressed != null;

/// Taps 'Share slip' and waits until the slip is shared or has failed.
Future<void> shareSlip(WidgetTester tester) async {
  await tester.tap(shareButton);
  await tester.pumpAndSettle();
  expect(shareEnabled(tester), isTrue);
}
