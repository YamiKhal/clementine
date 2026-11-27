import 'package:clementine/services/updater.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('version comparison', () {
    expect(Updater.isNewer('1.2.0', '1.1.0'), isTrue);
    expect(Updater.isNewer('v1.10.0', '1.9.9'), isTrue);
    expect(Updater.isNewer('1.1.0', '1.1.0'), isFalse);
    expect(Updater.isNewer('1.0.9', '1.1.0'), isFalse);
    expect(Updater.isNewer('2.0', '1.9.9'), isTrue);
    expect(Updater.isNewer('1.2.0+7', '1.2.0'), isFalse);
  });
}
