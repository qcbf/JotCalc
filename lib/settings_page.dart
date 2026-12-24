import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_localization.dart';
import 'button_feedback.dart';
import 'calculator_store.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.initialSettings,
    required this.onChanged,
    required this.allowAdvancedInput,
    required this.onNotify,
  });

  final CalculatorSettings initialSettings;
  final ValueChanged<CalculatorSettings> onChanged;
  final bool allowAdvancedInput;
  final ValueChanged<String> onNotify;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late var _settings = widget.initialSettings;
  late final _packageInfo = PackageInfo.fromPlatform();

  void _update(CalculatorSettings settings) {
    setState(() => _settings = settings);
    widget.onChanged(settings);
  }

  void _selectMode(CalculatorMode mode) {
    if (mode != _settings.mode) {
      widget.onChanged(_settings.copyWith(mode: mode));
    }
    Navigator.pop(context);
  }

  Future<T?> _chooseOption<T>({
    required String title,
    required T selected,
    required List<T> choices,
    required Widget Function(T) label,
    ButtonVibration Function(T)? vibrationFor,
  }) {
    final vibration = ButtonFeedback.of(context);
    return showDialog<T>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(title),
        contentPadding: const EdgeInsets.fromLTRB(8, 12, 8, 16),
        content: RadioGroup<T>(
          groupValue: selected,
          onChanged: (value) {
            if (value == null) return;
            (vibrationFor?.call(value) ?? vibration).play();
            Navigator.pop(context, value);
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final choice in choices)
                RadioListTile<T>(value: choice, title: label(choice)),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _chooseLanguage() async {
    final language = await _chooseOption(
      title: AppStrings.of(context).language,
      selected: _settings.language,
      choices: AppLanguage.values,
      label: (choice) => Text(choice.label, locale: choice.locale),
    );
    if (!mounted || language == null || language == _settings.language) return;
    _update(_settings.copyWith(language: language));
  }

  Future<void> _chooseTheme() async {
    final strings = AppStrings.of(context);
    final mode = await _chooseOption(
      title: strings.theme,
      selected: _settings.themeMode,
      choices: ThemeMode.values,
      label: (choice) => Text(strings.themeModeLabel(choice)),
    );
    if (!mounted || mode == null || mode == _settings.themeMode) return;
    _update(_settings.copyWith(themeMode: mode));
  }

  Future<void> _chooseButtonVibration() async {
    final strings = AppStrings.of(context);
    final vibration = await _chooseOption(
      title: strings.buttonVibration,
      selected: _settings.buttonVibration,
      choices: ButtonVibration.values,
      label: (choice) => Text(strings.buttonVibrationLabel(choice)),
      vibrationFor: (choice) => choice,
    );
    if (!mounted ||
        vibration == null ||
        vibration == _settings.buttonVibration) {
      return;
    }
    _update(_settings.copyWith(buttonVibration: vibration));
  }

  Future<void> _chooseResultGrouping() async {
    final strings = AppStrings.of(context);
    final grouping = await _chooseOption(
      title: strings.resultGrouping,
      selected: _settings.resultGrouping,
      choices: ResultGrouping.values,
      label: (choice) => Text(strings.resultGroupingLabel(choice)),
    );
    if (!mounted || grouping == null || grouping == _settings.resultGrouping) {
      return;
    }
    _update(_settings.copyWith(resultGrouping: grouping));
  }

  void _showShortcuts() {
    final strings = AppStrings.of(context);
    final vibration = ButtonFeedback.of(context);
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(strings.shortcuts),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            for (final instruction in strings.shortcutInstructions)
              Text(instruction),
            if (widget.allowAdvancedInput)
              Text(strings.advancedInputInstructions),
            if (defaultTargetPlatform == TargetPlatform.windows)
              Text(strings.modeSwitchInstructions),
            if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows)
              Text(strings.closeWindowInstructions),
            Text(strings.programmerInputInstructions),
          ],
        ),
        actions: [
          TextButton(
            onPressed: vibration.wrap(() => Navigator.pop(context)),
            child: Text(MaterialLocalizations.of(context).closeButtonLabel),
          ),
        ],
      ),
    );
  }

  Future<void> _openAbout() async {
    try {
      final opened = await launchUrl(
        Uri.https('github.com', '/qcbf/JotCalc'),
        mode: LaunchMode.externalApplication,
      );
      if (opened) return;
    } on PlatformException catch (error) {
      debugPrint('Could not open the JotCalc project page: $error');
    }
    if (!mounted) return;
    widget.onNotify(AppStrings.of(context).openProjectFailed);
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final vibration = ButtonFeedback.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(
          onPressed: vibration.wrap(() => Navigator.maybePop(context)),
        ),
        title: Text(strings.settings),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  Text(
                    strings.calculatorMode,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  Row(
                    spacing: 8,
                    children: [
                      Expanded(
                        child: _modeButton(
                          CalculatorMode.standard,
                          strings.standardMode,
                          Icons.calculate_outlined,
                        ),
                      ),
                      Expanded(
                        child: _modeButton(
                          CalculatorMode.programmer,
                          strings.programmerMode,
                          Icons.terminal_rounded,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            ListTile(
              title: Text(strings.language),
              subtitle: Text(
                _settings.language.label,
                locale: _settings.language.locale,
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: vibration.wrap(_chooseLanguage),
            ),
            ListTile(
              title: Text(strings.theme),
              subtitle: Text(strings.themeModeLabel(_settings.themeMode)),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: vibration.wrap(_chooseTheme),
            ),
            ListTile(
              title: Text(strings.resultGrouping),
              subtitle: Text(
                strings.resultGroupingLabel(_settings.resultGrouping),
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: vibration.wrap(_chooseResultGrouping),
            ),
            if (ButtonVibration.isSupported)
              ListTile(
                title: Text(strings.buttonVibration),
                subtitle: Text(
                  strings.buttonVibrationLabel(_settings.buttonVibration),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: vibration.wrap(_chooseButtonVibration),
              ),
            SwitchListTile(
              title: Text(strings.persistHistory),
              subtitle: Text(strings.persistHistoryDescription),
              value: _settings.persistHistory,
              onChanged: vibration.wrapValue(
                (value) => _update(_settings.copyWith(persistHistory: value)),
              ),
            ),
            SwitchListTile(
              title: Text(strings.showHistory),
              value: _settings.showHistory,
              onChanged: vibration.wrapValue(
                (value) => _update(_settings.copyWith(showHistory: value)),
              ),
            ),
            SwitchListTile(
              title: Text(strings.saveOnLongPress),
              value: _settings.saveHistoryOnLongPress,
              onChanged: vibration.wrapValue(
                (value) =>
                    _update(_settings.copyWith(saveHistoryOnLongPress: value)),
              ),
            ),
            const Divider(indent: 16, endIndent: 16),
            ListTile(
              title: Text(strings.shortcuts),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: vibration.wrap(_showShortcuts),
            ),
            ListTile(
              title: Text(strings.about),
              subtitle: Text(strings.projectPage),
              trailing: FutureBuilder<PackageInfo>(
                future: _packageInfo,
                builder: (context, snapshot) {
                  final version = snapshot.data?.version ?? '';
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 8,
                    children: [
                      if (version.isNotEmpty) Text(version),
                      const Icon(Icons.open_in_new_rounded, size: 20),
                    ],
                  );
                },
              ),
              onTap: vibration.wrap(_openAbout),
            ),
          ],
        ),
      ),
    );
  }

  Widget _modeButton(CalculatorMode mode, String label, IconData icon) {
    final colors = Theme.of(context).colorScheme;
    final selected = _settings.mode == mode;
    return Semantics(
      selected: selected,
      child: OutlinedButton.icon(
        onPressed: ButtonFeedback.of(context).wrap(() => _selectMode(mode)),
        icon: Icon(icon, size: 18),
        label: Text(label),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 40),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          backgroundColor: selected ? colors.secondaryContainer : null,
          foregroundColor: selected
              ? colors.onSecondaryContainer
              : colors.onSurface,
          side: BorderSide(
            color: selected ? colors.primary : colors.outlineVariant,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        ),
      ),
    );
  }
}
