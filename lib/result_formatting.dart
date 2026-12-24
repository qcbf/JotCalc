enum ResultGrouping {
  none(0),
  thousands(3),
  tenThousands(4);

  const ResultGrouping(this.groupSize);

  final int groupSize;
}

const _resultGroupingSeparator = '\u202f';
final _decimalResult = RegExp(r'^([−-]?)([0-9]+)(\.[0-9]+)?$');

/// Adds subtle digit grouping to a decimal result for visual display.
///
/// The stored and copied result remains unchanged. Values that are not plain
/// decimal numbers are returned as-is so this formatter does not alter other
/// calculator representations.
String formatResult(String value, ResultGrouping grouping) {
  if (grouping == ResultGrouping.none) return value;
  final match = _decimalResult.firstMatch(value);
  if (match == null) return value;

  final integer = match.group(2)!;
  final firstGroupLength = integer.length % grouping.groupSize;
  final buffer = StringBuffer(match.group(1)!);
  final firstEnd = firstGroupLength == 0
      ? grouping.groupSize
      : firstGroupLength;
  buffer.write(integer.substring(0, firstEnd));
  for (
    var offset = firstEnd;
    offset < integer.length;
    offset += grouping.groupSize
  ) {
    buffer
      ..write(_resultGroupingSeparator)
      ..write(integer.substring(offset, offset + grouping.groupSize));
  }
  buffer.write(match.group(3) ?? '');
  return buffer.toString();
}
