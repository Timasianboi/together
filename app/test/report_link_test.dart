import 'package:flutter_test/flutter_test.dart';
import 'package:together/features/activity/shortcuts_setup_screen.dart';

void main() {
  test('report links carry the key and an encoded report', () {
    final link = Uri.parse(reportLink('abc123', 'tiktok open'));
    expect(link.path, endsWith('/functions/v1/report'));
    expect(link.queryParameters, {'key': 'abc123', 'do': 'tiktok open'});
    expect(reportLink('k', 'close'), endsWith('?key=k&do=close'));
  });
}
