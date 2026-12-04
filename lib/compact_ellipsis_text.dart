import 'package:flutter/widgets.dart';

/// Fits as much text as possible before a half-size ellipsis on the last line.
class CompactEllipsisText extends StatefulWidget {
  const CompactEllipsisText(
    this.text, {
    super.key,
    this.style,
    this.textAlign,
    this.maxLines = 1,
  }) : assert(maxLines > 0);

  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int maxLines;

  @override
  State<CompactEllipsisText> createState() => _CompactEllipsisTextState();
}

class _CompactEllipsisTextState extends State<CompactEllipsisText> {
  final _painter = TextPainter();

  @override
  void dispose() {
    _painter.dispose();
    super.dispose();
  }

  TextSpan _fit(TextSpan full, TextSpan ellipsis, double width) {
    bool fits(TextSpan span) {
      _painter
        ..text = span
        ..layout(maxWidth: width);
      return !_painter.didExceedMaxLines &&
          _painter.computeLineMetrics().every((line) => line.width <= width);
    }

    if (fits(full)) return full;

    final text = widget.text;
    final ends = [0];
    for (final character in text.characters) {
      ends.add(ends.last + character.length);
    }
    TextSpan prefix(int count) => TextSpan(
      style: full.style,
      text: text.substring(0, ends[count]).trimRight(),
      semanticsLabel: text,
      children: [ellipsis],
    );

    var low = 0;
    var high = ends.length - 1;
    while (low < high) {
      final middle = (low + high + 1) ~/ 2;
      if (fits(prefix(middle))) {
        low = middle;
      } else {
        high = middle - 1;
      }
    }
    return prefix(low);
  }

  @override
  Widget build(BuildContext context) {
    final defaults = DefaultTextStyle.of(context);
    final base = defaults.style.merge(widget.style);
    // Scale the surrounding type once so the marker stays exactly half size
    // even when the platform uses nonlinear accessibility font scaling.
    final size = MediaQuery.textScalerOf(context).scale(base.fontSize ?? 14);
    final spacing = MediaQuery.maybeLetterSpacingOverrideOf(context);
    final style = base.copyWith(
      fontSize: size,
      fontWeight: MediaQuery.boldTextOf(context) ? FontWeight.bold : null,
      height: MediaQuery.maybeLineHeightScaleFactorOverrideOf(context),
      letterSpacing: spacing,
      wordSpacing: MediaQuery.maybeWordSpacingOverrideOf(context),
    );
    final full = TextSpan(text: widget.text, style: style);
    final ellipsis = TextSpan(
      text: '…',
      semanticsLabel: '',
      style: TextStyle(
        fontSize: size / 2,
        letterSpacing: spacing ?? (style.letterSpacing ?? 0) / 2,
      ),
    );
    final align = widget.textAlign ?? defaults.textAlign ?? TextAlign.start;
    _painter
      ..textAlign = align
      ..textDirection = Directionality.of(context)
      ..locale = Localizations.maybeLocaleOf(context)
      ..maxLines = widget.maxLines;
    // AlertDialog queries its content's intrinsic width before laying it out.
    final unwrapped = _fit(full, ellipsis, double.infinity);
    _painter
      ..text = unwrapped
      ..layout();
    final naturalWidth = _painter.maxIntrinsicWidth.ceilToDouble();
    return SizedBox(
      width: naturalWidth,
      child: LayoutBuilder(
        builder: (context, bounds) => Text.rich(
          naturalWidth <= bounds.maxWidth
              ? unwrapped
              : _fit(full, ellipsis, bounds.maxWidth),
          maxLines: widget.maxLines,
          textAlign: align,
          textScaler: TextScaler.noScaling,
          softWrap: true,
          overflow: TextOverflow.clip,
        ),
      ),
    );
  }
}
