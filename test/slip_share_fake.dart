import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/services/cod_slip_share.dart';

/// What was given to the share sheet, by file name. With [error] sharing fails.
Map<String, Uint8List> fakeShareSheet({Object? error}) {
  final shared = <String, Uint8List>{};
  final real = sharePdf;
  addTearDown(() => sharePdf = real);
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
