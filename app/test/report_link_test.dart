import 'package:flutter_test/flutter_test.dart';
import 'package:together/features/activity/shortcuts_setup_screen.dart';

void main() {
  test('per-app report links carry the key and an encoded report', () {
    final link = Uri.parse(reportLink('abc123', 'tiktok open'));
    expect(link.path, endsWith('/functions/v1/report'));
    expect(link.queryParameters, {'key': 'abc123', 'do': 'tiktok open'});
  });

  test('multi-app link ends with app= so Shortcut Input can be appended', () {
    final link = autoLink('abc123', 'open');
    expect(link, endsWith('&app='));
    expect(Uri.parse('${link}TikTok').queryParameters, {'key': 'abc123', 'do': 'open', 'app': 'TikTok'});
  });
}
