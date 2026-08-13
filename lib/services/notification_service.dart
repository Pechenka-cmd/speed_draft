import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  // Реалізація паттерна Singleton, щоб сервіс був доступний з будь-якої точки додатка
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _notifications = FlutterLocalNotificationsPlugin();

  /// Ініціалізація сповіщень (викликається один раз при запуску додатка)
  Future<void> init() async {
    tz.initializeTimeZones();
    _setLocalTimeZone();

    // Стандартна іконка сповіщення (використовуємо ic_launcher додатку)
    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const InitializationSettings settings = InitializationSettings(
      android: androidSettings,
    );

    await _notifications.initialize(settings);

    // Запит дозволу на сповіщення для Android 13+
    final androidImplementation = _notifications.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    
    if (androidImplementation != null) {
      await androidImplementation.requestNotificationsPermission();
      await androidImplementation.requestExactAlarmsPermission();
    }
  }

  /// ВИПРАВЛЕННЯ БАГА: раніше tz.local ніколи не встановлювався і завжди
  /// залишався UTC. Через це zonedSchedule() планував сповіщення на невірний
  /// момент часу (зсунутий на різницю з UTC), тому нагадування або не
  /// приходили взагалі, або приходили в неочікуваний час.
  ///
  /// Пакет `timezone` не вміє сам визначати часовий пояс пристрою, тож ми
  /// підбираємо найбільш підходящу таймзону з бази даних, порівнюючи її
  /// поточне зміщення від UTC зі зміщенням, яке повідомляє сама Dart VM.
  void _setLocalTimeZone() {
    try {
      final Duration deviceOffset = DateTime.now().timeZoneOffset;
      tz.Location? match;

      for (final tz.Location loc in tz.timeZoneDatabase.locations.values) {
        final int offsetMs = loc.currentTimeZone.offset;
        if (Duration(milliseconds: offsetMs) == deviceOffset) {
          match = loc;
          break;
        }
      }

      tz.setLocalLocation(match ?? tz.getLocation('UTC'));
    } catch (_) {
      // Якщо щось пішло не так — краще UTC, ніж падіння додатку.
      tz.setLocalLocation(tz.UTC);
    }
  }

  /// Запланувати нагадування на конкретну дату й час
  Future<void> scheduleNotification({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledDate,
  }) async {
    // Перевірка, щоб дата не була у минулому
    if (scheduledDate.isBefore(DateTime.now())) return;

    await _notifications.zonedSchedule(
      id,
      title,
      body,
      tz.TZDateTime.from(scheduledDate, tz.local),
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'speed_draft_reminders', // Унікальний ID каналу
          'Нагадування SpeedDraft', // Назва каналу у налаштуваннях телефона
          channelDescription: 'Канал для сповіщень про нотатки та завдання',
          importance: Importance.max,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  /// Скасувати сповіщення (якщо нотатку/нагадування видалили)
  Future<void> cancelNotification(int id) async {
    await _notifications.cancel(id);
  }
}