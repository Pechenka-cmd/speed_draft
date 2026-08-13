import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../models/app_settings.dart';
import '../services/update_service.dart';

/// Екран налаштувань: мова, тема оформлення (режим + колір акценту),
/// PIN-блокування застосунку, перевірка оновлень через GitHub Releases.
class SettingsScreen extends StatefulWidget {
  final AppLanguage currentLang;
  final Function(AppLanguage) onChangeLang;
  final ThemeMode themeMode;
  final Function(ThemeMode) onSetThemeMode;
  final AppThemeColor themeColor;
  final Function(AppThemeColor) onSetThemeColor;
  final String? appPin;
  final Function(String) onSetPin;
  final VoidCallback onRemovePin;

  const SettingsScreen({
    super.key,
    required this.currentLang,
    required this.onChangeLang,
    required this.themeMode,
    required this.onSetThemeMode,
    required this.themeColor,
    required this.onSetThemeColor,
    required this.appPin,
    required this.onSetPin,
    required this.onRemovePin,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String _currentVersion = '';
  bool _isChecking = false;
  double? _downloadProgress; // null = не завантажується

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    final info = await PackageInfo.fromPlatform();
    setState(() => _currentVersion = info.version);
  }

  String _t(String key) => AppTranslations.tr(widget.currentLang, key);

  static const Map<AppLanguage, String> _langLabels = {
    AppLanguage.uk: '🇺🇦 Українська',
    AppLanguage.en: '🇬🇧 English',
    AppLanguage.es: '🇪🇸 Español',
    AppLanguage.de: '🇩🇪 Deutsch',
    AppLanguage.fr: '🇫🇷 Français',
    AppLanguage.pl: '🇵🇱 Polski',
  };

  static const Map<AppThemeColor, String> _colorLabels = {
    AppThemeColor.purple: 'Фіолетовий',
    AppThemeColor.blue: 'Синій',
    AppThemeColor.green: 'Зелений',
    AppThemeColor.orange: 'Помаранчевий',
    AppThemeColor.pink: 'Рожевий',
    AppThemeColor.teal: 'Бірюзовий',
    AppThemeColor.red: 'Червоний',
  };

  Future<void> _openLanguageDialog() async {
    final selected = await showDialog<AppLanguage>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(_t('language')),
        children: AppLanguage.values
            .map((lang) => SimpleDialogOption(
                  onPressed: () => Navigator.pop(ctx, lang),
                  child: Row(
                    children: [
                      if (lang == widget.currentLang)
                        const Padding(
                          padding: EdgeInsets.only(right: 8),
                          child: Icon(Icons.check, size: 18),
                        ),
                      Text(_langLabels[lang] ?? lang.name),
                    ],
                  ),
                ))
            .toList(),
      ),
    );
    if (selected != null && selected != widget.currentLang) {
      widget.onChangeLang(selected);
    }
  }

  Future<void> _openSetPinDialog() async {
    final pinController = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_t('set_pin')),
        content: TextField(
          controller: pinController,
          keyboardType: TextInputType.number,
          maxLength: 4,
          obscureText: true,
          autofocus: true,
          decoration: const InputDecoration(hintText: '****'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Скасувати'),
          ),
          FilledButton(
            onPressed: () {
              if (pinController.text.length == 4) {
                widget.onSetPin(pinController.text);
                Navigator.pop(ctx);
              }
            },
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _openRemovePinDialog() async {
    final pinController = TextEditingController();
    String? errorText;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(_t('enter_pin')),
          content: TextField(
            controller: pinController,
            keyboardType: TextInputType.number,
            maxLength: 4,
            obscureText: true,
            autofocus: true,
            decoration: InputDecoration(
              hintText: '****',
              errorText: errorText,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Скасувати'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () {
                if (pinController.text == widget.appPin) {
                  widget.onRemovePin();
                  Navigator.pop(ctx);
                } else {
                  setDialogState(() => errorText = _t('wrong_pin'));
                }
              },
              child: Text(_t('remove_pin')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _checkForUpdates() async {
    setState(() => _isChecking = true);
    final update = await UpdateService().checkForUpdate();
    if (!mounted) return;
    setState(() => _isChecking = false);

    if (update == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_t('no_updates'))),
      );
      return;
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('${_t('update_available')} ${update.version}'),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (update.releaseNotes.isNotEmpty) Text(update.releaseNotes),
                if (_downloadProgress != null) ...[
                  const SizedBox(height: 16),
                  LinearProgressIndicator(value: _downloadProgress),
                  const SizedBox(height: 4),
                  Text('${((_downloadProgress ?? 0) * 100).toStringAsFixed(0)}%'),
                ],
              ],
            ),
          ),
          actions: _downloadProgress != null
              ? []
              : [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(_t('later')),
                  ),
                  FilledButton(
                    onPressed: () async {
                      setDialogState(() => _downloadProgress = 0);
                      try {
                        await UpdateService().downloadAndInstall(
                          update.apkDownloadUrl,
                          onProgress: (p) =>
                              setDialogState(() => _downloadProgress = p),
                        );
                      } finally {
                        setDialogState(() => _downloadProgress = null);
                        if (mounted) Navigator.pop(ctx);
                      }
                    },
                    child: Text(_t('download_install')),
                  ),
                ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool hasPin = widget.appPin != null && widget.appPin!.isNotEmpty;

    return Scaffold(
      appBar: AppBar(title: Text(_t('settings'))),
      body: ListView(
        children: [
          const SizedBox(height: 8),
          ListTile(
            leading: const Icon(Icons.language),
            title: Text(_t('language')),
            subtitle:
                Text(_langLabels[widget.currentLang] ?? widget.currentLang.name),
            onTap: _openLanguageDialog,
          ),
          const Divider(),

          // ---- Режим теми: світла / темна / системна ----
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(
              _t('theme'),
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(color: Theme.of(context).colorScheme.primary),
            ),
          ),
          RadioListTile<ThemeMode>(
            secondary: const Icon(Icons.wb_sunny_outlined),
            title: Text(_t('theme_light')),
            value: ThemeMode.light,
            groupValue: widget.themeMode,
            onChanged: (v) => v != null ? widget.onSetThemeMode(v) : null,
          ),
          RadioListTile<ThemeMode>(
            secondary: const Icon(Icons.nightlight_round),
            title: Text(_t('theme_dark')),
            value: ThemeMode.dark,
            groupValue: widget.themeMode,
            onChanged: (v) => v != null ? widget.onSetThemeMode(v) : null,
          ),
          RadioListTile<ThemeMode>(
            secondary: const Icon(Icons.brightness_auto),
            title: Text(_t('theme_system')),
            value: ThemeMode.system,
            groupValue: widget.themeMode,
            onChanged: (v) => v != null ? widget.onSetThemeMode(v) : null,
          ),

          // ---- Колір акценту ----
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text(
              _t('accent_color'),
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(color: Theme.of(context).colorScheme.primary),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 14,
              runSpacing: 10,
              children: AppThemeColor.values.map((c) {
                final bool isSelected = c == widget.themeColor;
                return GestureDetector(
                  onTap: () => widget.onSetThemeColor(c),
                  child: Tooltip(
                    message: _colorLabels[c] ?? c.name,
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: c.seed,
                        shape: BoxShape.circle,
                        border: isSelected
                            ? Border.all(
                                color: Theme.of(context).colorScheme.onSurface,
                                width: 3)
                            : null,
                      ),
                      child: isSelected
                          ? const Icon(Icons.check, color: Colors.white)
                          : null,
                    ),
                  ),
                );
              }).toList(),
            ),
          ),

          const Divider(height: 32),

          SwitchListTile(
            secondary: Icon(hasPin ? Icons.lock : Icons.lock_open),
            title: Text(_t('pin_protection')),
            subtitle: Text(hasPin ? _t('pin_on') : _t('pin_off')),
            value: hasPin,
            onChanged: (val) {
              if (val) {
                _openSetPinDialog();
              } else {
                _openRemovePinDialog();
              }
            },
          ),
          if (hasPin)
            ListTile(
              leading: const Icon(Icons.password),
              title: Text(_t('change_pin')),
              onTap: _openSetPinDialog,
            ),

          const Divider(height: 32),

          // ---- Оновлення застосунку (GitHub Releases) ----
          ListTile(
            leading: _isChecking
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.system_update),
            title: Text(_t('check_updates')),
            subtitle: Text(
              _currentVersion.isEmpty
                  ? ''
                  : '${_t('current_version')}: $_currentVersion',
            ),
            onTap: _isChecking ? null : _checkForUpdates,
          ),
          const Divider(),
        ],
      ),
    );
  }
}
