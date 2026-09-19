import 'package:flutter_test/flutter_test.dart';

import 'package:shravanam/core/format.dart';

void main() {
  test('formats a clock time', () {
    expect(fmtClock(const Duration(minutes: 18, seconds: 42)), '18:42');
  });
}
