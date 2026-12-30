import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String read(String path) => File(path).readAsStringSync();

void main() {
  test('double back to exit is wired on home with a 2 second window', () {
    final main = read('lib/main.dart');
    expect(main.contains('PopScope'), isTrue);
    expect(main.contains('canPop: false'), isTrue);
    expect(main.contains('Duration(seconds: 2)'), isTrue);
    expect(main.contains('SystemNavigator.pop()'), isTrue);
    expect(read('lib/l10n/app_en.arb').contains('Press back again to exit'),
        isTrue);
    expect(read('lib/l10n/app_ar.arb').contains('اضغط مرة ثانية للخروج'),
        isTrue);
  });

  test('no Arabic-Indic digits anywhere in lib or ARB', () {
    final banned = RegExp(r'[٠-٩۰-۹]');
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is File &&
          (entity.path.endsWith('.dart') || entity.path.endsWith('.arb'))) {
        expect(banned.hasMatch(entity.readAsStringSync()), isFalse,
            reason: '${entity.path} contains Arabic-Indic digits');
      }
    }
  });

  test('manifest asks for zero permissions and no package queries', () {
    final manifest =
        read('android/app/src/main/AndroidManifest.xml');
    expect('uses-permission'.allMatches(manifest).length, 1);
    expect(manifest.contains('DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION'),
        isTrue);
    expect(manifest.contains('tools:node="remove"'), isTrue);
    expect(manifest.contains('QUERY_ALL_PACKAGES'), isFalse);
    expect(manifest.contains('INTERNET'), isFalse);
    expect(manifest.contains('AD_ID'), isFalse);
  });

  test('package, target SDK and privacy URL are the required ones', () {
    final gradle = read('android/app/build.gradle.kts');
    expect(gradle.contains('applicationId = "com.azyaona.app"'), isTrue);
    expect(gradle.contains('targetSdk = 36'), isTrue);
    expect(gradle.contains('compileSdk = 36'), isTrue);
    expect(gradle.contains('hasReleaseKey'), isTrue);
    final config = read('lib/core/config/app_config.dart');
    expect(config.contains('https://roidnet.com/links/app-privacy.html'),
        isTrue);
    expect(config.contains("packageName = 'com.azyaona.app'"), isTrue);
  });

  test('people and items have clear text edit and delete actions', () {
    final main = read('lib/main.dart');
    expect(main.contains('Text(l10n.edit)'), isTrue);
    expect(main.contains('Text(l10n.delete)'), isTrue);
    expect(read('lib/l10n/app_en.arb').contains('"edit": "Edit"'), isTrue);
    expect(read('lib/l10n/app_ar.arb').contains('"edit": "تعديل"'), isTrue);
    expect(read('lib/l10n/app_ar.arb').contains('"delete": "حذف"'), isTrue);
  });

  test('no ads or tracking code in the app', () {
    final all = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .map((f) => f.readAsStringSync())
        .join('\n')
        .toLowerCase();
    for (final banned in [
      'google_mobile_ads',
      'admob',
      'firebase_analytics',
      'app_tracking_transparency',
      'revenuecat',
    ]) {
      expect(all.contains(banned), isFalse, reason: '$banned must not ship');
    }
  });
}
