import 'package:flutter_test/flutter_test.dart';
import 'package:ezzy_delivery/services/update_service.dart';

void main() {
  group('UpdateService.isNewer', () {
    test('higher patch/minor/major is newer', () {
      expect(UpdateService.isNewer('1.2.0', '1.2.1'), isTrue);
      expect(UpdateService.isNewer('1.2.0', '1.3.0'), isTrue);
      expect(UpdateService.isNewer('1.2.0', '2.0.0'), isTrue);
    });

    test('same or lower version is not newer', () {
      expect(UpdateService.isNewer('1.2.0', '1.2.0'), isFalse);
      expect(UpdateService.isNewer('1.2.0', '1.1.9'), isFalse);
      expect(UpdateService.isNewer('1.2.0', '1.2.0'), isFalse);
    });

    test('compares numerically, not lexically', () {
      expect(UpdateService.isNewer('1.9.0', '1.10.0'), isTrue);
      expect(UpdateService.isNewer('1.10.0', '1.9.0'), isFalse);
    });

    test('missing components count as zero', () {
      expect(UpdateService.isNewer('1.2', '1.2.0'), isFalse);
      expect(UpdateService.isNewer('1.2', '1.2.1'), isTrue);
      expect(UpdateService.isNewer('1.2.0', '1.2'), isFalse);
    });

    test('ignores build and pre-release suffixes', () {
      expect(UpdateService.isNewer('1.2.0+3', '1.2.0+9'), isFalse);
      expect(UpdateService.isNewer('1.2.0', '1.3.0-beta'), isTrue);
    });
  });

  group('UpdateInfo.parse', () {
    Map<String, dynamic> release({
      String tag = 'v1.3.0',
      List<Map<String, dynamic>>? assets,
      String body = 'Notes',
    }) =>
        {
          'tag_name': tag,
          'body': body,
          'assets': assets ??
              [
                {
                  'name': 'app-release.apk',
                  'browser_download_url':
                      'https://example.com/app-release.apk',
                },
              ],
        };

    test('extracts normalized version, apk url and notes', () {
      final info = UpdateInfo.parse(release());
      expect(info, isNotNull);
      expect(info!.version, '1.3.0'); // leading "v" stripped
      expect(info.apkUrl, 'https://example.com/app-release.apk');
      expect(info.notes, 'Notes');
    });

    test('picks the .apk asset among several', () {
      final info = UpdateInfo.parse(release(assets: [
        {
          'name': 'mapping.txt',
          'browser_download_url': 'https://example.com/mapping.txt',
        },
        {
          'name': 'EzzyDriver.apk',
          'browser_download_url': 'https://example.com/EzzyDriver.apk',
        },
      ]));
      expect(info?.apkUrl, 'https://example.com/EzzyDriver.apk');
    });

    test('returns null when no apk asset is attached', () {
      final info = UpdateInfo.parse(release(assets: [
        {
          'name': 'source.zip',
          'browser_download_url': 'https://example.com/source.zip',
        },
      ]));
      expect(info, isNull);
    });

    test('returns null when the tag is empty', () {
      expect(UpdateInfo.parse(release(tag: '')), isNull);
    });
  });
}
