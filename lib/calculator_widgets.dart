import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show kDoubleTapTimeout;
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_localization.dart';
import 'button_feedback.dart';
import 'calculation.dart';
import 'calculator_store.dart';
import 'compact_ellipsis_text.dart';
import 'result_formatting.dart';

const _tabularFigures = [FontFeature.tabularFigures()];
const _historyActionIconSize = 20.0;
const _historyActionColor = Color(0xFF828282);

final historyActionButtonStyle = IconButton.styleFrom(
  foregroundColor: _historyActionColor,
  disabledForegroundColor: _historyActionColor.withValues(alpha: 0.5),
  padding: EdgeInsets.zero,
  iconSize: _historyActionIconSize,
);

class SettingsButton extends StatelessWidget {
  const SettingsButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: AppStrings.of(context).settings,
    onPressed: ButtonFeedback.of(context).wrap(onPressed),
    style: historyActionButtonStyle,
    icon: const HistoryActionIcon.settings(),
  );
}

enum _HistoryActionSymbol { settings, trash, resize }

class HistoryActionIcon extends StatelessWidget {
  const HistoryActionIcon.settings({super.key})
    : _symbol = _HistoryActionSymbol.settings;

  const HistoryActionIcon.trash({super.key})
    : _symbol = _HistoryActionSymbol.trash;

  const HistoryActionIcon.resize({super.key})
    : _symbol = _HistoryActionSymbol.resize;

  final _HistoryActionSymbol _symbol;

  @override
  Widget build(BuildContext context) {
    final iconTheme = IconTheme.of(context);
    return CustomPaint(
      size: Size.square(iconTheme.size ?? _historyActionIconSize),
      painter: _HistoryActionPainter(
        _symbol,
        iconTheme.color ?? _historyActionColor,
      ),
    );
  }
}

class _HistoryActionPainter extends CustomPainter {
  const _HistoryActionPainter(this.symbol, this.color);

  static const _toothCount = 6;
  static const _toothAngle = 2 * math.pi / _toothCount;
  static const _toothProfile = [
    (angleFraction: -0.29, radius: 6.0),
    (angleFraction: -0.15, radius: 7.8),
    (angleFraction: 0.15, radius: 7.8),
    (angleFraction: 0.29, radius: 6.0),
  ];
  static final _settingsOutline = Path()
    ..addPolygon([
      for (var tooth = 0; tooth < _toothCount; tooth++)
        for (final point in _toothProfile)
          Offset.fromDirection(
            (tooth + point.angleFraction) * _toothAngle - math.pi / 2,
            point.radius,
          ),
    ], true)
    ..addOval(Rect.fromCircle(center: Offset.zero, radius: 2.65));

  static final _trashOutline = Path()
    ..moveTo(-5.5, -4.2)
    ..lineTo(5.5, -4.2)
    ..moveTo(-2.1, -4.2)
    ..lineTo(-2.1, -5.8)
    ..quadraticBezierTo(-2.1, -6.6, -1.3, -6.6)
    ..lineTo(1.3, -6.6)
    ..quadraticBezierTo(2.1, -6.6, 2.1, -5.8)
    ..lineTo(2.1, -4.2)
    ..moveTo(-4.4, -4.2)
    ..lineTo(-3.8, 5.2)
    ..quadraticBezierTo(-3.7, 6.5, -2.4, 6.5)
    ..lineTo(2.4, 6.5)
    ..quadraticBezierTo(3.7, 6.5, 3.8, 5.2)
    ..lineTo(4.4, -4.2);

  static final _resizeOutline = _buildResizeOutline();

  static Path _buildResizeOutline() {
    final path = Path();
    for (final x in const [-2.05, 2.05]) {
      for (final y in const [-4.5, 0.0, 4.5]) {
        path
          ..moveTo(x, y - 0.4)
          ..lineTo(x, y + 0.4);
      }
    }
    return path;
  }

  final _HistoryActionSymbol symbol;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final outline = switch (symbol) {
      _HistoryActionSymbol.settings => _settingsOutline,
      _HistoryActionSymbol.trash => _trashOutline,
      _HistoryActionSymbol.resize => _resizeOutline,
    };
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(size.shortestSide / _historyActionIconSize);
    canvas.drawPath(
      outline,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 1.2,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _HistoryActionPainter oldDelegate) =>
      oldDelegate.symbol != symbol || oldDelegate.color != color;
}

class HistoryResizeHandle extends StatelessWidget {
  const HistoryResizeHandle({
    super.key,
    required this.fraction,
    required this.onDrag,
    required this.onDragDone,
    required this.onWiden,
    required this.onNarrow,
  });

  final double fraction;
  final ValueChanged<double> onDrag;
  final VoidCallback onDragDone;
  final VoidCallback onWiden;
  final VoidCallback onNarrow;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    return Semantics(
      label: strings.historyWidth((fraction * 100).round()),
      onIncrease: onWiden,
      onDecrease: onNarrow,
      child: Tooltip(
        message: strings.resizeHistory,
        excludeFromSemantics: true,
        child: MouseRegion(
          cursor: SystemMouseCursors.resizeLeftRight,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragUpdate: (details) => onDrag(details.delta.dx),
            onHorizontalDragEnd: (_) => onDragDone(),
            onHorizontalDragCancel: onDragDone,
            child: const Center(
              child: IconTheme(
                data: IconThemeData(
                  color: _historyActionColor,
                  size: _historyActionIconSize,
                ),
                child: HistoryActionIcon.resize(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class HistoryPane extends StatelessWidget {
  const HistoryPane({
    super.key,
    required this.header,
    required this.entries,
    required this.controller,
    required this.onCopy,
    required this.onRecall,
    required this.onDelete,
    this.resultGrouping = ResultGrouping.none,
    this.showDivider = false,
  });

  static const minimumInlineWidth = 3 * _historyActionIconSize;

  final Widget header;
  final List<HistoryEntry> entries;
  final ScrollController controller;
  final ValueChanged<HistoryEntry> onCopy;
  final ValueChanged<HistoryEntry> onRecall;
  final ValueChanged<HistoryEntry> onDelete;
  final ResultGrouping resultGrouping;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainerLow,
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              header,
              Expanded(
                child: entries.isEmpty
                    ? Align(
                        alignment: Alignment.bottomCenter,
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(
                            AppStrings.of(context).noHistory,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: colors.onSurfaceVariant,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      )
                    : ListView.builder(
                        controller: controller,
                        reverse: true,
                        padding: const EdgeInsets.fromLTRB(8, 2, 8, 8),
                        itemCount: entries.length,
                        itemBuilder: (context, index) {
                          final entry = entries[entries.length - index - 1];
                          return _HistoryRow(
                            key: ObjectKey(entry),
                            entry: entry,
                            resultGrouping: resultGrouping,
                            onCopy: () => onCopy(entry),
                            onRecall: () => onRecall(entry),
                            onDelete: () => onDelete(entry),
                          );
                        },
                      ),
              ),
            ],
          ),
          if (showDivider)
            Positioned(
              top: 0,
              right: 0,
              bottom: 0,
              width: 1,
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _PaperRule(Axis.vertical, colors.outline),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _HistoryRow extends StatefulWidget {
  const _HistoryRow({
    super.key,
    required this.entry,
    this.resultGrouping = ResultGrouping.none,
    required this.onCopy,
    required this.onRecall,
    required this.onDelete,
  });

  final HistoryEntry entry;
  final ResultGrouping resultGrouping;
  final VoidCallback onCopy;
  final VoidCallback onRecall;
  final VoidCallback onDelete;

  @override
  State<_HistoryRow> createState() => _HistoryRowState();
}

class _HistoryRowState extends State<_HistoryRow> {
  Timer? _doubleTapTimer;

  void _handleTap() {
    final doubleTapTimer = _doubleTapTimer;
    if (doubleTapTimer != null) {
      doubleTapTimer.cancel();
      _doubleTapTimer = null;
      widget.onRecall();
      return;
    }

    // Flutter Web can deliver a double-click as two separate semantic taps.
    _doubleTapTimer = Timer(kDoubleTapTimeout, () => _doubleTapTimer = null);
    widget.onCopy();
  }

  @override
  void dispose() {
    _doubleTapTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final colors = Theme.of(context).colorScheme;
    final entry = widget.entry;
    final vibration = ButtonFeedback.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 1,
          child: CustomPaint(
            painter: _PaperRule(
              Axis.horizontal,
              colors.outline.withValues(alpha: 0.6),
            ),
          ),
        ),
        Semantics(
          onTapHint: strings.copyResult,
          onLongPressHint: strings.delete,
          customSemanticsActions: {
            CustomSemanticsAction(label: strings.recallCalculation): () {
              vibration.play();
              widget.onRecall();
            },
          },
          child: InkWell(
            enableFeedback: false,
            onTap: Feedback.wrapForTap(vibration.wrap(_handleTap), context),
            onLongPress: vibration.wrap(widget.onDelete),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (entry.programmerFormat case final format?)
                    Text(
                      '${format.radix.label} · ${format.wordSize.label}',
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 10,
                      ),
                    ),
                  CompactEllipsisText(
                    entry.expression,
                    textAlign: TextAlign.right,
                    maxLines: 2,
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 11,
                      fontFeatures: _tabularFigures,
                    ),
                  ),
                  const SizedBox(height: 2),
                  CompactEllipsisText(
                    formatResult(entry.result, widget.resultGrouping),
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      fontFeatures: _tabularFigures,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PaperRule extends CustomPainter {
  const _PaperRule(this.axis, this.color);

  final Axis axis;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final vertical = axis == Axis.vertical;
    final length = vertical ? size.height : size.width;
    final mark = vertical ? 4.0 : 1.25;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var start = 0.0; start < length; start += mark + 3) {
      final end = math.min(start + mark, length);
      canvas.drawLine(
        vertical ? Offset(0.5, start) : Offset(start, 0.5),
        vertical ? Offset(0.5, end) : Offset(end, 0.5),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PaperRule oldDelegate) =>
      oldDelegate.axis != axis || oldDelegate.color != color;
}

class _ExpressionScrollBehavior extends MaterialScrollBehavior {
  const _ExpressionScrollBehavior();

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}

typedef _EquationLayout = ({double width, double suffixWidth, bool inline});

// RenderEditable reserves the cursor width and a one-pixel gap when wrapping.
const _cursorWidth = 2.0;
const _caretSpace = _cursorWidth + 1.0;

_EquationLayout _fitEquation(
  TextPainter expression,
  TextPainter? suffix,
  Size available,
) {
  expression.layout();
  suffix?.layout();
  final expressionWidth =
      expression.maxIntrinsicWidth.ceilToDouble() + _caretSpace;
  final suffixWidth = (suffix?.maxIntrinsicWidth ?? 0).ceilToDouble();
  final singleWidth = math.max(available.width, expressionWidth + suffixWidth);
  final baseline = expression.computeDistanceToActualBaseline(
    TextBaseline.alphabetic,
  );
  final suffixBaseline =
      suffix?.computeDistanceToActualBaseline(TextBaseline.alphabetic) ?? 0.0;
  final singleHeight =
      math.max(baseline, suffixBaseline) +
      math.max(
        expression.height - baseline,
        (suffix?.height ?? 0) - suffixBaseline,
      );
  double scale(double width, double height) => math.min(
    1.0,
    math.min(available.width / width, available.height / height),
  );
  final single = (width: singleWidth, suffixWidth: suffixWidth, inline: true);
  final singleScale = scale(singleWidth, singleHeight);
  // Prefer an intact equation (then an intact side of '=') when it can use
  // at least 80% of the font size that breaking it across more lines would allow.
  const keepTogether = 0.8;
  if (singleScale >= keepTogether) return single;

  double wrappedHeight(double width) {
    expression.layout(maxWidth: width - _caretSpace);
    suffix?.layout(maxWidth: width);
    return expression.height + (suffix?.height ?? 0);
  }

  var width = math.max(
    available.width,
    math.max(
      expression.preferredLineHeight + _caretSpace,
      suffix?.preferredLineHeight ?? 0.0,
    ),
  );
  final intactWidth = math.max(width, math.max(expressionWidth, suffixWidth));
  var height = wrappedHeight(width);
  if (height * available.width > available.height * width) {
    var upper = intactWidth;
    while (upper - width > 1) {
      final middle = (width + upper) / 2;
      if (wrappedHeight(middle) * available.width > available.height * middle) {
        width = middle;
      } else {
        upper = middle;
      }
    }
    width = upper;
    height = wrappedHeight(width);
  }

  final preferredScale = scale(width, height) * keepTogether;
  if (singleScale >= preferredScale) return single;
  if (scale(intactWidth, wrappedHeight(intactWidth)) >= preferredScale) {
    width = intactWidth;
  }
  return (width: width, suffixWidth: suffixWidth, inline: false);
}

class CalculationDisplay extends StatelessWidget {
  const CalculationDisplay({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onEdit,
    required this.isResult,
    this.largeFontSize = 38,
    this.smallFontSize = 16,
    this.allowAdvancedInput = false,
    this.inputFormatter,
    this.result,
    this.resultGrouping = ResultGrouping.none,
    this.issue,
    this.showError = false,
    this.onCopy,
    this.header,
    this.footer,
  });

  static const compactHeight = 64.0;

  static final _expressionFormatter = _formatter(RegExp(r'^[0-9.+−×÷% ]*$'));
  static final _advancedExpressionFormatter = _formatter(
    RegExp(r'^[0-9A-Za-z.+−×÷%(),&|^~<> ]*$'),
  );

  static TextInputFormatter _formatter(RegExp allowedCharacters) =>
      TextInputFormatter.withFunction((previous, next) {
        final text = normalizeExpression(next.text);
        return allowedCharacters.hasMatch(text)
            ? next.copyWith(text: text)
            : previous;
      });

  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onEdit;
  final bool isResult;
  final bool allowAdvancedInput;
  final double largeFontSize;
  final double smallFontSize;
  final TextInputFormatter? inputFormatter;
  final String? result;
  final ResultGrouping resultGrouping;
  final CalculationIssue? issue;
  final bool showError;
  final VoidCallback? onCopy;
  final Widget? header;
  final Widget? footer;

  Widget _buildEquation(BuildContext context) {
    final strings = AppStrings.of(context);
    final vibration = ButtonFeedback.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final style = theme.textTheme.bodyLarge!.copyWith(
      fontFeatures: _tabularFigures,
      letterSpacing: MediaQuery.maybeLetterSpacingOverrideOf(context) ?? 0.45,
      wordSpacing: MediaQuery.maybeWordSpacingOverrideOf(context),
      height: MediaQuery.maybeLineHeightScaleFactorOverrideOf(context) ?? 1.12,
    );
    final secondarySize = largeFontSize * 0.6;
    final bold = MediaQuery.boldTextOf(context);
    final expressionStyle = style.copyWith(
      color: isResult ? colors.onSurfaceVariant : colors.onSurface,
      fontSize: isResult ? secondarySize : largeFontSize,
      fontWeight: bold
          ? FontWeight.bold
          : (isResult ? FontWeight.w400 : FontWeight.w600),
    );
    final hasFailed =
        issue != null && (showError || issue != CalculationIssue.incomplete);
    final suffixStyle = style.copyWith(
      color: hasFailed
          ? colors.error
          : (result == null ? colors.onSurfaceVariant : colors.primary),
      fontSize: isResult ? largeFontSize : secondarySize,
      fontWeight: bold
          ? FontWeight.bold
          : (isResult ? FontWeight.w600 : FontWeight.w500),
    );
    final suffix =
        '=${result == null ? '??' : formatResult(result!, resultGrouping)}';
    final copy = result == null ? null : vibration.wrap(onCopy);
    final editor = Semantics(
      label: strings.expression,
      child: ScrollConfiguration(
        behavior: const _ExpressionScrollBehavior(),
        child: TextField(
          controller: controller,
          focusNode: focusNode,
          onTap: onEdit,
          contextMenuBuilder: (context, editable) {
            if (SystemContextMenu.isSupportedByField(editable)) {
              return SystemContextMenu.editableText(
                editableTextState: editable,
              );
            }
            return AdaptiveTextSelectionToolbar.buttonItems(
              anchors: editable.contextMenuAnchors,
              buttonItems: [
                for (final item in editable.contextMenuButtonItems)
                  item.copyWith(onPressed: vibration.wrap(item.onPressed)),
              ],
            );
          },
          showCursor: !isResult,
          keyboardType: TextInputType.none,
          inputFormatters: [
            inputFormatter ??
                (allowAdvancedInput
                    ? _advancedExpressionFormatter
                    : _expressionFormatter),
          ],
          autocorrect: false,
          enableSuggestions: false,
          maxLines: null,
          textDirection: TextDirection.ltr,
          textAlign: TextAlign.right,
          scrollPhysics: const NeverScrollableScrollPhysics(),
          scrollPadding: EdgeInsets.zero,
          cursorColor: colors.primary,
          cursorWidth: _cursorWidth,
          style: expressionStyle,
          decoration: null,
        ),
      ),
    );
    final resultLabel = Semantics(
      label: isResult ? strings.result : strings.previewResult,
      liveRegion: isResult,
      button: copy != null,
      onTapHint: copy == null ? null : strings.copyResult,
      child: MouseRegion(
        cursor: copy == null ? MouseCursor.defer : SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: copy,
          child: Text(
            suffix,
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.right,
            strutStyle: StrutStyle.fromTextStyle(
              suffixStyle,
              forceStrutHeight: true,
            ),
            style: suffixStyle,
          ),
        ),
      ),
    );

    return LayoutBuilder(
      builder: (context, bounds) => ValueListenableBuilder<TextEditingValue>(
        valueListenable: controller,
        child: editor,
        builder: (context, value, editor) {
          if (bounds.biggest.isEmpty) return const SizedBox.shrink();
          TextPainter measure(String text, TextStyle runStyle) => TextPainter(
            text: TextSpan(text: text, style: runStyle),
            textDirection: TextDirection.ltr,
            textScaler: MediaQuery.textScalerOf(context),
            locale: Localizations.localeOf(context),
            strutStyle: StrutStyle.fromTextStyle(
              runStyle,
              forceStrutHeight: true,
            ),
            textHeightBehavior: DefaultTextHeightBehavior.maybeOf(context),
          );
          final expressionPainter = measure(value.text, expressionStyle);
          final hasInput = value.text.trim().isNotEmpty;
          final suffixPainter = hasInput ? measure(suffix, suffixStyle) : null;
          final layout = _fitEquation(
            expressionPainter,
            suffixPainter,
            bounds.biggest,
          );
          expressionPainter.dispose();
          suffixPainter?.dispose();
          return FittedBox(
            alignment: Alignment.bottomRight,
            fit: BoxFit.scaleDown,
            child: SizedBox(
              width: layout.width,
              child: Flex(
                direction: layout.inline ? Axis.horizontal : Axis.vertical,
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: layout.inline
                    ? CrossAxisAlignment.baseline
                    : CrossAxisAlignment.end,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  SizedBox(
                    width: layout.inline
                        ? layout.width - layout.suffixWidth
                        : layout.width,
                    child: editor!,
                  ),
                  if (hasInput)
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: layout.inline
                            ? layout.suffixWidth
                            : layout.width,
                      ),
                      child: resultLabel,
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final colors = Theme.of(context).colorScheme;
    final error = showError && issue != null
        ? strings.calculationIssueLabel(issue!)
        : null;
    final body = GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: () {
        onEdit();
        focusNode.requestFocus();
        controller.selection = TextSelection.collapsed(
          offset: controller.text.length,
        );
      },
      child: LayoutBuilder(
        builder: (context, bounds) => Padding(
          padding: EdgeInsets.symmetric(
            horizontal: math.min(8, bounds.maxWidth * 0.05),
            vertical: math.min(5, bounds.maxHeight * 0.1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _buildEquation(context)),
              if (error != null)
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: bounds.maxHeight / 3),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Semantics(
                      liveRegion: true,
                      label: strings.calculationError,
                      child: Text(
                        error,
                        style: TextStyle(
                          color: colors.error,
                          fontSize: smallFontSize,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    final borderRadius = BorderRadius.circular(12);
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        border: Border.all(
          color: error == null ? colors.outlineVariant : colors.error,
        ),
        borderRadius: borderRadius,
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ?header,
            Expanded(child: body),
            ?footer,
          ],
        ),
      ),
    );
  }
}

// Scale the equation in units of key rows. In shorter windows, let the keys
// reach their touch height first while keeping room to edit a wrapped equation.
double calculatorDisplayHeight(
  double availableHeight, {
  required int keyRows,
  required double gap,
}) {
  const displayRows = 2.5;
  final preferred = availableHeight * displayRows / (keyRows + displayRows);
  final touchKeypad = keyRows * kMinInteractiveDimension + (keyRows - 1) * gap;
  return math.min(
    preferred,
    math.max(CalculationDisplay.compactHeight, availableHeight - touchKeypad),
  );
}

class CalculatorKeypad extends StatelessWidget {
  const CalculatorKeypad({
    super.key,
    required this.gap,
    required this.onKey,
    this.onHoldEquals,
  });

  static const _keys = [
    ['C', '⌫', '%', '÷'],
    ['7', '8', '9', '×'],
    ['4', '5', '6', '−'],
    ['1', '2', '3', '+'],
    ['00', '0', '.', '='],
  ];

  static int get rowCount => _keys.length;

  final double gap;
  final ValueChanged<String> onKey;
  final VoidCallback? onHoldEquals;

  @override
  Widget build(BuildContext context) => Column(
    spacing: gap,
    children: [
      for (final row in _keys)
        Expanded(
          child: Row(
            spacing: gap,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final symbol in row)
                Expanded(
                  child: CalculatorKeyButton(
                    key: ValueKey('key-$symbol'),
                    symbol: symbol,
                    onTap: () => onKey(symbol),
                    onLongPress: symbol == '=' ? onHoldEquals : null,
                  ),
                ),
            ],
          ),
        ),
    ],
  );
}

enum CalculatorKeyRole { digit, operator, edit, equals }

class CalculatorKeyButton extends StatelessWidget {
  const CalculatorKeyButton({
    super.key,
    required this.symbol,
    required this.onTap,
    this.onLongPress,
    this.role,
    this.semanticLabel,
  });

  final String symbol;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final CalculatorKeyRole? role;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final colors = Theme.of(context).colorScheme;
    final kind =
        role ??
        switch (symbol) {
          'C' || '⌫' => CalculatorKeyRole.edit,
          '%' || '÷' || '×' || '−' || '+' => CalculatorKeyRole.operator,
          '=' => CalculatorKeyRole.equals,
          _ => CalculatorKeyRole.digit,
        };
    final (background, foreground) = switch (kind) {
      CalculatorKeyRole.edit => (
        colors.errorContainer,
        colors.onErrorContainer,
      ),
      CalculatorKeyRole.operator => (
        colors.secondaryContainer,
        colors.onSecondaryContainer,
      ),
      CalculatorKeyRole.equals => (colors.primary, colors.onPrimary),
      CalculatorKeyRole.digit => (
        colors.surfaceContainerHighest,
        colors.onSurface,
      ),
    };
    final label =
        semanticLabel ??
        switch (symbol) {
          'C' when kind == CalculatorKeyRole.edit => strings.clear,
          '⌫' => strings.backspace,
          '%' => strings.percent,
          '=' => strings.equals,
          _ => symbol,
        };
    final enabled = onTap != null;
    final vibration = ButtonFeedback.of(context);
    final tap = vibration.wrap(onTap);
    final longPress = vibration.wrap(onLongPress);

    return Semantics(
      label: label,
      button: true,
      enabled: enabled,
      onTap: tap,
      onLongPress: longPress,
      hint: onLongPress == null ? null : strings.holdToSave,
      excludeSemantics: true,
      child: Material(
        color: enabled
            ? background
            : colors.surfaceContainerHighest.withValues(alpha: 0.70),
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          enableFeedback: longPress == null,
          onTap: longPress == null ? tap : Feedback.wrapForTap(tap, context),
          onLongPress: longPress,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: symbol == '⌫'
                    ? Icon(
                        Icons.backspace_outlined,
                        color: foreground,
                        size: 22,
                      )
                    : Text(
                        symbol,
                        style: TextStyle(
                          color: enabled
                              ? foreground
                              : foreground.withValues(alpha: 0.32),
                          fontSize: switch (symbol) {
                            'C' when kind == CalculatorKeyRole.edit => 20,
                            'AC' ||
                            'AND' ||
                            'OR' ||
                            'XOR' ||
                            'NOT' ||
                            'MOD' => 16,
                            '00' || '%' => 22,
                            '=' => 26,
                            _ => 24,
                          },
                          fontWeight:
                              kind == CalculatorKeyRole.equals ||
                                  (kind == CalculatorKeyRole.edit &&
                                      symbol != '⌫')
                              ? FontWeight.w600
                              : FontWeight.w500,
                          fontFeatures: _tabularFigures,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
