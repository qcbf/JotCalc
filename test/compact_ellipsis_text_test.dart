import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jotcalc/compact_ellipsis_text.dart';

void main() {
  testWidgets('fits the last digit and a half-size ellipsis across resizes', (
    tester,
  ) async {
    const digits = '1234567890123456';
    Future<TextSpan> render(
      double width, {
      int lines = 1,
      double scale = 1,
      String value = digits,
    }) async {
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: width),
                child: IntrinsicWidth(
                  child: CompactEllipsisText(
                    value,
                    style: const TextStyle(fontFamily: 'Ahem', fontSize: 20),
                    maxLines: lines,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      return tester.widget<Text>(find.byType(Text)).textSpan! as TextSpan;
    }

    // At 20 pixels per digit, 92 pixels leave room for four digits and the
    // 10-pixel ellipsis. A full-size ellipsis would only leave room for three.
    final single = await render(92);
    expect(single.toPlainText(includeSemanticsLabels: false), '1234…');
    expect(single.children!.single.style!.fontSize, 10);
    expect(find.bySemanticsLabel(digits), findsOneWidget);
    final wrapped = await render(92, lines: 2);
    expect(wrapped.toPlainText(includeSemanticsLabels: false), '12345678…');
    final scaled = await render(184, scale: 2);
    expect(scaled.toPlainText(includeSemanticsLabels: false), '1234…');
    expect(scaled.children!.single.style!.fontSize, 20);
    final full = await render(400);
    expect(full.toPlainText(includeSemanticsLabels: false), digits);
    expect(full.children, isNull);

    // A hard break must still respect the line limit at an unbounded width.
    final hardBreak = await render(double.infinity, value: '12\n34');
    expect(hardBreak.toPlainText(includeSemanticsLabels: false), '12…');
    const joined = '12👩‍💻34567890';
    for (final width in [70.0, 90.0, 110.0]) {
      final span = await render(width, value: joined);
      expect(joined.characters.startsWith(span.text!.characters), isTrue);
    }
    expect(tester.takeException(), isNull);
  });
}
