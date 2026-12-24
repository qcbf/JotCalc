import 'package:flutter_test/flutter_test.dart';
import 'package:jotcalc/result_formatting.dart';

void main() {
  test('groups decimal results with a subtle space', () {
    expect(
      formatResult('1234567.89', ResultGrouping.thousands),
      '1\u202f234\u202f567.89',
    );
    expect(
      formatResult('−123456789', ResultGrouping.tenThousands),
      '−1\u202f2345\u202f6789',
    );
  });

  test('leaves unsupported values and disabled grouping unchanged', () {
    expect(formatResult('1234567', ResultGrouping.none), '1234567');
    expect(formatResult('ABCDEF', ResultGrouping.thousands), 'ABCDEF');
  });
}
