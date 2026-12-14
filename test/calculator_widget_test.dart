import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart'
    show kDoubleTapMinTime, kLongPressTimeout, PointerDeviceKind;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jotcalc/button_feedback.dart';
import 'package:jotcalc/calculator_store.dart';
import 'package:jotcalc/calculator_widgets.dart';
import 'package:jotcalc/main.dart';
import 'package:jotcalc/programmer_calculation.dart';
import 'package:jotcalc/programmer_panel.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

Finder _key(String key) => find.byKey(ValueKey('key-$key'));
Finder _programmerKey(String key) =>
    find.byKey(ValueKey('programmer-key-$key'));
Finder _radix(String radix) => find.byKey(ValueKey('programmer-radix-$radix'));
Finder _historyText(String text) =>
    find.descendant(of: find.byType(HistoryPane), matching: find.text(text));

Future<void> _start(
  WidgetTester tester,
  List<CalculatorSnapshot> saves, {
  CalculatorSnapshot snapshot = const CalculatorSnapshot(),
  Size size = const Size(390, 844),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    JotCalcApp(
      key: UniqueKey(),
      initialSnapshot: snapshot,
      onSave: (snapshot) async => saves.add(snapshot),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _press(WidgetTester tester, List<String> keys) async {
  for (final key in keys) {
    await tester.tap(_key(key));
    await tester.pump();
  }
}

CalculationDisplay _display(WidgetTester tester) =>
    tester.widget(find.byType(CalculationDisplay));

List<String> _captureClipboard() {
  final copies = <String>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'Clipboard.setData') {
      copies.add((call.arguments as Map)['text'] as String);
    }
    return null;
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );
  return copies;
}

void main() {
  testWidgets(
    'chooses a mode directly in settings and restores it from storage',
    (tester) async {
      final saves = <CalculatorSnapshot>[];
      await _start(
        tester,
        saves,
        snapshot: CalculatorSnapshot.fromJson({
          'settings': {
            'persistHistory': false,
            'portraitHistoryFraction': 0.25,
          },
        }),
        size: const Size(320, 440),
      );
      expect(find.byType(CalculatorKeypad), findsOneWidget);

      await tester.tap(find.byTooltip('设置'));
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('计算模式')).dy,
        lessThan(tester.getTopLeft(find.text('语言')).dy),
      );
      expect(find.text('标准模式'), findsOneWidget);
      await tester.tap(find.text('程序员模式'));
      await tester.pumpAndSettle();
      expect(find.byType(BackButton), findsNothing);
      expect(find.byType(ProgrammerPanel), findsOneWidget);
      final radixRow = tester.getTopLeft(_radix('dec')).dy;
      for (final radix in ProgrammerRadix.values) {
        final button = _radix(radix.name);
        expect(button.hitTestable(), findsOneWidget);
        expect(tester.getTopLeft(button).dy, radixRow);
      }
      expect(
        tester.getBottomLeft(_programmerKey('=')).dy,
        lessThanOrEqualTo(440),
      );
      tester.view.physicalSize = const Size(381, 452);
      await tester.pumpAndSettle();
      expect(find.byType(HistoryPane), findsOneWidget);
      await tester.tap(find.byTooltip('位编辑'));
      await tester.pumpAndSettle();
      final display = tester.getRect(find.byType(CalculationDisplay));
      final grid = tester.getRect(find.byType(Table));
      final lowBit = find.byKey(const ValueKey('programmer-bit-0'));
      final bit60 = tester.getRect(
        find.byKey(const ValueKey('programmer-bit-60')),
      );
      final index60 = tester.getRect(find.text('60'));
      expect(display.contains(tester.getCenter(_radix('hex'))), isTrue);
      expect(grid.left, closeTo(display.left, 0.5));
      expect(grid.right, closeTo(display.right, 0.5));
      expect(index60.center.dy, closeTo(bit60.center.dy, 0.5));
      expect(index60.left, greaterThan(bit60.right));
      expect(lowBit.hitTestable(), findsOneWidget);
      expect(tester.getBottomLeft(lowBit).dy, lessThanOrEqualTo(452));
      expect(saves.single.settings.mode, CalculatorMode.programmer);
      expect(saves.single.toJson().containsKey('history'), isFalse);

      final restored = CalculatorSnapshot.fromJson(
        jsonDecode(jsonEncode(saves.single.toJson())) as Map<String, dynamic>,
      );
      await _start(tester, saves, snapshot: restored);
      expect(find.byType(ProgrammerPanel), findsOneWidget);
      await tester.tap(find.byTooltip('设置'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('标准模式'));
      await tester.pumpAndSettle();
      expect(find.byType(BackButton), findsNothing);
      expect(find.byType(CalculatorKeypad), findsOneWidget);
      expect(saves.last.settings.mode, CalculatorMode.standard);
    },
  );

  testWidgets('Windows Alt shortcuts switch from focused input and settings', (
    tester,
  ) async {
    final saves = <CalculatorSnapshot>[];
    await _start(tester, saves);
    await _press(tester, ['4', '+', '2']);

    Future<void> switchWithAlt(LogicalKeyboardKey key) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(key);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.pumpAndSettle();
    }

    await switchWithAlt(LogicalKeyboardKey.digit2);
    expect(find.byType(ProgrammerPanel), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit5, character: '5');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(_display(tester).result, '5');
    expect(saves.last.history.single.programmerFormat, defaultProgrammerFormat);

    await tester.tap(find.byTooltip('设置'));
    await tester.pumpAndSettle();
    await switchWithAlt(LogicalKeyboardKey.digit1);
    expect(find.byType(BackButton), findsNothing);
    expect(find.byType(CalculatorKeypad), findsOneWidget);
    expect(_display(tester).controller.text, '4+2');
    expect(saves.last.settings.mode, CalculatorMode.standard);
    expect(_historyText('5'), findsNothing);

    await switchWithAlt(LogicalKeyboardKey.digit2);
    expect(_display(tester).result, '5');
    expect(_historyText('DEC · QWORD'), findsOneWidget);
  }, variant: const TargetPlatformVariant({TargetPlatform.windows}));

  testWidgets(
    'programmer keypad, radix, bits and history share the word size',
    (tester) async {
      final saves = <CalculatorSnapshot>[];
      await _start(
        tester,
        saves,
        size: const Size(960, 640),
        snapshot: const CalculatorSnapshot(
          settings: CalculatorSettings(mode: CalculatorMode.programmer),
        ),
      );

      Future<void> tap(Finder finder) async {
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      expect(
        tester.widget<CalculatorKeyButton>(_programmerKey('F')).onTap,
        isNull,
      );
      await tap(_radix('hex'));
      await tap(find.byTooltip('字长'));
      await tap(find.text('BYTE'));
      for (final symbol in ['7', 'F', '+', '1', '=']) {
        await tap(_programmerKey(symbol));
      }
      expect(_display(tester).result, '80');
      for (final radix in ProgrammerRadix.values) {
        final descendants = find.descendant(
          of: _radix(radix.name),
          matching: find.byType(Text),
        );
        expect(tester.widget<Text>(descendants).data, radix.label);
      }
      await tap(_radix('dec'));
      expect(_display(tester).controller.text, '127+1');
      expect(_display(tester).result, '−128');
      await tap(_radix('oct'));
      expect(_display(tester).controller.text, '177+1');
      expect(_display(tester).result, '200');
      await tap(_radix('bin'));
      expect(_display(tester).controller.text, '1111111+1');
      expect(_display(tester).result, '10000000');
      await tap(_radix('hex'));
      final restored = CalculatorSnapshot.fromJson(
        jsonDecode(jsonEncode(saves.single.toJson())) as Map<String, dynamic>,
      );
      expect(restored.history.single.programmerFormat, (
        radix: ProgrammerRadix.hex,
        wordSize: ProgrammerWordSize.byte,
      ));

      await tap(find.text('位编辑'));
      await tap(find.byKey(const ValueKey('programmer-bit-0')));
      expect(_display(tester).result, '81');
      await tap(find.byKey(const ValueKey('programmer-bit-7')));
      expect(_display(tester).result, '1');
      await tap(_radix('bin'));
      await tap(find.text('键盘'));
      expect(
        tester.widget<CalculatorKeyButton>(_programmerKey('2')).onTap,
        isNull,
      );

      await tester.tap(_historyText('80'));
      await tester.pump(kDoubleTapMinTime);
      await tester.tap(_historyText('80'));
      await tester.pumpAndSettle();
      expect(_display(tester).controller.text, '7F+1');
      expect(_display(tester).result, '80');
      expect(find.text('BYTE'), findsOneWidget);
    },
  );

  testWidgets(
    'tap into a confirmed expression and edit at the touched position',
    (tester) async {
      final saves = <CalculatorSnapshot>[];
      await _start(tester, saves);
      await _press(tester, ['2', '+', '3', '4']);
      double expressionSize() =>
          tester.widget<TextField>(find.byType(TextField)).style!.fontSize!;
      double resultSize() =>
          tester.widget<Text>(find.text('=36')).style!.fontSize!;
      final editingSize = expressionSize();
      final previewSize = resultSize();
      expect(previewSize, editingSize * 0.6);
      await _press(tester, ['=']);
      expect(expressionSize(), previewSize);
      expect(resultSize(), editingSize);
      expect(_display(tester).isResult, isTrue);
      expect(_display(tester).result, '36');
      expect(saves.single.history.single.expression, '2+34');

      final editable = tester
          .state<EditableTextState>(find.byType(EditableText))
          .renderEditable;
      final localCaret = editable.getLocalRectForCaret(
        const TextPosition(offset: 3),
      );
      await tester.tapAt(editable.localToGlobal(localCaret.center));
      await tester.pump();
      expect(_display(tester).isResult, isFalse);
      expect(expressionSize(), editingSize);
      expect(resultSize(), previewSize);
      expect(_display(tester).controller.selection.baseOffset, 3);
      expect(
        tester.widget<TextField>(find.byType(TextField)).keyboardType,
        TextInputType.none,
      );

      await _press(tester, ['⌫', '9']);
      expect(_display(tester).controller.text, '2+94');
      expect(_display(tester).result, '96');
      _display(tester).controller.selection = const TextSelection(
        baseOffset: 2,
        extentOffset: 4,
      );
      await _press(tester, ['5', '=']);
      expect(_display(tester).controller.text, '2+5');
      expect(saves.last.history.map((entry) => entry.result), ['36', '7']);
    },
  );

  testWidgets(
    'fits and copies a full 64-bit binary preview above the radix bar',
    (tester) async {
      final copies = _captureClipboard();
      final saves = <CalculatorSnapshot>[];
      await _start(
        tester,
        saves,
        snapshot: const CalculatorSnapshot(
          settings: CalculatorSettings(mode: CalculatorMode.programmer),
        ),
        size: const Size(381, 452),
      );
      await tester.tap(_radix('bin'));
      await tester.pump();
      final bits = '1' * 64;
      await tester.enterText(find.byType(TextField), bits);
      await tester.pump();
      final suffix = find.text('=$bits');
      final previewSize = tester.widget<Text>(suffix).style!.fontSize!;
      final paragraph = tester.renderObject<RenderParagraph>(suffix);
      final lastDigit = paragraph
          .getBoxesForSelection(
            TextSelection(
              baseOffset: bits.length,
              extentOffset: bits.length + 1,
            ),
          )
          .single
          .toRect();
      final lastCorner = paragraph.localToGlobal(lastDigit.bottomRight);
      expect(
        tester.getRect(find.byType(CalculationDisplay)).contains(lastCorner),
        isTrue,
      );
      expect(lastCorner.dy, lessThan(tester.getTopLeft(_radix('bin')).dy));
      await tester.tap(suffix);
      await tester.pump();
      expect(copies, [bits]);
      expect(_display(tester).controller.text, bits);
      expect(_display(tester).isResult, isTrue);
      expect(
        tester.widget<Text>(suffix).style!.fontSize,
        greaterThan(previewSize),
      );
      expect(saves, isEmpty);
    },
  );

  testWidgets('fits the whole editable equation after wrapping and resizing', (
    tester,
  ) async {
    final controller = TextEditingController(text: '2+3');
    final focusNode = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focusNode.dispose);

    Future<void> show(
      Size size,
      String result, {
      bool confirmed = false,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: TargetPlatform.windows),
          home: Scaffold(
            body: Center(
              child: SizedBox.fromSize(
                size: size,
                child: CalculationDisplay(
                  controller: controller,
                  focusNode: focusNode,
                  onEdit: () {},
                  isResult: confirmed,
                  largeFontSize: 28,
                  smallFontSize: 13,
                  result: result,
                ),
              ),
            ),
          ),
        ),
      );
    }

    final field = find.byType(EditableText);
    Rect caret(int offset) {
      final editable = tester.state<EditableTextState>(field).renderEditable;
      final rect = editable.getLocalRectForCaret(TextPosition(offset: offset));
      return Rect.fromPoints(
        editable.localToGlobal(rect.topLeft),
        editable.localToGlobal(rect.bottomRight),
      );
    }

    const size = Size(236, 110);
    await show(size, '5');
    final normalHeight = caret(0).height;
    final suffix = tester.getRect(find.text('=5'));
    expect(tester.getRect(field).overlaps(suffix), isFalse);
    expect(suffix.center.dy, inInclusiveRange(caret(3).top, caret(3).bottom));
    expect(suffix.left - caret(3).right, inInclusiveRange(-1.0, 3.0));

    controller.text = '${List.filled(120, '1+').join()}1';
    await show(size, '121');
    final end = controller.text.length;
    final scaledHeight = caret(0).height;
    expect(scaledHeight, lessThan(normalHeight));
    expect(caret(end).top, greaterThan(caret(0).bottom));
    final bounds = tester.getRect(find.byType(CalculationDisplay));
    final resultBounds = tester.getRect(find.text('=121'));
    expect(tester.getRect(field).overlaps(resultBounds), isFalse);
    expect(bounds.contains(caret(0).topLeft), isTrue);
    expect(bounds.contains(caret(end).bottomRight), isTrue);
    expect(bounds.contains(resultBounds.topLeft), isTrue);
    expect(bounds.contains(resultBounds.bottomRight), isTrue);
    expect(find.byType(Scrollbar), findsNothing);
    expect(
      tester.state<EditableTextState>(field).renderEditable.maxScrollExtent,
      0,
    );
    await tester.tapAt(caret(37).center);
    await tester.pump();
    expect(controller.selection.extentOffset, 37);

    await show(const Size(470, 225), '121');
    expect(caret(0).height, greaterThan(scaledHeight));
    controller.text = '2+3';
    await show(size, '5');
    expect(caret(0).height, closeTo(normalHeight, 0.01));
    await show(const Size(236, 24), '5');
    expect(caret(0).height, lessThan(normalHeight));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await show(const Size(480, 240), '5');
    expect(caret(0).height, greaterThan(normalHeight));
    expect(
      tester.getCenter(find.text('=5')).dy,
      inInclusiveRange(caret(3).top, caret(3).bottom),
    );
    await show(const Size(24, 160), '5');
    final narrow = tester.getRect(find.byType(CalculationDisplay));
    expect(narrow.contains(tester.getBottomRight(find.text('=5'))), isTrue);
    expect(caret(0).width, lessThan(1));

    // The formula may wrap at full width. It must never wrap around a result
    // column and leave only a fragment of the last operand beside the equals.
    for (final (formula, answer) in [
      ('100+100', '200'),
      ('1200×34+56÷8', '40807'),
    ]) {
      controller.text = formula;
      for (final confirmed in [false, true]) {
        for (var width = 12; width <= 720; width += 9) {
          final height = [22.0, 48.0, 96.0, 180.0][(width ~/ 9) % 4];
          await show(
            Size(width.toDouble(), height),
            answer,
            confirmed: confirmed,
          );
          final frame = tester
              .getRect(find.byType(CalculationDisplay))
              .inflate(0.01);
          final first = caret(0);
          final last = caret(formula.length);
          final label = tester.getRect(find.text('=$answer'));
          final because =
              '$formula, width $width, height $height, confirmed $confirmed';
          expect(
            frame.contains(first.center) && frame.contains(last.center),
            isTrue,
            reason: because,
          );
          expect(
            frame.contains(label.topLeft) && frame.contains(label.bottomRight),
            isTrue,
            reason: because,
          );
          if (label.top < tester.getBottomRight(field).dy - 0.1) {
            expect(
              first.center.dy,
              closeTo(last.center.dy, 0.1),
              reason: because,
            );
            expect(
              label.left - last.right,
              inInclusiveRange(-1.0, 4.0),
              reason: because,
            );
          }
        }
      }
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'previews and restores button vibration and silences taps and holds',
    (tester) async {
      const vibrationChannel = MethodChannel(
        'io.github.qcbf.jotcalc/button_vibration',
      );
      const defaultEffect = {'durationMs': 38, 'amplitude': 200};
      const lightEffect = {'durationMs': 20, 'amplitude': 128};
      const heavyEffect = {'durationMs': 55, 'amplitude': 240};
      final effects = <Object?>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(vibrationChannel, (call) async {
        expect(call.method, 'vibrate');
        effects.add(call.arguments);
        return null;
      });
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          effects.add(call.method);
        }
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(vibrationChannel, null);
        messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      });
      final saves = <CalculatorSnapshot>[];
      await _start(
        tester,
        saves,
        snapshot: CalculatorSnapshot.fromJson({
          'settings': {'saveHistoryOnLongPress': true},
        }),
      );

      Future<void> tap(Finder target, List<Object?> expected) async {
        await tester.tap(target);
        await tester.pumpAndSettle();
        expect(effects, expected);
        effects.clear();
      }

      final settings = find.byTooltip('设置');
      final vibration = find.text('按钮震动');
      final back = find.byType(BackButton);
      Finder option(String label) => find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text(label),
      );

      await tap(_key('1'), [defaultEffect]);
      await tap(settings, [defaultEffect]);
      await tap(vibration, [defaultEffect]);
      for (final label in ['无', '默认', '轻', '重']) {
        expect(option(label), findsOneWidget);
      }
      await tap(option('轻'), [lightEffect]);
      await tap(back, [lightEffect]);
      await tester.longPress(_key('='));
      await tester.pumpAndSettle();
      expect(effects, [lightEffect]);
      effects.clear();

      await tap(settings, [lightEffect]);
      await tap(vibration, [lightEffect]);
      await tap(option('重'), [heavyEffect]);
      final restored = CalculatorSnapshot.fromJson(saves.last.toJson());
      expect(restored.settings.buttonVibration, ButtonVibration.heavy);
      await _start(tester, saves, snapshot: restored);
      await tap(_key('2'), [heavyEffect]);

      await tap(settings, [heavyEffect]);
      await tap(vibration, [heavyEffect]);
      await tap(option('无'), []);
      expect(saves.last.settings.buttonVibration, ButtonVibration.none);
      await tap(back, []);
      await tap(_key('3'), []);
      await tester.longPress(_key('='));
      await tester.pumpAndSettle();
      expect(effects, isEmpty);
    },
    skip: kIsWeb,
    variant: const TargetPlatformVariant({TargetPlatform.android}),
  );

  for (final mode in CalculatorMode.values) {
    testWidgets(
      'shows an unknown result for unfinished or invalid input in ${mode.name}',
      (tester) async {
        await _start(
          tester,
          [],
          snapshot: CalculatorSnapshot(
            settings: CalculatorSettings(mode: mode),
          ),
        );
        final suffix = find.text('=??');
        final field = find.byType(TextField);
        final equals = mode == CalculatorMode.standard
            ? _key('=')
            : _programmerKey('=');
        expect(suffix, findsNothing);
        await tester.tap(equals);
        await tester.pump();
        expect(suffix, findsNothing);
        await tester.enterText(field, '100+');
        await tester.pump();
        expect(suffix, findsOneWidget);
        await tester.tap(equals);
        await tester.pump();
        expect(suffix, findsOneWidget);
        await tester.enterText(field, '100+100');
        await tester.pump();
        expect(find.text('=200'), findsOneWidget);
        await tester.enterText(field, '9/0');
        await tester.pump();
        expect(suffix, findsOneWidget);
        await tester.enterText(field, ' ');
        await tester.pump();
        expect(suffix, findsNothing);
      },
    );
  }

  testWidgets(
    'confirm once, continue from the result, and begin a fresh number',
    (tester) async {
      final saves = <CalculatorSnapshot>[];
      final copies = _captureClipboard();
      await _start(tester, saves);
      expect(find.text('=??'), findsNothing);
      await _press(tester, ['2', '+']);
      expect(find.text('=??'), findsOneWidget);
      expect(_display(tester).controller.text, '2+');
      await _press(tester, ['3']);
      await tester.tap(find.text('=5'));
      await tester.pump();
      expect(copies, ['5']);
      expect(_display(tester).isResult, isTrue);
      expect(saves, isEmpty);
      await _press(tester, ['=', '=']);
      expect(find.text('=5'), findsOneWidget);
      expect(saves.single.history.single.result, '5');
      await _press(tester, ['×', '4', '=']);
      expect(_display(tester).controller.text, '5×4');
      expect(_display(tester).result, '20');
      await _press(tester, ['9', '÷', '0', '=']);
      expect(_display(tester).controller.text, '9÷0');
      expect(find.text('=??'), findsOneWidget);
      expect(find.text('不能除以零'), findsOneWidget);
      expect(saves.last.history.map((entry) => entry.result), ['5', '20']);
    },
  );

  testWidgets('hardware input uses the keypad rules and result transitions', (
    tester,
  ) async {
    final saves = <CalculatorSnapshot>[];
    await _start(tester, saves);
    expect(_display(tester).focusNode.hasFocus, isFalse);

    Future<void> type(LogicalKeyboardKey key, [String? character]) async {
      expect(await tester.sendKeyEvent(key, character: character), isTrue);
      await tester.pump();
    }

    await type(LogicalKeyboardKey.digit1, '1');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await type(LogicalKeyboardKey.equal, '+');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await type(LogicalKeyboardKey.digit2, '2');
    await type(LogicalKeyboardKey.numpadMultiply, '*');
    await type(LogicalKeyboardKey.digit3, '3');
    await type(LogicalKeyboardKey.slash, '/');
    await type(LogicalKeyboardKey.digit2, '2');
    await type(LogicalKeyboardKey.minus, '-');
    await type(LogicalKeyboardKey.digit0, '0');
    expect(_display(tester).controller.text, '1+2×3÷2−0');
    expect(_display(tester).isResult, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.equal, character: '=');
    await tester.pump();
    expect(_display(tester).isResult, isFalse);
    expect(saves, isEmpty);
    await type(LogicalKeyboardKey.enter);
    expect(saves.single.history.single.result, '4');

    // The browser can return focus to the editor after confirmation.
    _display(tester).focusNode.requestFocus();
    await tester.pump();
    expect(_display(tester).isResult, isTrue);

    await type(LogicalKeyboardKey.numpadAdd, '+');
    await type(LogicalKeyboardKey.numpadDecimal, '.');
    await type(LogicalKeyboardKey.numpad5, '5');
    await type(LogicalKeyboardKey.numpadEnter);
    expect(saves.last.history.last.expression, '4+0.5');
    expect(_display(tester).result, '4.5');

    await tester.sendKeyDownEvent(LogicalKeyboardKey.numpad1, character: '1');
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.numpad1, character: '1');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.numpad1);
    await tester.pump();
    expect(_display(tester).controller.text, '11');
    await type(LogicalKeyboardKey.backspace);
    expect(_display(tester).controller.text, '1');
    _display(tester).focusNode.unfocus();
    await tester.pump();
    await type(LogicalKeyboardKey.delete);
    expect(_display(tester).controller.text, isEmpty);
    expect(_display(tester).result, isNull);
    expect(saves, hasLength(2));
  });

  for (final mode in CalculatorMode.values) {
    testWidgets('Delete edits focused input in ${mode.name} mode', (
      tester,
    ) async {
      await _start(
        tester,
        [],
        snapshot: CalculatorSnapshot(settings: CalculatorSettings(mode: mode)),
      );
      await tester.enterText(find.byType(TextField), '12+345');
      final display = _display(tester);
      expect(display.focusNode.hasFocus, isTrue);
      final controller = display.controller;

      controller.selection = const TextSelection.collapsed(offset: 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pump();
      expect(controller.text, '1+345');
      expect(controller.selection, const TextSelection.collapsed(offset: 1));

      controller.selection = const TextSelection(
        baseOffset: 5,
        extentOffset: 3,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pump();
      expect(controller.text, '1+3');
      expect(controller.selection, const TextSelection.collapsed(offset: 3));
      expect(_display(tester).result, '4');

      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pump();
      expect(controller.text, '1+3');

      display.focusNode.unfocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pump();
      expect(controller.text, isEmpty);
      expect(_display(tester).result, isNull);
    }, skip: kIsWeb); // Browser-native editing needs a real browser key event.
  }

  testWidgets(
    'desktop advanced keyboard input calculates, continues, and accepts pasted expressions',
    (tester) async {
      final saves = <CalculatorSnapshot>[];
      await _start(tester, saves);

      for (final (key, character) in [
        (LogicalKeyboardKey.keyP, 'p'),
        (LogicalKeyboardKey.keyO, 'o'),
        (LogicalKeyboardKey.keyW, 'w'),
        (LogicalKeyboardKey.digit9, '('),
        (LogicalKeyboardKey.digit2, '2'),
        (LogicalKeyboardKey.comma, ','),
        (LogicalKeyboardKey.space, ' '),
        (LogicalKeyboardKey.digit3, '3'),
        (LogicalKeyboardKey.digit0, ')'),
      ]) {
        await tester.sendKeyEvent(key, character: character);
        await tester.pump();
      }
      expect(_display(tester).controller.text, 'pow(2, 3)');
      expect(_display(tester).result, '8');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(saves.single.history.single.result, '8');

      await tester.sendKeyEvent(LogicalKeyboardKey.digit6, character: '^');
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.digit3, character: '3');
      await tester.pump();
      expect(_display(tester).controller.text, '8^3');
      expect(_display(tester).result, '11');

      await tester.enterText(find.byType(TextField), 'ABS(-3) + 17 mod 5');
      await tester.pump();
      expect(_display(tester).controller.text, 'ABS(−3) + 17 mod 5');
      expect(_display(tester).result, '5');
    },
    variant: const TargetPlatformVariant(
      kIsWeb
          ? {TargetPlatform.windows, TargetPlatform.macOS, TargetPlatform.linux}
          : {TargetPlatform.windows},
    ),
  );

  testWidgets(
    'mobile keeps basic input for hardware keys and pasted expressions',
    (tester) async {
      await _start(tester, []);
      await _press(tester, ['2', '0', '0', '+', '1', '0', '%']);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit9, character: '(');
      await tester.sendKeyEvent(LogicalKeyboardKey.keyP, character: 'p');
      await tester.pump();
      expect(_display(tester).controller.text, '200+10%');
      expect(_display(tester).result, '220');

      await tester.enterText(find.byType(TextField), 'pow(2, 3)');
      await tester.pump();
      expect(_display(tester).controller.text, '200+10%');
      expect(_display(tester).result, '220');
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  testWidgets(
    'hardware input replaces a selection and stays on the calculator',
    (tester) async {
      await _start(tester, []);
      await _press(tester, ['2', '+', '3', '4']);
      _display(tester).controller.selection = const TextSelection(
        baseOffset: 2,
        extentOffset: 4,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.digit5, character: '5');
      await tester.pump();
      expect(_display(tester).controller.text, '2+5');

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit9, character: '9');
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(_display(tester).controller.text, '2+5');

      await tester.tap(find.byTooltip('设置'));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.digit9, character: '9');
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(_display(tester).controller.text, '2+5');

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(_display(tester).isResult, isTrue);
      expect(_display(tester).result, '7');
    },
  );

  testWidgets(
    'manual history can save an already confirmed value exactly once and copy it',
    (tester) async {
      final saves = <CalculatorSnapshot>[];
      final copies = _captureClipboard();

      await _start(tester, saves);
      await tester.tap(find.byTooltip('设置'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('仅长按 = 或回车添加到历史'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      await _press(tester, ['1', '4']);
      final result = find.text('=14');
      final formula = find.byType(TextField);
      final previewSize = tester.widget<Text>(result).style!.fontSize;
      final editingSize = tester.widget<TextField>(formula).style!.fontSize;
      await tester.tap(result);
      await tester.pump();
      expect(copies, ['14']);
      expect(_display(tester).isResult, isTrue);
      expect(tester.widget<Text>(result).style!.fontSize, editingSize);
      expect(tester.widget<TextField>(formula).style!.fontSize, previewSize);
      expect(saves.single.history, isEmpty);
      final resultBounds = tester.getRect(result);
      final formulaBounds = tester.getRect(find.byType(EditableText));
      await tester.tap(result);
      await tester.pump();
      expect(copies, ['14', '14']);
      expect(find.text('已复制'), findsOneWidget);
      expect(tester.getRect(result), resultBounds);
      expect(tester.getRect(find.byType(EditableText)), formulaBounds);

      await tester.longPress(_key('='));
      await tester.pump();
      await tester.longPress(_key('='));
      await tester.pump();
      expect(saves.length, 2);
      expect(saves.last.history.single.result, '14');
      await _press(tester, ['9', '+', '2']);
      await tester.longPress(_key('='));
      await tester.pump();
      expect(_display(tester).isResult, isTrue);
      expect(saves.last.history.map((entry) => entry.result), ['14', '11']);
    },
  );

  testWidgets('short Enter computes and a held Enter saves once', (
    tester,
  ) async {
    final saves = <CalculatorSnapshot>[];
    await _start(
      tester,
      saves,
      snapshot: const CalculatorSnapshot(
        settings: CalculatorSettings(saveHistoryOnLongPress: true),
      ),
    );
    await _press(tester, ['2', '+', '3']);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(kLongPressTimeout);
    expect(_display(tester).isResult, isTrue);
    expect(saves, isEmpty);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
    await tester.pump(kLongPressTimeout - const Duration(milliseconds: 1));
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
    expect(saves, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
    expect(saves.single.history.single.result, '5');

    await _press(tester, ['9', '÷', '3']);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.numpadEnter);
    await tester.pump(kLongPressTimeout);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.numpadEnter);
    expect(saves.last.history.map((entry) => entry.result), ['5', '3']);

    await _press(tester, ['2']);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit9, character: '9');
    await tester.pump(kLongPressTimeout);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
    expect(_display(tester).controller.text, '9');
    expect(_display(tester).isResult, isFalse);
    expect(saves, hasLength(2));
  });

  testWidgets(
    'copies history on release, recalls on a second click, and confirms deletion',
    (tester) async {
      final saves = <CalculatorSnapshot>[];
      final copies = _captureClipboard();
      const operand = '123456789012345678901234567890123456789';
      const copiedEntry = HistoryEntry(
        expression: '$operand+0',
        result: operand,
      );
      await _start(
        tester,
        saves,
        size: const Size(316, 440),
        snapshot: const CalculatorSnapshot(
          history: [
            copiedEntry,
            HistoryEntry(expression: '2×4', result: '8'),
            HistoryEntry(expression: '3×3', result: '9'),
          ],
        ),
      );
      await _press(tester, ['1', '+']);
      final historyResult = _historyText(copiedEntry.result);
      String visibleText(Finder finder) => tester
          .widget<Text>(finder)
          .textSpan!
          .toPlainText(includeSemanticsLabels: false);
      expect(visibleText(historyResult), endsWith('…'));
      expect(visibleText(_historyText(copiedEntry.expression)), endsWith('…'));
      final resultBounds = tester.getRect(historyResult);
      final click = await tester.startGesture(
        resultBounds.center,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      expect(copies, isEmpty);
      await click.up();
      await tester.pump();
      expect(copies, [copiedEntry.result]);
      expect(_display(tester).controller.text, '1+');

      final feedback = find.text('已复制');
      expect(feedback, findsOneWidget);
      expect(_historyText('已复制'), findsNothing);
      expect(
        find.ancestor(of: feedback, matching: find.byType(CalculationDisplay)),
        findsNothing,
      );
      expect(tester.getRect(historyResult), resultBounds);
      await tester.pump(const Duration(seconds: 1));
      expect(feedback, findsNothing);

      await tester.tap(_historyText('8'), kind: PointerDeviceKind.mouse);
      await tester.pump(kDoubleTapMinTime);
      expect(copies, [copiedEntry.result, '8']);
      expect(_display(tester).controller.text, '1+');
      await tester.tap(_historyText('8'), kind: PointerDeviceKind.mouse);
      await tester.pump();
      expect(copies, [copiedEntry.result, '8']);
      expect(_display(tester).controller.text, '2×4');
      expect(_display(tester).isResult, isTrue);
      expect(saves, isEmpty);

      await tester.longPress(historyResult);
      await tester.pumpAndSettle();
      final confirmation = find.text('${copiedEntry.expression} = $operand');
      expect(visibleText(confirmation), endsWith('…'));
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      await tester.longPress(_historyText('9'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('本次运行不再提示'));
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(_historyText('9'), findsOneWidget);

      await tester.longPress(_historyText('9'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
        isFalse,
      );
      await tester.tap(find.text('本次运行不再提示'));
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      await tester.longPress(_historyText('8'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(saves.last.history.single, copiedEntry);

      final clearHistory = find.byWidgetPredicate(
        (widget) => widget is IconButton && widget.tooltip == '清空历史记录',
      );
      await tester.tap(clearHistory);
      await tester.pumpAndSettle();
      expect(find.text('清空全部历史记录？'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(historyResult, findsOneWidget);
      expect(saves, hasLength(2));

      await tester.tap(clearHistory);
      await tester.pumpAndSettle();
      await tester.tap(find.text('清空历史记录'));
      await tester.pumpAndSettle();
      expect(_historyText('暂无记录'), findsOneWidget);
      expect(saves.last.history, isEmpty);
      expect(tester.widget<IconButton>(clearHistory).onPressed, isNull);
      expect(_display(tester).controller.text, '2×4');
      expect(_display(tester).isResult, isTrue);
    },
  );

  testWidgets('recalling from the history drawer restores keyboard input', (
    tester,
  ) async {
    final saves = <CalculatorSnapshot>[];
    await _start(
      tester,
      saves,
      size: const Size(260, 590),
      snapshot: const CalculatorSnapshot(
        history: [HistoryEntry(expression: '12+3', result: '15')],
      ),
    );
    await tester.tap(find.byTooltip('历史记录'));
    await tester.pumpAndSettle();
    await tester.tap(_historyText('15'));
    await tester.pump(kDoubleTapMinTime);
    await tester.tap(_historyText('15'));
    await tester.pumpAndSettle();

    expect(_display(tester).isResult, isTrue);
    FocusManager.instance.rootScope.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.equal, character: '+');
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1, character: '1');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(saves.single.history.last.expression, '15+1');
    expect(_display(tester).result, '16');
  });

  testWidgets('hides the sidebar independently of history persistence', (
    tester,
  ) async {
    final saves = <CalculatorSnapshot>[];
    await _start(tester, saves);
    await _press(tester, ['1', '+', '2', '=']);

    await tester.tap(find.byTooltip('设置'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('显示历史记录'));
    await tester.tap(find.text('持久化历史'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byType(HistoryPane), findsNothing);
    expect(saves.last.toJson().containsKey('history'), isFalse);
    expect(saves.last.history.single.result, '3');
    await _press(tester, ['7', '=']);

    await tester.tap(find.byTooltip('设置'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('显示历史记录'));
    await tester.tap(find.text('持久化历史'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    final restored = CalculatorSnapshot.fromJson(
      jsonDecode(jsonEncode(saves.last.toJson())) as Map<String, dynamic>,
    );
    expect(restored.history.map((entry) => entry.result), ['3', '7']);
    expect(_historyText('3'), findsOneWidget);
  });

  testWidgets('switches languages immediately and restores the saved choice', (
    tester,
  ) async {
    final saves = <CalculatorSnapshot>[];
    final legacySnapshot = CalculatorSnapshot.fromJson({
      'settings': {'portraitHistoryFraction': 0.3},
      'history': [
        {'expression': '8×2', 'result': '16'},
      ],
    });
    await _start(
      tester,
      saves,
      snapshot: legacySnapshot,
      size: const Size(320, 440),
    );
    await _press(tester, ['9', '÷', '0', '=']);
    expect(find.text('不能除以零'), findsOneWidget);

    await tester.tap(find.byTooltip('设置'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('语言'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Language'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Show history'), 80);
    expect(find.text('Show history'), findsOneWidget);
    expect(find.byTooltip('Back'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(_display(tester).controller.text, '9÷0');
    expect(find.text('Cannot divide by zero'), findsOneWidget);

    await tester.longPress(_historyText('16'));
    await tester.pumpAndSettle();
    expect(find.text('Delete this history entry?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    final restored = CalculatorSnapshot.fromJson(
      jsonDecode(jsonEncode(saves.single.toJson())) as Map<String, dynamic>,
    );
    expect(restored.settings.portraitHistoryFraction, 0.3);
    expect(restored.history.single.result, '16');

    await _start(tester, saves, snapshot: restored);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('English'), findsOneWidget);
    await tester.tap(find.text('Language'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('简体中文'));
    await tester.pumpAndSettle();
    expect(find.text('设置'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('显示历史记录'), 80);
    expect(find.text('显示历史记录'), findsOneWidget);
  });

  testWidgets('shows the app version in the About row', (tester) async {
    PackageInfo.setMockInitialValues(
      appName: 'JotCalc',
      packageName: 'jotcalc',
      version: '2.3.4',
      buildNumber: '5',
      buildSignature: '',
    );
    await _start(tester, []);

    await tester.tap(find.byTooltip('设置'));
    await tester.pumpAndSettle();
    final about = find.widgetWithText(ListTile, '关于');
    await tester.scrollUntilVisible(about, 80);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: about, matching: find.text('2.3.4')),
      findsOneWidget,
    );
  });

  testWidgets('follows system theme and saves an explicit theme preference', (
    tester,
  ) async {
    final saves = <CalculatorSnapshot>[];
    final platform = tester.binding.platformDispatcher;
    platform.platformBrightnessTestValue = Brightness.dark;
    addTearDown(platform.clearPlatformBrightnessTestValue);
    const navigationInset = FakeViewPadding(bottom: 24);
    tester.view.padding = navigationInset;
    tester.view.viewPadding = navigationInset;
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewPadding);
    await _start(
      tester,
      saves,
      snapshot: CalculatorSnapshot.fromJson({'settings': <String, dynamic>{}}),
    );

    void expectTheme(Brightness brightness) {
      expect(
        Theme.of(tester.element(find.byType(Scaffold).last)).brightness,
        brightness,
      );
      final overlay = SystemChrome.latestStyle!;
      expect(overlay.systemNavigationBarColor, Colors.transparent);
      expect(overlay.systemNavigationBarDividerColor, Colors.transparent);
      expect(overlay.systemNavigationBarContrastEnforced, isFalse);
      expect(
        overlay.systemNavigationBarIconBrightness,
        brightness == Brightness.dark ? Brightness.light : Brightness.dark,
      );
    }

    expectTheme(Brightness.dark);
    expect(
      tester.getBottomLeft(_key('=')).dy,
      lessThanOrEqualTo(
        tester.view.physicalSize.height - navigationInset.bottom,
      ),
    );
    platform.platformBrightnessTestValue = Brightness.light;
    await tester.pumpAndSettle();
    expectTheme(Brightness.light);

    await tester.tap(find.byTooltip('设置'));
    await tester.pumpAndSettle();
    expect(find.text('跟随系统'), findsOneWidget);
    await tester.tap(find.text('主题'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('深色'));
    await tester.pumpAndSettle();
    expectTheme(Brightness.dark);

    await tester.tap(find.text('快捷操作'));
    await tester.pumpAndSettle();
    expect(find.textContaining('长按回车或 ='), findsOneWidget);
    expect(find.textContaining('双击可载入计算区'), findsOneWidget);
    await tester.tap(find.byType(TextButton));
    await tester.pumpAndSettle();

    final restored = CalculatorSnapshot.fromJson(
      jsonDecode(jsonEncode(saves.single.toJson())) as Map<String, dynamic>,
    );
    expect(restored.settings.themeMode, ThemeMode.dark);
    await _start(tester, saves, snapshot: restored);
    expectTheme(Brightness.dark);

    await tester.tap(find.byTooltip('设置'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('主题'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('浅色'));
    await tester.pumpAndSettle();
    platform.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    expectTheme(Brightness.light);
    expect(saves.last.settings.themeMode, ThemeMode.light);
  }, variant: const TargetPlatformVariant({TargetPlatform.android}));

  for (final mode in CalculatorMode.values) {
    testWidgets('sizes the ${mode.name} keypad continuously', (tester) async {
      const insets = FakeViewPadding(top: 24, bottom: 24);
      tester.view.padding = insets;
      tester.view.viewPadding = insets;
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);
      await _start(
        tester,
        [],
        snapshot: CalculatorSnapshot(settings: CalculatorSettings(mode: mode)),
      );
      final key = mode == CalculatorMode.standard ? _key : _programmerKey;
      final first = key(mode == CalculatorMode.standard ? 'C' : 'A');
      final last = key('=');
      final display = find.byType(CalculationDisplay);
      double keypadHeight() =>
          tester.getBottomLeft(last).dy - tester.getTopLeft(first).dy;
      Future<void> resize(Size size) async {
        tester.view.physicalSize = size;
        await tester.pump();
      }

      final phoneHeight = keypadHeight();
      expect(phoneHeight, greaterThan(tester.getSize(display).height * 1.9));
      expect(
        tester.getSize(key('1')).width,
        greaterThanOrEqualTo(mode == CalculatorMode.standard ? 48 : 44),
      );
      expect(
        tester.getSize(key('1')).height,
        greaterThan(mode == CalculatorMode.standard ? 90 : 75),
      );
      expect(last.hitTestable(), findsOneWidget);
      expect(tester.getBottomLeft(last).dy, lessThanOrEqualTo(844 - 24));
      await resize(const Size(390, 744));
      expect(phoneHeight - keypadHeight(), greaterThan(60));

      // Cross the former height, width, and orientation breakpoints.
      for (final (before, after) in [
        (const Size(390, 647), const Size(390, 649)),
        (const Size(960, 543), const Size(960, 545)),
        (const Size(359, 648), const Size(361, 648)),
        (const Size(600, 647), const Size(600, 649)),
      ]) {
        await resize(before);
        final oldKeypad = keypadHeight();
        final oldDisplay = tester.getRect(display);
        await resize(after);
        final newDisplay = tester.getRect(display);
        expect(keypadHeight(), closeTo(oldKeypad, 2.1));
        expect(newDisplay.height, closeTo(oldDisplay.height, 2.1));
        expect(newDisplay.left, closeTo(oldDisplay.left, 2.1));
      }

      final drawerWidth = mode == CalculatorMode.standard ? 277.0 : 368.0;
      await resize(Size(drawerWidth, 648));
      expect(find.byTooltip('历史记录'), findsOneWidget);
      final drawerHeight = keypadHeight();
      final drawerDisplay = tester.getSize(display).height;
      await resize(Size(drawerWidth + 2, 648));
      expect(find.byType(HistoryPane), findsOneWidget);
      expect(keypadHeight(), closeTo(drawerHeight, 1));
      expect(tester.getSize(display).height, closeTo(drawerDisplay, 1));
      expect(tester.takeException(), isNull);
    }, variant: const TargetPlatformVariant({TargetPlatform.android}));
  }

  testWidgets('a near-square sidebar follows the drag to its minimum', (
    tester,
  ) async {
    final saves = <CalculatorSnapshot>[];
    const size = Size(600, 600);
    await _start(
      tester,
      saves,
      size: size,
      snapshot: const CalculatorSnapshot(
        settings: CalculatorSettings(
          portraitHistoryFraction: 0.7,
          landscapeHistoryFraction: 0.18,
        ),
      ),
    );
    final pane = find.byType(HistoryPane);
    final drag = await tester.startGesture(
      tester.getCenter(find.byType(HistoryResizeHandle)),
    );
    await drag.moveBy(const Offset(24, 0));
    await tester.pump();
    final width = tester.getSize(pane).width;
    await drag.moveBy(const Offset(-12, 0));
    await tester.pump();
    expect(tester.getSize(pane).width, closeTo(width - 12, 0.01));
    await drag.moveBy(const Offset(-500, 0));
    await drag.up();
    await tester.pumpAndSettle();
    expect(tester.getSize(pane).width, HistoryPane.minimumInlineWidth);
    await _start(tester, saves, size: size, snapshot: saves.single);
    expect(tester.getSize(pane).width, HistoryPane.minimumInlineWidth);
  });

  testWidgets(
    'drag persists the portrait ratio and the narrow keypad remains usable',
    (tester) async {
      final saves = <CalculatorSnapshot>[];
      await _start(tester, saves);
      final pane = find.byType(HistoryPane);
      final initialWidth = tester.getSize(pane).width;
      final settings = find.descendant(
        of: pane,
        matching: find.byType(SettingsButton),
      );
      final clearHistory = find.byTooltip('清空历史记录');
      final resizeHandle = find.byType(HistoryResizeHandle);
      Finder actionIcon(Finder action) =>
          find.descendant(of: action, matching: find.byType(HistoryActionIcon));

      final settingsIcon = actionIcon(settings);
      final trashIcon = actionIcon(clearHistory);
      final resizeIcon = actionIcon(resizeHandle);
      void expectMatchingActionSizes() {
        expect(tester.getSize(settings), tester.getSize(clearHistory));
        expect(tester.getSize(settings), tester.getSize(resizeHandle));
      }

      Color iconColor(Finder finder) =>
          IconTheme.of(tester.element(finder)).color!;

      final disabledTrashColor = iconColor(trashIcon);
      expectMatchingActionSizes();
      for (final icon in [settingsIcon, trashIcon, resizeIcon]) {
        expect(tester.getSize(icon), const Size.square(20));
      }
      await tester.drag(resizeHandle, const Offset(32, 0));
      await tester.pumpAndSettle();
      final savedWidth = tester.getSize(pane).width;
      expect(savedWidth, greaterThan(initialWidth));
      final saved = saves.single;
      expect(
        saved.settings.portraitHistoryFraction,
        closeTo(savedWidth / 390, 0.001),
      );
      expect(saved.settings.landscapeHistoryFraction, 0.25);

      tester.view.physicalSize = const Size(320, 440);
      await tester.pumpAndSettle();
      expectMatchingActionSizes();
      expect(tester.getSize(_key('1')).width, greaterThanOrEqualTo(48));
      expect(tester.getSize(_key('1')).height, greaterThanOrEqualTo(44));
      await _press(tester, ['7', '=']);
      await tester.pumpAndSettle();
      final enabledTrashColor = iconColor(trashIcon);
      expect(enabledTrashColor, iconColor(settingsIcon));
      expect(enabledTrashColor, iconColor(resizeIcon));
      expect(enabledTrashColor.r, enabledTrashColor.g);
      expect(enabledTrashColor.g, enabledTrashColor.b);
      expect(disabledTrashColor.a, lessThan(enabledTrashColor.a));

      tester.view.physicalSize = const Size(844, 390);
      await tester.pumpAndSettle();
      expect(tester.getSize(pane).width, closeTo(211, 0.01));
      expect(_display(tester).result, '7');
      expect(tester.takeException(), isNull);

      await _start(tester, saves, snapshot: saved);
      expect(tester.getSize(pane).width, closeTo(savedWidth, 0.01));
      await tester.drag(resizeHandle, const Offset(-400, 0));
      await tester.pumpAndSettle();
      final minimum = tester.getSize(settingsIcon).width * 3;
      expect(tester.getSize(pane).width, closeTo(minimum, 0.01));
      expectMatchingActionSizes();
      final buttons = [
        settings,
        clearHistory,
        resizeHandle,
      ].map(tester.getRect).toList();
      expect(buttons[0].right, lessThanOrEqualTo(buttons[1].left));
      expect(buttons[1].right, lessThanOrEqualTo(buttons[2].left));
      await _start(tester, saves, snapshot: saves.last);
      expect(tester.getSize(pane).width, closeTo(minimum, 0.01));
      await tester.tap(settings);
      await tester.pumpAndSettle();
      expect(find.text('计算模式'), findsOneWidget);
    },
  );
}
