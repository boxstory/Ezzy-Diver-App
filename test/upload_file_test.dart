import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/services/upload_file.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('upload_file_test'));
  tearDown(() => dir.deleteSync(recursive: true));

  for (final (name, type) in [
    ('a.jpg', 'image/jpeg'),
    ('a.JPEG', 'image/jpeg'),
    ('a.png', 'image/png'),
    ('a.webp', 'image/webp'),
    ('a.pdf', 'application/octet-stream'),
    ('noextension', 'application/octet-stream'),
  ]) {
    test('$name is sent as $type', () async {
      final f = File('${dir.path}/$name')..writeAsBytesSync([1, 2, 3]);
      final part = await uploadFile('photo', f.path);
      expect(part.contentType.mimeType, type);
      expect((part.field, part.filename, part.length), ('photo', name, 3));
    });
  }
}
