import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/gestures.dart' show kLongPressTimeout;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_localization.dart';
import 'calculation.dart';
import 'calculator_store.dart';
import 'calculator_widgets.dart';
import 'compact_ellipsis_text.dart';
import 'programmer_input.dart';
import 'programmer_panel.dart';
import 'settings_page.dart';

enum _DisplayPhase { editing, confirmed, error }

typedef _DisplayState = ({
  String? result,
  CalculationIssue? issue,
  _DisplayPhase phase,
});

class CalculatorPage extends StatefulWidget {
  const CalculatorPage({
    super.key,
    required this.initialSnapshot,
    required this.onSave,
    required this.onSettingsChanged,
  });

  final CalculatorSnapshot initialSnapshot;
  final Future<void> Function(CalculatorSnapshot) onSave;
  final ValueChanged<CalculatorSettings> onSettingsChanged;

  @override
  State<CalculatorPage> createState() => _CalculatorPageState();
}

class _CalculatorPageState extends State<CalculatorPage> {
  static const _minimumHistoryWidth = 96.0;
  static const _binaryOperators = '+−×÷';
  static final _trailingOperators = RegExp(r'[+−×÷]+\s*$');
  static final _trailingNumber = RegExp(r'[0-9.]+$');
  static final _numberEnd = RegExp(r'[0-9.]$');

  final _editor = TextEditingController();
  final _editorFocus = FocusNode();
  final _historyScroll = ScrollController();
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final _programmer = ProgrammerInput();
  final _display = ValueNotifier<_DisplayState>((
    result: null,
    issue: null,
    phase: _DisplayPhase.editing,
  ));

  late final bool _allowAdvancedInput = switch (defaultTargetPlatform) {
    TargetPlatform.windows => true,
    TargetPlatform.macOS || TargetPlatform.linux => kIsWeb,
    _ => false,
  };
  late final AppLifecycleListener _lifecycle;
  late CalculatorSettings _settings;
  late final List<HistoryEntry> _history;
  Route<void>? _settingsRoute;
  String _evaluatedExpression = '';
  OverlayEntry? _toast;
  Timer? _toastTimer;
  ({PhysicalKeyboardKey key, Timer timer})? _enterHold;
  bool _recordedCurrentResult = false;
  bool _skipDeleteConfirmation = false;
  bool _resizedHistory = false;

  @override
  void initState() {
    super.initState();
    _settings = widget.initialSnapshot.settings;
    _history = List.of(widget.initialSnapshot.history);
    _editor.addListener(_evaluateDraft);
    _programmer.addListener(_cancelEnterHold);
    _lifecycle = AppLifecycleListener(onInactive: _cancelEnterHold);
    FocusManager.instance.addEarlyKeyEventHandler(_onModeShortcut);
    FocusManager.instance.addLateKeyEventHandler(_onUnhandledKey);
  }

  @override
  void dispose() {
    FocusManager.instance.removeEarlyKeyEventHandler(_onModeShortcut);
    FocusManager.instance.removeLateKeyEventHandler(_onUnhandledKey);
    _lifecycle.dispose();
    _cancelEnterHold();
    _dismissToast();
    _editor.dispose();
    _editorFocus.dispose();
    _programmer.dispose();
    _historyScroll.dispose();
    _display.dispose();
    super.dispose();
  }

  void _evaluateDraft() {
    final expression = _editor.text;
    if (expression == _evaluatedExpression) return;
    _cancelEnterHold();
    _evaluatedExpression = expression;
    _recordedCurrentResult = false;

    String? result;
    CalculationIssue? issue;
    try {
      if (expression.trim().isNotEmpty) {
        result = evaluateExpression(
          expression,
          allowAdvanced: _allowAdvancedInput,
        );
      }
    } on CalculationException catch (error) {
      issue = error.issue;
    }

    _display.value = (
      result: result,
      issue: issue,
      phase: _DisplayPhase.editing,
    );
  }

  void _editExpression() {
    final display = _display.value;
    if (display.phase == _DisplayPhase.editing) return;
    _cancelEnterHold();
    _recordedCurrentResult = false;
    _display.value = (
      result: display.result,
      issue: display.issue,
      phase: _DisplayPhase.editing,
    );
  }

  void _replaceExpression(String expression, [int? offset]) {
    _editor.value = TextEditingValue(
      text: expression,
      selection: TextSelection.collapsed(offset: offset ?? expression.length),
    );
  }

  bool get _calculatorIsActive {
    final scaffold = _scaffoldKey.currentState;
    return ModalRoute.isCurrentOf(context) == true &&
        scaffold != null &&
        !(scaffold.hasDrawer && scaffold.isDrawerOpen);
  }

  bool get _isProgrammer => _settings.mode == CalculatorMode.programmer;

  FocusNode get _activeEditorFocus =>
      _isProgrammer ? _programmer.focusNode : _editorFocus;

  KeyEventResult _onModeShortcut(KeyEvent event) {
    if (defaultTargetPlatform != TargetPlatform.windows ||
        event is! KeyDownEvent ||
        event.synthesized) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    if (!keyboard.isAltPressed ||
        keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isShiftPressed) {
      return KeyEventResult.ignored;
    }

    final mode = switch (event.logicalKey) {
      LogicalKeyboardKey.digit1 => CalculatorMode.standard,
      LogicalKeyboardKey.digit2 => CalculatorMode.programmer,
      _ => null,
    };
    if (mode == null) return KeyEventResult.ignored;

    final settingsRoute = _settingsRoute;
    if (settingsRoute?.isCurrent == true) {
      settingsRoute!.navigator?.pop();
    } else if (ModalRoute.isCurrentOf(context) == true) {
      _scaffoldKey.currentState?.closeDrawer();
    } else {
      return KeyEventResult.ignored;
    }
    if (mode != _settings.mode) _applySettings(_settings.copyWith(mode: mode));
    return KeyEventResult.handled;
  }

  KeyEventResult _onHardwareKey(FocusNode scope, KeyEvent event) =>
      _handleHardwareKey(
        event,
        canConfirm: scope.hasPrimaryFocus || _activeEditorFocus.hasFocus,
      );

  // Closing a Web drawer can leave focus outside the calculator's scope.
  KeyEventResult _onUnhandledKey(KeyEvent event) =>
      _handleHardwareKey(event, canConfirm: true);

  KeyEventResult _handleHardwareKey(
    KeyEvent event, {
    required bool canConfirm,
  }) {
    if (event is KeyUpEvent) {
      if (_enterHold?.key == event.physicalKey) _cancelEnterHold();
      return KeyEventResult.ignored;
    }
    if (event.synthesized || !_calculatorIsActive) {
      return KeyEventResult.ignored;
    }

    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isAltPressed) {
      _cancelEnterHold();
      return KeyEventResult.ignored;
    }

    if (event.logicalKey == LogicalKeyboardKey.delete &&
        _activeEditorFocus.hasFocus) {
      return KeyEventResult.ignored;
    }

    final isEnter =
        event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter;
    if (isEnter && canConfirm) {
      if (event is KeyDownEvent) _pressEnter(event.physicalKey);
      return KeyEventResult.handled;
    }

    if (_isProgrammer) {
      if (event.character == '=' && canConfirm) {
        if (event is KeyDownEvent) _confirmProgrammer();
        return KeyEventResult.handled;
      }
      final key = switch (event.logicalKey) {
        LogicalKeyboardKey.delete => 'AC',
        LogicalKeyboardKey.backspace => '⌫',
        _ => _programmer.hardwareKey(event.character),
      };
      if (key == null) return KeyEventResult.ignored;
      _programmer.press(key);
      return KeyEventResult.handled;
    }

    final key = switch (event.logicalKey) {
      LogicalKeyboardKey.delete => 'C',
      LogicalKeyboardKey.backspace => '⌫',
      _ => switch (event.character) {
        '-' => '−',
        '*' => '×',
        '/' => '÷',
        final String character
            when character.length == 1 &&
                '0123456789+−×÷.%'.contains(character) =>
          character,
        final String character
            when _allowAdvancedInput &&
                character.length == 1 &&
                (character == ' ' || hasAdvancedSyntax(character)) =>
          character.toLowerCase(),
        _ => null,
      },
    };
    if (key == null) return KeyEventResult.ignored;

    _onKey(key);
    return KeyEventResult.handled;
  }

  void _pressEnter(PhysicalKeyboardKey key) {
    _cancelEnterHold();
    final confirm = _isProgrammer ? _confirmProgrammer : _confirm;
    confirm();
    final canRecord = _isProgrammer
        ? _programmer.canRecord
        : _display.value.result != null && !_recordedCurrentResult;
    if (!_settings.saveHistoryOnLongPress || !canRecord) {
      return;
    }
    _enterHold = (
      key: key,
      timer: Timer(kLongPressTimeout, () {
        _enterHold = null;
        if (_calculatorIsActive &&
            HardwareKeyboard.instance.isPhysicalKeyPressed(key)) {
          confirm(addToHistory: true);
        }
      }),
    );
  }

  void _cancelEnterHold() {
    _enterHold?.timer.cancel();
    _enterHold = null;
  }

  void _onKey(String key) {
    if (key == '=') {
      _confirm();
      return;
    }

    if (key == 'C') {
      _editExpression();
      _replaceExpression('');
      _editorFocus.requestFocus();
      return;
    }

    final display = _display.value;
    if (display.phase == _DisplayPhase.confirmed) {
      _editExpression();
      if (key == '⌫') {
        _editor.selection = TextSelection.collapsed(
          offset: _editor.text.length,
        );
      } else {
        final continueFromResult =
            _binaryOperators.contains(key) ||
            key == '%' ||
            (_allowAdvancedInput && '^&|<>m '.contains(key));
        _replaceExpression(continueFromResult ? display.result! : '');
      }
    }

    _editorFocus.requestFocus();
    final draft = _editor.text;
    final advancedDraft = _allowAdvancedInput && hasAdvancedSyntax(draft);
    final selection = _editor.selection;
    var start = selection.isValid ? selection.start : draft.length;
    final end = selection.isValid ? selection.end : draft.length;
    var insertion = key;

    if (key == '⌫') {
      if (start == end) {
        while (!advancedDraft && start > 0 && draft[start - 1] == ' ') {
          start--;
        }
        if (start > 0) start--;
      }
      insertion = '';
    } else if (!advancedDraft && start == end && end == draft.length) {
      final tail = draft.trimRight();
      if (key == '.') {
        final literal = _trailingNumber.firstMatch(tail)?.group(0);
        if (literal?.contains('.') ?? false) return;
        if (literal == null) insertion = '0.';
      } else if (key == '%') {
        if (!_numberEnd.hasMatch(tail)) return;
      } else if (_binaryOperators.contains(key)) {
        if (tail.isEmpty && key != '−') return;
        final trailing = _trailingOperators.firstMatch(draft);
        if (trailing != null) {
          final operator = trailing.group(0)!.trimRight();
          final addNegativeOperand =
              trailing.start > 0 &&
              key == '−' &&
              (operator == '×' || operator == '÷' || operator == '+');
          if (!addNegativeOperand) {
            start = trailing.start;
            if (start == 0 && key != '−') return;
          }
        }
      }
    }

    _replaceExpression(
      draft.replaceRange(start, end, insertion),
      start + insertion.length,
    );
  }

  void _confirm({bool addToHistory = false}) {
    final value = _display.value.result;
    if (value == null) {
      if (_editor.text.trim().isNotEmpty) {
        _display.value = (
          result: null,
          issue: _display.value.issue ?? CalculationIssue.invalid,
          phase: _DisplayPhase.error,
        );
      }
      return;
    }

    _showConfirmedResult(value);
    final record =
        !_recordedCurrentResult &&
        (addToHistory || !_settings.saveHistoryOnLongPress);
    if (record) {
      _recordedCurrentResult = true;
      _addHistory(HistoryEntry(expression: _editor.text, result: value));
    }
  }

  void _showConfirmedResult(String result) {
    _display.value = (
      result: result,
      issue: null,
      phase: _DisplayPhase.confirmed,
    );
    _editorFocus.unfocus();
  }

  void _confirmProgrammer({bool addToHistory = false}) {
    final entry = _programmer.confirm(
      record: addToHistory || !_settings.saveHistoryOnLongPress,
    );
    if (entry != null) _addHistory(entry);
  }

  void _addHistory(HistoryEntry entry) {
    setState(() => _history.add(entry));
    if (_historyScroll.hasClients) _historyScroll.jumpTo(0);
    if (_settings.persistHistory) _save();
  }

  void _recall(HistoryEntry entry) {
    _cancelEnterHold();
    if (entry.programmerFormat != null) {
      _programmer.recall(entry);
      return;
    }
    _evaluatedExpression = entry.expression;
    _replaceExpression(entry.expression);
    _recordedCurrentResult = true;
    _display.value = (
      result: entry.result,
      issue: null,
      phase: _DisplayPhase.confirmed,
    );
    _editorFocus.requestFocus();
  }

  Future<void> _deleteEntry(HistoryEntry entry) async {
    if (!_skipDeleteConfirmation) {
      final strings = AppStrings.of(context);
      var skip = false;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            scrollable: true,
            title: Text(strings.deleteConfirmation),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CompactEllipsisText(
                  '${entry.expression} = ${entry.result}',
                  maxLines: 3,
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(strings.skipDeleteConfirmation),
                  value: skip,
                  onChanged: (checked) =>
                      setDialogState(() => skip = checked ?? false),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(
                  MaterialLocalizations.of(context).cancelButtonLabel,
                ),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(strings.delete),
              ),
            ],
          ),
        ),
      );
      if (!mounted || confirmed != true) return;
      _skipDeleteConfirmation = skip;
    }

    if (_history.remove(entry)) {
      setState(() {});
      if (_settings.persistHistory) _save();
    }
  }

  Future<void> _clearHistory() async {
    final strings = AppStrings.of(context);
    final programmer = _isProgrammer;
    final hasProgrammerEntries = _history.any(
      (entry) => entry.programmerFormat != null,
    );
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(
          programmer || hasProgrammerEntries
              ? strings.clearModeHistoryConfirmation
              : strings.clearHistoryConfirmation,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(strings.clearHistory),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;

    setState(() {
      _history.removeWhere(
        (entry) => (entry.programmerFormat != null) == programmer,
      );
      if (programmer) {
        _programmer.resetRecorded();
      } else {
        _recordedCurrentResult = false;
      }
    });
    if (_settings.persistHistory) await _save();
  }

  void _copyCurrentResult() {
    final result = _isProgrammer ? _programmer.result : _display.value.result;
    if (result == null) return;
    if (_isProgrammer) {
      _programmer.confirm(record: false);
    } else {
      _showConfirmedResult(result);
    }
    unawaited(_copyValue(result));
  }

  Future<void> _copyValue(String value) async {
    final mode = _settings.mode;
    try {
      await Clipboard.setData(ClipboardData(text: value.replaceAll('−', '-')));
    } on PlatformException catch (error) {
      debugPrint('Could not copy the calculation result: $error');
      if (mounted) _notify(AppStrings.of(context).copyFailed);
      return;
    }
    if (!mounted || mode != _settings.mode) return;
    _notify(
      AppStrings.of(context).copied,
      duration: const Duration(seconds: 1),
    );
  }

  Future<void> _openSettings() async {
    _activeEditorFocus.unfocus();
    _cancelEnterHold();
    final route = MaterialPageRoute<void>(
      builder: (context) => SettingsPage(
        initialSettings: _settings,
        allowAdvancedInput: _allowAdvancedInput,
        onChanged: _applySettings,
        onNotify: _notify,
      ),
    );
    _settingsRoute = route;
    await Navigator.of(context).push(route);
    if (_settingsRoute == route) _settingsRoute = null;
  }

  void _applySettings(CalculatorSettings settings) {
    if (_settings.mode != settings.mode) {
      _activeEditorFocus.unfocus();
      _cancelEnterHold();
      _dismissToast();
      if (_historyScroll.hasClients) _historyScroll.jumpTo(0);
    }
    setState(() => _settings = settings);
    widget.onSettingsChanged(settings);
    _save();
  }

  double _historyWidth(double totalWidth, double maxWidth, bool landscape) {
    final fraction = landscape
        ? _settings.landscapeHistoryFraction
        : _settings.portraitHistoryFraction;
    return (totalWidth * fraction).clamp(_minimumHistoryWidth, maxWidth);
  }

  void _resizeHistory(
    double delta,
    double totalWidth,
    double maxWidth,
    bool landscape,
  ) {
    final current = _historyWidth(totalWidth, maxWidth, landscape);
    final next = (current + delta).clamp(_minimumHistoryWidth, maxWidth);
    if (next == current) return;
    final fraction = next / totalWidth;
    setState(() {
      _settings = landscape
          ? _settings.copyWith(landscapeHistoryFraction: fraction)
          : _settings.copyWith(portraitHistoryFraction: fraction);
      _resizedHistory = true;
    });
  }

  void _finishResizing() {
    if (!_resizedHistory) return;
    _resizedHistory = false;
    _save();
  }

  Future<void> _save() async {
    try {
      await widget.onSave(
        CalculatorSnapshot(settings: _settings, history: List.of(_history)),
      );
    } catch (error) {
      debugPrint('Could not save JotCalc settings and history: $error');
      if (mounted) _notify(AppStrings.of(context).saveFailed);
    }
  }

  void _dismissToast() {
    _toastTimer?.cancel();
    _toastTimer = null;
    _toast?.remove();
    _toast?.dispose();
    _toast = null;
  }

  void _notify(
    String message, {
    Duration duration = const Duration(seconds: 2),
  }) {
    _dismissToast();
    final toast = OverlayEntry(
      builder: (context) {
        final colors = Theme.of(context).colorScheme;
        return IgnorePointer(
          child: SafeArea(
            minimum: const EdgeInsets.all(8),
            child: Align(
              alignment: Alignment.topCenter,
              child: Material(
                color: colors.inverseSurface,
                borderRadius: BorderRadius.circular(16),
                elevation: 3,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      message,
                      style: TextStyle(color: colors.onInverseSurface),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
    Overlay.of(context).insert(toast);
    _toast = toast;
    _toastTimer = Timer(duration, _dismissToast);
  }

  Widget _historyPane(
    List<HistoryEntry> entries,
    Widget header, {
    bool inDrawer = false,
  }) => HistoryPane(
    header: header,
    entries: entries,
    controller: _historyScroll,
    onCopy: (entry) => _copyValue(entry.result),
    onRecall: inDrawer
        ? (entry) {
            _scaffoldKey.currentState?.closeDrawer();
            _recall(entry);
          }
        : _recall,
    onDelete: _deleteEntry,
    showDivider: !inDrawer,
  );

  Widget _buildDisplay({
    required double largeFontSize,
    required double smallFontSize,
  }) {
    return RepaintBoundary(
      child: ValueListenableBuilder<_DisplayState>(
        valueListenable: _display,
        builder: (context, display, _) {
          final result = display.result;
          return CalculationDisplay(
            controller: _editor,
            focusNode: _editorFocus,
            onEdit: _editExpression,
            isResult: display.phase == _DisplayPhase.confirmed,
            allowAdvancedInput: _allowAdvancedInput,
            largeFontSize: largeFontSize,
            smallFontSize: smallFontSize,
            result: result,
            issue: display.issue,
            showError: display.phase == _DisplayPhase.error,
            onCopy: _copyCurrentResult,
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final colors = Theme.of(context).colorScheme;
    final entries = _history
        .where((entry) => (entry.programmerFormat != null) == _isProgrammer)
        .toList(growable: false);
    final clearHistoryButton = IconButton(
      tooltip: strings.clearHistory,
      onPressed: entries.isEmpty ? null : _clearHistory,
      style: historyActionButtonStyle,
      icon: const HistoryActionIcon.trash(),
    );
    return ColoredBox(
      color: colors.surface,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, bounds) {
            final width = bounds.maxWidth;
            final height = bounds.maxHeight;
            final landscape = width > height;
            final compact = width < 360 || height < 360;
            final padding = compact ? 6.0 : 8.0;
            final gap = compact ? 3.0 : 6.0;
            final minKeypadWidth = _isProgrammer
                ? 6 * 38 + 5 * (height < 496 ? 4 : 8)
                : 4 * 48 + 3 * gap;
            final maxHistoryWidth = width - minKeypadWidth - 2 * padding;
            final inlineHistory =
                _settings.showHistory &&
                maxHistoryWidth >= _minimumHistoryWidth;
            final drawerHistory = _settings.showHistory && !inlineHistory;
            final historyWidth = inlineHistory
                ? _historyWidth(width, maxHistoryWidth, landscape)
                : 0.0;
            final preferredKeypadHeight = landscape
                ? 272.0
                : (height < 600 ? 246.0 : 372.0);

            void resize(double delta) =>
                _resizeHistory(delta, width, maxHistoryWidth, landscape);

            final leadingActions = [
              SettingsButton(onPressed: _openSettings),
              if (drawerHistory)
                IconButton(
                  tooltip: strings.history,
                  onPressed: () => _scaffoldKey.currentState?.openDrawer(),
                  style: historyActionButtonStyle,
                  icon: const Icon(Icons.history_rounded),
                ),
            ];
            return Scaffold(
              key: _scaffoldKey,
              drawerEnableOpenDragGesture: false,
              onDrawerChanged: (isOpen) {
                if (isOpen) _cancelEnterHold();
              },
              drawer: drawerHistory
                  ? Drawer(
                      backgroundColor: colors.surfaceContainerLow,
                      child: _historyPane(
                        entries,
                        ListTile(
                          title: Text(strings.history),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              clearHistoryButton,
                              IconButton(
                                tooltip: strings.closeHistory,
                                onPressed: () =>
                                    _scaffoldKey.currentState?.closeDrawer(),
                                icon: const Icon(Icons.close),
                              ),
                            ],
                          ),
                        ),
                        inDrawer: true,
                      ),
                    )
                  : null,
              body: FocusScope(
                autofocus: true,
                onFocusChange: (hasFocus) {
                  if (!hasFocus) _cancelEnterHold();
                },
                onKeyEvent: _onHardwareKey,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (inlineHistory)
                      SizedBox(
                        width: historyWidth,
                        child: _historyPane(
                          entries,
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              for (final action in [
                                SettingsButton(onPressed: _openSettings),
                                clearHistoryButton,
                                HistoryResizeHandle(
                                  fraction: historyWidth / width,
                                  onDrag: resize,
                                  onDragDone: _finishResizing,
                                  onWiden: () {
                                    resize(16);
                                    _finishResizing();
                                  },
                                  onNarrow: () {
                                    resize(-16);
                                    _finishResizing();
                                  },
                                ),
                              ])
                                Flexible(
                                  child: SizedBox.square(
                                    dimension: 48,
                                    child: action,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    Expanded(
                      child: Column(
                        children: [
                          if (!inlineHistory && !_isProgrammer)
                            Row(children: leadingActions),
                          Expanded(
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(
                                padding,
                                inlineHistory || _isProgrammer ? padding : 0,
                                padding,
                                padding,
                              ),
                              child: _isProgrammer
                                  ? ProgrammerPanel(
                                      input: _programmer,
                                      onEquals: _confirmProgrammer,
                                      onCopy: _copyCurrentResult,
                                      onHoldEquals:
                                          _settings.saveHistoryOnLongPress
                                          ? () => _confirmProgrammer(
                                              addToHistory: true,
                                            )
                                          : null,
                                      leadingActions: inlineHistory
                                          ? const []
                                          : leadingActions,
                                    )
                                  : LayoutBuilder(
                                      builder: (context, desk) {
                                        final panelMin = math.min(
                                          86.0,
                                          desk.maxHeight * 0.35,
                                        );
                                        final panelGap = compact ? 4.0 : 6.0;
                                        final keypadHeight = math.max(
                                          0.0,
                                          math.min(
                                            preferredKeypadHeight,
                                            desk.maxHeight -
                                                panelMin -
                                                panelGap,
                                          ),
                                        );
                                        return Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          spacing: panelGap,
                                          children: [
                                            Expanded(
                                              child: _buildDisplay(
                                                largeFontSize: compact
                                                    ? 28
                                                    : (landscape ? 34 : 40),
                                                smallFontSize: compact
                                                    ? 13
                                                    : (landscape ? 14 : 16),
                                              ),
                                            ),
                                            SizedBox(
                                              height: keypadHeight,
                                              child: CalculatorKeypad(
                                                gap: gap,
                                                onKey: _onKey,
                                                onHoldEquals:
                                                    _settings
                                                        .saveHistoryOnLongPress
                                                    ? () => _confirm(
                                                        addToHistory: true,
                                                      )
                                                    : null,
                                              ),
                                            ),
                                          ],
                                        );
                                      },
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
