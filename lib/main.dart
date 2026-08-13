import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:uuid/uuid.dart';
import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';

// Імпорти внутрішніх сервісів, віджетів та моделей
import 'services/notification_service.dart';
import 'widgets/checklist_editor_widget.dart';
import 'models/checklist_item.dart';
import 'models/app_settings.dart';
import 'utils/file_helper.dart';
import 'screens/settings_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // ВИПРАВЛЕННЯ БАГА: initializeDateFormatting() без аргументу ініціалізує
  // дані форматування дат ЛИШЕ для дефолтної локалі (en). Через це
  // TableCalendar (і DateFormat загалом) не міг коректно показувати назви
  // місяців/днів тижня іншими мовами — падав з помилкою або мовчки
  // повертався до англійської. Ініціалізуємо дані для КОЖНОЇ мови додатку.
  for (final lang in AppLanguage.values) {
    await initializeDateFormatting(lang.name);
  }

  // Ініціалізація сервісу локальних сповіщень
  await NotificationService().init();

  runApp(const SpeedDraftApp());
}

// -----------------------------------------------------------------------------
// Мультимовність (Локалізація)
// -----------------------------------------------------------------------------

// -----------------------------------------------------------------------------
// Моделі даних
// -----------------------------------------------------------------------------
class AttachedFile {
  String name;
  String path;

  AttachedFile({required this.name, required this.path});

  Map<String, dynamic> toJson() => {'name': name, 'path': path};
  factory AttachedFile.fromJson(Map<String, dynamic> json) =>
      AttachedFile(name: json['name'] ?? '', path: json['path'] ?? '');
}

enum DraftType { note, list }

class DraftItem {
  String id;
  String title;
  DraftType type;
  List<ChecklistItem> subItems;
  List<AttachedFile> files;
  bool isDone;
  DateTime createdAt;
  DateTime? reminderAt;
  int colorValue;
  String category;
  bool isLocked;

  DraftItem({
    String? id,
    required this.title,
    this.type = DraftType.note,
    List<ChecklistItem>? subItems,
    List<AttachedFile>? files,
    this.isDone = false,
    DateTime? createdAt,
    this.reminderAt,
    this.colorValue = 0,
    this.category = 'cat_all',
    this.isLocked = false,
  })  : id = id ?? const Uuid().v4(),
        subItems = subItems ?? [],
        files = files ?? [],
        createdAt = createdAt ?? DateTime.now();

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'type': type.name,
        'subItems': subItems.map((e) => e.toJson()).toList(),
        'files': files.map((e) => e.toJson()).toList(),
        'isDone': isDone,
        'createdAt': createdAt.toIso8601String(),
        'reminderAt': reminderAt?.toIso8601String(),
        'colorValue': colorValue,
        'category': category,
        'isLocked': isLocked,
      };

  factory DraftItem.fromJson(Map<String, dynamic> json) => DraftItem(
        id: json['id'] ?? const Uuid().v4(),
        title: json['title'] ?? '',
        type: DraftType.values.firstWhere(
          (e) => e.name == json['type'],
          orElse: () => DraftType.note,
        ),
        subItems: (json['subItems'] as List<dynamic>?)
                ?.map((e) => ChecklistItem.fromJson(e))
                .toList() ??
            [],
        files: (json['files'] as List<dynamic>?)
                ?.map((e) => AttachedFile.fromJson(e))
                .toList() ??
            [],
        isDone: json['isDone'] ?? false,
        createdAt: json['createdAt'] != null
            ? DateTime.parse(json['createdAt'])
            : DateTime.now(),
        reminderAt: json['reminderAt'] != null
            ? DateTime.parse(json['reminderAt'])
            : null,
        colorValue: json['colorValue'] ?? 0,
        category: json['category'] ?? 'cat_all',
        isLocked: json['isLocked'] ?? false,
      );
}

// Палітра кольорів
const List<Color> noteColors = [
  Colors.transparent,
  Color(0xFFFFCDD2), // Червоний
  Color(0xFFE1BEE7), // Фіолетовий
  Color(0xFFBBDEFB), // Синій
  Color(0xFFC8E6C9), // Зелений
  Color(0xFFFFF9C4), // Жовтий
  Color(0xFFFFE0B2), // Помаранчевий
];


// -----------------------------------------------------------------------------
// Головний віджет
// -----------------------------------------------------------------------------
class SpeedDraftApp extends StatefulWidget {
  const SpeedDraftApp({super.key});

  @override
  State<SpeedDraftApp> createState() => _SpeedDraftAppState();
}

class _SpeedDraftAppState extends State<SpeedDraftApp> {
  ThemeMode _themeMode = ThemeMode.system;
  AppThemeColor _themeColor = AppThemeColor.purple;
  AppLanguage? _language;
  String? _appPin;
  bool _isUnlocked = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_language == null) {
      _loadSettings();
    }
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final String? themeStr = prefs.getString('speed_draft_theme');
    final String? colorStr = prefs.getString('speed_draft_theme_color');
    final String? langStr = prefs.getString('speed_draft_lang');
    final String? pinStr = prefs.getString('speed_draft_pin');

    AppLanguage initialLang;
    if (langStr != null) {
      initialLang = AppLanguage.values.firstWhere(
        (e) => e.name == langStr,
        orElse: () => AppLanguage.en,
      );
    } else {
      final deviceCode =
          View.of(context).platformDispatcher.locale.languageCode.toLowerCase();
      if (deviceCode == 'uk') {
        initialLang = AppLanguage.uk;
      } else if (deviceCode == 'es') {
        initialLang = AppLanguage.es;
      } else if (deviceCode == 'de') {
        initialLang = AppLanguage.de;
      } else if (deviceCode == 'fr') {
        initialLang = AppLanguage.fr;
      } else if (deviceCode == 'pl') {
        initialLang = AppLanguage.pl;
      } else {
        initialLang = AppLanguage.en;
      }
    }

    setState(() {
      _language = initialLang;
      _appPin = pinStr;
      if (_appPin != null && _appPin!.isNotEmpty) {
        _isUnlocked = false;
      }
      if (themeStr != null) {
        _themeMode = switch (themeStr) {
          'dark' => ThemeMode.dark,
          'light' => ThemeMode.light,
          _ => ThemeMode.system,
        };
      }
      if (colorStr != null) {
        _themeColor = AppThemeColor.values.firstWhere(
          (c) => c.name == colorStr,
          orElse: () => AppThemeColor.purple,
        );
      }
    });
  }

  Future<void> _setThemeMode(ThemeMode mode) async {
    setState(() => _themeMode = mode);
    final prefs = await SharedPreferences.getInstance();
    final String value = switch (mode) {
      ThemeMode.dark => 'dark',
      ThemeMode.light => 'light',
      ThemeMode.system => 'system',
    };
    await prefs.setString('speed_draft_theme', value);
  }

  Future<void> _setThemeColor(AppThemeColor color) async {
    setState(() => _themeColor = color);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('speed_draft_theme_color', color.name);
  }

  Future<void> _changeLanguage(AppLanguage lang) async {
    setState(() => _language = lang);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('speed_draft_lang', lang.name);
  }

  Future<void> _setAppPin(String pin) async {
    setState(() => _appPin = pin);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('speed_draft_pin', pin);
  }

  /// БАГ: раніше не існувало жодного способу зняти PIN — тільки встановити.
  Future<void> _removeAppPin() async {
    setState(() => _appPin = null);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('speed_draft_pin');
  }

  Locale _getLocale(AppLanguage lang) {
    switch (lang) {
      case AppLanguage.uk:
        return const Locale('uk', 'UA');
      case AppLanguage.en:
        return const Locale('en', 'US');
      case AppLanguage.es:
        return const Locale('es', 'ES');
      case AppLanguage.de:
        return const Locale('de', 'DE');
      case AppLanguage.fr:
        return const Locale('fr', 'FR');
      case AppLanguage.pl:
        return const Locale('pl', 'PL');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_language == null) {
      return const MaterialApp(
          home: Scaffold(body: Center(child: CircularProgressIndicator())));
    }

    final currentLocale = _getLocale(_language!);

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'SpeedDraft',
      locale: currentLocale,
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('uk', 'UA'),
        Locale('en', 'US'),
        Locale('es', 'ES'),
        Locale('de', 'DE'),
        Locale('fr', 'FR'),
        Locale('pl', 'PL'),
      ],
      themeMode: _themeMode,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
            seedColor: _themeColor.seed, brightness: Brightness.light),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
            seedColor: _themeColor.seed, brightness: Brightness.dark),
        useMaterial3: true,
      ),
      home: !_isUnlocked
          ? PinScreen(
              correctPin: _appPin!,
              onSuccess: () => setState(() => _isUnlocked = true),
              lang: _language!,
            )
          : MainNavigationScreen(
              themeMode: _themeMode,
              onSetThemeMode: _setThemeMode,
              themeColor: _themeColor,
              onSetThemeColor: _setThemeColor,
              currentLang: _language!,
              onChangeLang: _changeLanguage,
              appPin: _appPin,
              onSetPin: _setAppPin,
              onRemovePin: _removeAppPin,
            ),
    );
  }
}

// -----------------------------------------------------------------------------
// Екран введення PIN
// -----------------------------------------------------------------------------
class PinScreen extends StatefulWidget {
  final String correctPin;
  final VoidCallback onSuccess;
  final AppLanguage lang;

  const PinScreen({
    super.key,
    required this.correctPin,
    required this.onSuccess,
    required this.lang,
  });

  @override
  State<PinScreen> createState() => _PinScreenState();
}

class _PinScreenState extends State<PinScreen> {
  final TextEditingController _pinController = TextEditingController();
  String _errorText = '';

  void _checkPin() {
    if (_pinController.text == widget.correctPin) {
      widget.onSuccess();
    } else {
      setState(() {
        _errorText = AppTranslations.tr(widget.lang, 'wrong_pin');
        _pinController.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline,
                  size: 64, color: Colors.deepPurple),
              const SizedBox(height: 16),
              Text(
                AppTranslations.tr(widget.lang, 'enter_pin'),
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: 200,
                child: TextField(
                  controller: _pinController,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 24, letterSpacing: 8),
                  decoration: InputDecoration(
                    errorText: _errorText.isNotEmpty ? _errorText : null,
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (val) {
                    if (val.length == 4) _checkPin();
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Головна Навігація
// -----------------------------------------------------------------------------
class MainNavigationScreen extends StatefulWidget {
  final ThemeMode themeMode;
  final Function(ThemeMode) onSetThemeMode;
  final AppThemeColor themeColor;
  final Function(AppThemeColor) onSetThemeColor;
  final AppLanguage currentLang;
  final Function(AppLanguage) onChangeLang;
  final String? appPin;
  final Function(String) onSetPin;
  final VoidCallback onRemovePin;

  const MainNavigationScreen({
    super.key,
    required this.themeMode,
    required this.onSetThemeMode,
    required this.themeColor,
    required this.onSetThemeColor,
    required this.currentLang,
    required this.onChangeLang,
    required this.appPin,
    required this.onSetPin,
    required this.onRemovePin,
  });

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _selectedIndex = 0;
  List<DraftItem> _drafts = [];
  List<String> _customTags = [];

  @override
  void initState() {
    super.initState();
    _loadDrafts();
    _loadCustomTags();
  }

  Future<void> _loadCustomTags() async {
    final prefs = await SharedPreferences.getInstance();
    final List<String> saved =
        prefs.getStringList('speed_draft_custom_tags') ?? [];
    setState(() => _customTags = saved);
  }

  Future<void> _addCustomTag(String tag) async {
    final trimmed = tag.trim();
    if (trimmed.isEmpty || _customTags.contains(trimmed)) return;
    setState(() => _customTags.add(trimmed));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('speed_draft_custom_tags', _customTags);
  }

  Future<void> _loadDrafts() async {
    final prefs = await SharedPreferences.getInstance();
    final String? rawJson = prefs.getString('speed_drafts_v5');
    if (rawJson != null) {
      final List<dynamic> decoded = jsonDecode(rawJson);
      setState(() {
        _drafts = decoded.map((e) => DraftItem.fromJson(e)).toList();
      });
    }
  }

  Future<void> _saveDrafts() async {
    final prefs = await SharedPreferences.getInstance();
    final String encoded = jsonEncode(_drafts.map((e) => e.toJson()).toList());
    await prefs.setString('speed_drafts_v5', encoded);
  }

  void _addDraft(DraftItem item) {
    setState(() => _drafts.insert(0, item));
    _saveDrafts();

    if (item.reminderAt != null) {
      NotificationService().scheduleNotification(
        id: item.id.hashCode,
        title: 'SpeedDraft ⏰',
        body: item.title,
        scheduledDate: item.reminderAt!,
      );
    }
  }

  void _updateDraft(DraftItem item) {
    final idx = _drafts.indexWhere((e) => e.id == item.id);
    if (idx != -1) {
      setState(() => _drafts[idx] = item);
      _saveDrafts();

      if (item.reminderAt != null) {
        NotificationService().scheduleNotification(
          id: item.id.hashCode,
          title: 'SpeedDraft ⏰',
          body: item.title,
          scheduledDate: item.reminderAt!,
        );
      } else {
        NotificationService().cancelNotification(item.id.hashCode);
      }
    }
  }

  void _deleteDraft(String id) {
    final idx = _drafts.indexWhere((e) => e.id == id);
    if (idx != -1) {
      final removedItem = _drafts[idx];
      setState(() => _drafts.removeAt(idx));
      _saveDrafts();

      NotificationService().cancelNotification(id.hashCode);

      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppTranslations.tr(widget.currentLang, 'deleted')),
          duration: const Duration(seconds: 4),
          action: SnackBarAction(
            label: AppTranslations.tr(widget.currentLang, 'undo'),
            onPressed: () {
              setState(() => _drafts.insert(idx, removedItem));
              _saveDrafts();

              if (removedItem.reminderAt != null) {
                NotificationService().scheduleNotification(
                  id: removedItem.id.hashCode,
                  title: 'SpeedDraft ⏰',
                  body: removedItem.title,
                  scheduledDate: removedItem.reminderAt!,
                );
              }
            },
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> pages = [
      DraftsListTab(
        drafts: _drafts,
        onAdd: _addDraft,
        onUpdate: _updateDraft,
        onDelete: _deleteDraft,
        onReorder: (newList) {
          setState(() => _drafts = newList);
          _saveDrafts();
        },
        currentLang: widget.currentLang,
        onChangeLang: widget.onChangeLang,
        appPin: widget.appPin,
        onSetPin: widget.onSetPin,
        onRemovePin: widget.onRemovePin,
        themeMode: widget.themeMode,
        onSetThemeMode: widget.onSetThemeMode,
        themeColor: widget.themeColor,
        onSetThemeColor: widget.onSetThemeColor,
        customTags: _customTags,
        onAddTag: _addCustomTag,
      ),
      CalendarTab(
        drafts: _drafts,
        onUpdate: _updateDraft,
        onDelete: _deleteDraft,
        currentLang: widget.currentLang,
      ),
    ];

    return Scaffold(
      body: pages[_selectedIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.note_alt_outlined),
            selectedIcon: const Icon(Icons.note_alt),
            label: AppTranslations.tr(widget.currentLang, 'drafts_tab'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.calendar_month_outlined),
            selectedIcon: const Icon(Icons.calendar_month),
            label: AppTranslations.tr(widget.currentLang, 'calendar_tab'),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Вкладка: Чернетки
// -----------------------------------------------------------------------------
class DraftsListTab extends StatefulWidget {
  final List<DraftItem> drafts;
  final Function(DraftItem) onAdd;
  final Function(DraftItem) onUpdate;
  final Function(String) onDelete;
  final Function(List<DraftItem>) onReorder;
  final AppLanguage currentLang;
  final Function(AppLanguage) onChangeLang;
  final String? appPin;
  final Function(String) onSetPin;
  final VoidCallback onRemovePin;
  final ThemeMode themeMode;
  final Function(ThemeMode) onSetThemeMode;
  final AppThemeColor themeColor;
  final Function(AppThemeColor) onSetThemeColor;
  final List<String> customTags;
  final Function(String) onAddTag;

  const DraftsListTab({
    super.key,
    required this.drafts,
    required this.onAdd,
    required this.onUpdate,
    required this.onDelete,
    required this.onReorder,
    required this.currentLang,
    required this.onChangeLang,
    required this.appPin,
    required this.onSetPin,
    required this.onRemovePin,
    required this.themeMode,
    required this.onSetThemeMode,
    required this.themeColor,
    required this.onSetThemeColor,
    required this.customTags,
    required this.onAddTag,
  });

  @override
  State<DraftsListTab> createState() => _DraftsListTabState();
}

class _DraftsListTabState extends State<DraftsListTab> {
  final TextEditingController _quickController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();
  bool _isSearching = false;
  String _selectedCategory = 'cat_all';

  String _t(String key) => AppTranslations.tr(widget.currentLang, key);

  Future<void> removeNotePassword(DraftItem item) async {
    setState(() {
      item.isLocked = false;
    });
    widget.onUpdate(item);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Пароль з нотатки успішно знято 🔓')),
    );
  }

  // Вікно запиту PIN для розблокування нотатки
  void _unlockNoteWithPin(DraftItem item) {
    final pinController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_t('enter_pin')),
        content: TextField(
          controller: pinController,
          keyboardType: TextInputType.number,
          maxLength: 4,
          obscureText: true,
          autofocus: true,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            hintText: '****',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Скасувати'),
          ),
          FilledButton(
            onPressed: () {
              if (pinController.text == widget.appPin) {
                Navigator.pop(ctx);
                // Відкриваємо редагування нотатки: там можна переглянути
                // вміст і, за бажанням, натиснути «Зняти захист з нотатки»,
                // щоб прибрати пароль остаточно.
                _editDraftModal(item);
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(_t('wrong_pin'))),
                );
              }
            },
            child: const Text('Розблокувати'),
          ),
        ],
      ),
    );
  }

  void _addQuickNote() {
    final text = _quickController.text.trim();
    if (text.isNotEmpty) {
      widget.onAdd(DraftItem(
        title: text,
        type: DraftType.note,
        category:
            _selectedCategory == 'cat_all' ? 'cat_personal' : _selectedCategory,
      ));
      _quickController.clear();
    }
  }

  Future<DateTime?> _pickDateTime(
      BuildContext context, DateTime? initial) async {
    final date = await showDatePicker(
      context: context,
      initialDate: initial ?? DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (date != null && context.mounted) {
      final time = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(initial ?? DateTime.now()),
        builder: (context, child) {
          return MediaQuery(
            data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
            child: child!,
          );
        },
      );
      if (time != null) {
        return DateTime(
            date.year, date.month, date.day, time.hour, time.minute);
      }
    }
    return null;
  }

  void _openAddTagDialog({Function(String)? onCreated}) {
    final tagController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_t('add_tag')),
        content: TextField(
          controller: tagController,
          autofocus: true,
          decoration: InputDecoration(
            hintText: _t('new_tag_hint'),
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Скасувати'),
          ),
          FilledButton(
            onPressed: () {
              final tag = tagController.text.trim();
              if (tag.isNotEmpty) {
                widget.onAddTag(tag);
                onCreated?.call(tag);
                Navigator.pop(ctx);
              }
            },
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  void _openSetPinDialog() {
    final pinController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_t('set_pin')),
        content: TextField(
          controller: pinController,
          keyboardType: TextInputType.number,
          maxLength: 4,
          obscureText: true,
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

  void _openCreateListModal() {
    final titleController = TextEditingController();
    List<ChecklistItem> tempChecklistItems = [];
    final List<AttachedFile> tempFiles = [];
    DateTime? selectedReminder;
    int selectedColor = 0;
    String selectedCat =
        _selectedCategory == 'cat_all' ? 'cat_personal' : _selectedCategory;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).viewInsets.bottom + 16,
              left: 16,
              right: 16,
              top: 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_t('create_todo_title'),
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  TextField(
                    controller: titleController,
                    decoration: InputDecoration(
                      labelText: _t('list_title_hint'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ChecklistEditorWidget(
                    items: tempChecklistItems,
                    onChanged: (updatedList) {
                      setModalState(() {
                        tempChecklistItems = updatedList;
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      SizedBox(
                        height: 32,
                        child: ListView.builder(
                          shrinkWrap: true,
                          scrollDirection: Axis.horizontal,
                          itemCount: noteColors.length,
                          itemBuilder: (context, i) => GestureDetector(
                            onTap: () => setModalState(() => selectedColor = i),
                            child: Container(
                              margin: const EdgeInsets.only(right: 6),
                              width: 28,
                              decoration: BoxDecoration(
                                color: noteColors[i] == Colors.transparent
                                    ? Colors.grey[300]
                                    : noteColors[i],
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: selectedColor == i
                                      ? Colors.deepPurple
                                      : Colors.transparent,
                                  width: 2,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const Spacer(),
                      DropdownButton<String>(
                        value: selectedCat,
                        items: [
                          ...[
                            'cat_work',
                            'cat_personal',
                            'cat_shopping',
                            'cat_ideas',
                            ...widget.customTags,
                          ].map((c) => DropdownMenuItem(
                                value: c,
                                child: Text(_t(c)),
                              )),
                          DropdownMenuItem(
                            value: '__add_new_tag__',
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.add, size: 16),
                                const SizedBox(width: 4),
                                Text(_t('add_tag')),
                              ],
                            ),
                          ),
                        ],
                        onChanged: (val) {
                          if (val == '__add_new_tag__') {
                            _openAddTagDialog(
                              onCreated: (tag) =>
                                  setModalState(() => selectedCat = tag),
                            );
                          } else if (val != null) {
                            setModalState(() => selectedCat = val);
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      OutlinedButton.icon(
                        icon: const Icon(Icons.attach_file),
                        label: Text(_t('attach_file')),
                        onPressed: () async {
                          final result = await FilePicker.platform.pickFiles();
                          if (result != null && result.files.isNotEmpty) {
                            final file = result.files.first;
                            setModalState(() {
                              tempFiles.add(AttachedFile(
                                  name: file.name, path: file.path ?? ''));
                            });
                          }
                        },
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        icon: const Icon(Icons.alarm_add),
                        onPressed: () async {
                          final picked =
                              await _pickDateTime(context, selectedReminder);
                          if (picked != null) {
                            setModalState(() => selectedReminder = picked);
                          }
                        },
                      ),
                      if (selectedReminder != null)
                        Text(
                          DateFormat('dd.MM HH:mm').format(selectedReminder!),
                          style: const TextStyle(
                              fontSize: 12, color: Colors.deepPurple),
                        ),
                    ],
                  ),
                  if (tempFiles.isNotEmpty)
                    Wrap(
                      spacing: 8,
                      children: tempFiles
                          .map((f) => Chip(
                                label: Text(f.name,
                                    style: const TextStyle(fontSize: 10)),
                                onDeleted: () =>
                                    setModalState(() => tempFiles.remove(f)),
                              ))
                          .toList(),
                    ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () {
                        if (titleController.text.trim().isNotEmpty) {
                          widget.onAdd(DraftItem(
                            title: titleController.text.trim(),
                            type: DraftType.list,
                            subItems: tempChecklistItems,
                            files: tempFiles,
                            reminderAt: selectedReminder,
                            colorValue: selectedColor,
                            category: selectedCat,
                          ));
                          Navigator.pop(context);
                        }
                      },
                      child: Text(_t('save_list')),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _editDraftModal(DraftItem item) {
    final titleController = TextEditingController(text: item.title);
    int selectedColor = item.colorValue;
    String selectedCat = item.category;
    bool isLocked = item.isLocked;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).viewInsets.bottom + 16,
              left: 16,
              right: 16,
              top: 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.type == DraftType.list
                        ? _t('edit_list')
                        : _t('edit_note'),
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: titleController,
                    decoration:
                        const InputDecoration(border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
                  if (item.type == DraftType.list) ...[
                    ChecklistEditorWidget(
                      items: item.subItems,
                      onChanged: (updatedList) {
                        setModalState(() {
                          item.subItems = updatedList;
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                  ],
                  Row(
                    children: [
                      SizedBox(
                        height: 32,
                        child: ListView.builder(
                          shrinkWrap: true,
                          scrollDirection: Axis.horizontal,
                          itemCount: noteColors.length,
                          itemBuilder: (context, i) => GestureDetector(
                            onTap: () => setModalState(() => selectedColor = i),
                            child: Container(
                              margin: const EdgeInsets.only(right: 6),
                              width: 28,
                              decoration: BoxDecoration(
                                color: noteColors[i] == Colors.transparent
                                    ? Colors.grey[300]
                                    : noteColors[i],
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: selectedColor == i
                                      ? Colors.deepPurple
                                      : Colors.transparent,
                                  width: 2,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const Spacer(),
                      DropdownButton<String>(
                        value: selectedCat,
                        items: [
                          ...[
                            'cat_work',
                            'cat_personal',
                            'cat_shopping',
                            'cat_ideas',
                            ...widget.customTags,
                          ].map((c) => DropdownMenuItem(
                                value: c,
                                child: Text(_t(c)),
                              )),
                          DropdownMenuItem(
                            value: '__add_new_tag__',
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.add, size: 16),
                                const SizedBox(width: 4),
                                Text(_t('add_tag')),
                              ],
                            ),
                          ),
                        ],
                        onChanged: (val) {
                          if (val == '__add_new_tag__') {
                            _openAddTagDialog(
                              onCreated: (tag) =>
                                  setModalState(() => selectedCat = tag),
                            );
                          } else if (val != null) {
                            setModalState(() => selectedCat = val);
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      OutlinedButton.icon(
                        icon: const Icon(Icons.attach_file),
                        label: Text(_t('attach_file')),
                        onPressed: () async {
                          final result = await FilePicker.platform.pickFiles();
                          if (result != null && result.files.isNotEmpty) {
                            final file = result.files.first;
                            setModalState(() {
                              item.files.add(AttachedFile(
                                  name: file.name, path: file.path ?? ''));
                            });
                          }
                        },
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        icon: const Icon(Icons.alarm),
                        onPressed: () async {
                          final picked =
                              await _pickDateTime(context, item.reminderAt);
                          if (picked != null) {
                            setModalState(() => item.reminderAt = picked);
                          }
                        },
                      ),
                      if (item.reminderAt != null) ...[
                        Text(
                          DateFormat('dd.MM HH:mm').format(item.reminderAt!),
                          style: const TextStyle(
                              fontSize: 12, color: Colors.deepPurple),
                        ),
                        IconButton(
                          icon: const Icon(Icons.clear, size: 16),
                          onPressed: () =>
                              setModalState(() => item.reminderAt = null),
                        ),
                      ],
                    ],
                  ),
                  SwitchListTile(
                    title: Text(_t('lock_note')),
                    value: isLocked,
                    onChanged: (val) {
                      if (widget.appPin == null || widget.appPin!.isEmpty) {
                        _openSetPinDialog();
                      } else {
                        setModalState(() => isLocked = val);
                      }
                    },
                  ),
                  if (isLocked) ...[
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.lock_open, color: Colors.red),
                      label: const Text('Зняти захист з нотатки 🔓',
                          style: TextStyle(color: Colors.red)),
                      onPressed: () {
                        setModalState(() {
                          isLocked = false;
                        });
                        removeNotePassword(item);
                        Navigator.pop(context);
                      },
                    ),
                  ],
                  if (item.files.isNotEmpty)
                    Wrap(
                      spacing: 8,
                      children: item.files
                          .map((f) => InputChip(
                                avatar: const Icon(Icons.insert_drive_file,
                                    size: 14),
                                label: Text(f.name,
                                    style: const TextStyle(fontSize: 10)),
                                onPressed: () =>
                                    FileHelper.openAttachedFile(f.path),
                                onDeleted: () =>
                                    setModalState(() => item.files.remove(f)),
                              ))
                          .toList(),
                    ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () {
                        if (titleController.text.trim().isNotEmpty) {
                          item.title = titleController.text.trim();
                          item.colorValue = selectedColor;
                          item.category = selectedCat;
                          item.isLocked = isLocked;
                          widget.onUpdate(item);
                          Navigator.pop(context);
                        }
                      },
                      child: Text(_t('save_changes')),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _shareDraft(DraftItem item) {
    String textToShare = '${item.title}\n';
    if (item.type == DraftType.list && item.subItems.isNotEmpty) {
      textToShare += item.subItems
          .map((s) => '${s.isDone ? "[x]" : "[ ]"} ${s.text}')
          .join('\n');
    }
    Share.share(textToShare);
  }

  List<DraftItem> get _filteredDrafts {
    return widget.drafts.where((d) {
      final matchesSearch = _searchController.text.isEmpty ||
          d.title.toLowerCase().contains(_searchController.text.toLowerCase());
      final matchesCat =
          _selectedCategory == 'cat_all' || d.category == _selectedCategory;
      return matchesSearch && matchesCat;
    }).toList();
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final diff = now.difference(date);
    if (diff.inMinutes < 1) return _t('just_now');
    if (diff.inHours < 1) return '${diff.inMinutes} ${_t('min_ago')}';
    if (diff.inDays < 1) return '${diff.inHours} ${_t('hours_ago')}';
    return DateFormat('dd.MM HH:mm', widget.currentLang.name).format(date);
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredDrafts;

    return Scaffold(
      appBar: AppBar(
        title: _isSearching
            ? TextField(
                controller: _searchController,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: _t('search_hint'),
                  border: InputBorder.none,
                ),
                onChanged: (_) => setState(() {}),
              )
            : Text(_t('app_title')),
        actions: [
          IconButton(
            icon: Icon(_isSearching ? Icons.close : Icons.search),
            onPressed: () {
              setState(() {
                _isSearching = !_isSearching;
                if (!_isSearching) _searchController.clear();
              });
            },
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: _t('settings'),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => SettingsScreen(
                    currentLang: widget.currentLang,
                    onChangeLang: widget.onChangeLang,
                    themeMode: widget.themeMode,
                    onSetThemeMode: widget.onSetThemeMode,
                    themeColor: widget.themeColor,
                    onSetThemeColor: widget.onSetThemeColor,
                    appPin: widget.appPin,
                    onSetPin: widget.onSetPin,
                    onRemovePin: widget.onRemovePin,
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ...[
                    'cat_all',
                    'cat_work',
                    'cat_personal',
                    'cat_shopping',
                    'cat_ideas',
                    ...widget.customTags,
                  ].map((catKey) {
                    final isSelected = _selectedCategory == catKey;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8.0),
                      child: ChoiceChip(
                        label: Text(_t(catKey)),
                        selected: isSelected,
                        onSelected: (_) =>
                            setState(() => _selectedCategory = catKey),
                      ),
                    );
                  }),
                  // Кнопка створення власного тегу
                  ActionChip(
                    avatar: const Icon(Icons.add, size: 16),
                    label: Text(_t('add_tag')),
                    onPressed: () => _openAddTagDialog(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _quickController,
                    decoration: InputDecoration(
                      labelText: _t('quick_note_hint'),
                      border: const OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _addQuickNote(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _addQuickNote,
                  icon: const Icon(Icons.add),
                ),
                const SizedBox(width: 4),
                IconButton.filledTonal(
                  onPressed: _openCreateListModal,
                  icon: const Icon(Icons.playlist_add),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Text(_t('empty_drafts'),
                          style: const TextStyle(color: Colors.grey)),
                    )
                  : ReorderableListView.builder(
                      buildDefaultDragHandles: false,
                      onReorder: (oldIdx, newIdx) {
                        if (_isSearching) return;
                        if (newIdx > oldIdx) newIdx--;
                        final list = List<DraftItem>.from(widget.drafts);
                        final item = list.removeAt(oldIdx);
                        list.insert(newIdx, item);
                        widget.onReorder(list);
                      },
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final item = filtered[index];
                        final cardColor = noteColors[item.colorValue];

                        return Dismissible(
                          key: ValueKey(item.id),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.only(right: 20),
                            decoration: BoxDecoration(
                              color: Colors.red,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child:
                                const Icon(Icons.delete, color: Colors.white),
                          ),
                          onDismissed: (_) => widget.onDelete(item.id),
                          child: Card(
                            color: cardColor == Colors.transparent
                                ? null
                                : cardColor,
                            margin: const EdgeInsets.symmetric(vertical: 4.0),
                            child: ExpansionTile(
                              key: PageStorageKey(item.id),
                              // Дозволяємо клік на картку для розблокування
                              onExpansionChanged: (isExpanding) {
                                if (item.isLocked && isExpanding) {
                                  _unlockNoteWithPin(item);
                                }
                              },
                              enabled: item.isLocked ||
                                  (item.type == DraftType.list ||
                                      item.files.isNotEmpty),
                              leading: item.isLocked
                                  ? IconButton(
                                      icon: const Icon(Icons.lock,
                                          color: Colors.amber),
                                      onPressed: () => _unlockNoteWithPin(item),
                                      tooltip: 'Ввести PIN для розблокування',
                                    )
                                  : item.type == DraftType.note
                                      ? Checkbox(
                                          value: item.isDone,
                                          onChanged: (val) {
                                            item.isDone = val ?? false;
                                            widget.onUpdate(item);
                                          },
                                        )
                                      : const Icon(Icons.checklist,
                                          color: Colors.deepPurple),
                              title: Text(
                                item.isLocked
                                    ? _t('locked_content')
                                    : item.title,
                                style: TextStyle(
                                  decoration: item.isDone
                                      ? TextDecoration.lineThrough
                                      : null,
                                ),
                              ),
                              subtitle: item.isLocked
                                  ? const Text(
                                      'Натисніть замочок, щоб ввести PIN',
                                      style: TextStyle(
                                          fontSize: 11, color: Colors.grey))
                                  : Row(
                                      children: [
                                        Text(
                                          _formatDate(item.createdAt),
                                          style: const TextStyle(fontSize: 11),
                                        ),
                                        if (item.files.isNotEmpty) ...[
                                          const SizedBox(width: 8),
                                          const Icon(Icons.attach_file,
                                              size: 12, color: Colors.grey),
                                          Text('${item.files.length} ',
                                              style: const TextStyle(
                                                  fontSize: 11)),
                                        ],
                                        if (item.reminderAt != null) ...[
                                          const SizedBox(width: 8),
                                          Icon(
                                            Icons.alarm,
                                            size: 12,
                                            color: item.reminderAt!
                                                    .isBefore(DateTime.now())
                                                ? Colors.red
                                                : Colors.deepPurple,
                                          ),
                                          const SizedBox(width: 2),
                                          Text(
                                            DateFormat('dd.MM HH:mm')
                                                .format(item.reminderAt!),
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: item.reminderAt!
                                                      .isBefore(DateTime.now())
                                                  ? Colors.red
                                                  : Colors.deepPurple,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (item.isLocked)
                                    IconButton(
                                      icon: const Icon(Icons.lock_open,
                                          color: Colors.amber),
                                      tooltip: 'Ввести PIN',
                                      onPressed: () => _unlockNoteWithPin(item),
                                    )
                                  else ...[
                                    IconButton(
                                      icon: const Icon(Icons.share, size: 18),
                                      onPressed: () => _shareDraft(item),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.edit, size: 18),
                                      onPressed: () => _editDraftModal(item),
                                    ),
                                  ],
                                  if (!_isSearching)
                                    ReorderableDragStartListener(
                                      index: index,
                                      child: const Icon(Icons.drag_indicator,
                                          color: Colors.grey),
                                    ),
                                ],
                              ),
                              children: item.isLocked
                                  ? []
                                  : [
                                      ...item.subItems
                                          .map((sub) => CheckboxListTile(
                                                dense: true,
                                                value: sub.isDone,
                                                title: Text(sub.text),
                                                onChanged: (val) {
                                                  sub.isDone = val ?? false;
                                                  widget.onUpdate(item);
                                                },
                                              )),
                                      if (item.files.isNotEmpty)
                                        Padding(
                                          padding: const EdgeInsets.all(8.0),
                                          child: Wrap(
                                            spacing: 8,
                                            children: item.files
                                                .map((f) => ActionChip(
                                                      avatar: const Icon(
                                                          Icons
                                                              .insert_drive_file,
                                                          size: 14),
                                                      label: Text(f.name,
                                                          style:
                                                              const TextStyle(
                                                                  fontSize:
                                                                      10)),
                                                      onPressed: () =>
                                                          FileHelper
                                                              .openAttachedFile(
                                                                  f.path),
                                                    ))
                                                .toList(),
                                          ),
                                        ),
                                    ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Вкладка: Календар
// -----------------------------------------------------------------------------
class CalendarTab extends StatefulWidget {
  final List<DraftItem> drafts;
  final Function(DraftItem) onUpdate;
  final Function(String) onDelete;
  final AppLanguage currentLang;

  const CalendarTab({
    super.key,
    required this.drafts,
    required this.onUpdate,
    required this.onDelete,
    required this.currentLang,
  });

  @override
  State<CalendarTab> createState() => _CalendarTabState();
}

class _CalendarTabState extends State<CalendarTab> {
  DateTime _focusedDay = DateTime.now();
  DateTime? _selectedDay = DateTime.now();

  String _t(String key) => AppTranslations.tr(widget.currentLang, key);

  List<DraftItem> _getEventsForDay(DateTime day) {
    return widget.drafts.where((d) {
      if (d.reminderAt != null) return isSameDay(d.reminderAt, day);
      return isSameDay(d.createdAt, day);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final selectedEvents =
        _selectedDay != null ? _getEventsForDay(_selectedDay!) : [];

    return Scaffold(
      appBar: AppBar(title: Text(_t('calendar_title')), centerTitle: true),
      body: Column(
        children: [
          TableCalendar(
            locale: widget.currentLang.name,
            firstDay: DateTime.utc(2024, 1, 1),
            lastDay: DateTime.utc(2030, 12, 31),
            focusedDay: _focusedDay,
            selectedDayPredicate: (day) => isSameDay(_selectedDay, day),
            eventLoader: _getEventsForDay,
            onDaySelected: (selectedDay, focusedDay) {
              setState(() {
                _selectedDay = selectedDay;
                _focusedDay = focusedDay;
              });
            },
            calendarStyle: const CalendarStyle(
              todayDecoration: BoxDecoration(
                  color: Colors.deepPurpleAccent, shape: BoxShape.circle),
              selectedDecoration: BoxDecoration(
                  color: Colors.deepPurple, shape: BoxShape.circle),
            ),
          ),
          const Divider(),
          Expanded(
            child: selectedEvents.isEmpty
                ? Center(
                    child: Text(_t('no_events_day'),
                        style: const TextStyle(color: Colors.grey)),
                  )
                : ListView.builder(
                    itemCount: selectedEvents.length,
                    itemBuilder: (context, index) {
                      final item = selectedEvents[index];
                      return ListTile(
                        leading: const Icon(Icons.note_outlined,
                            color: Colors.deepPurple),
                        title: Text(
                            item.isLocked ? _t('locked_content') : item.title),
                        subtitle: item.reminderAt != null
                            ? Text(
                                'Нагадування: ${DateFormat('HH:mm').format(item.reminderAt!)}')
                            : null,
                        trailing: Checkbox(
                          value: item.isDone,
                          onChanged: (val) {
                            item.isDone = val ?? false;
                            widget.onUpdate(item);
                            setState(() {});
                          },
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
