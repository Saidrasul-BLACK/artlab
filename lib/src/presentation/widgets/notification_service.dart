import 'dart:io';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';


class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
  FlutterLocalNotificationsPlugin();

  static const String _channelId = 'saves_channel';
  static const String _channelName = 'Сохранения';
  static const String _channelDesc = 'Уведомления о сохранении изображений';

  Future<void> init() async {
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwin = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    ); // iOS permissions можно запросить при init [web:139]

    const settings = InitializationSettings(android: android, iOS: darwin);
    await _plugin.initialize(settings); // общий init [web:135]

    // Android 13+ permission (если нужно)
    if (Platform.isAndroid) {
      await _plugin
          .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
    }
  }

  Future<void> showSaved({
    required String title,
    required String body,
    String? payload,
  }) async {
    const androidDetails = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDesc,
      importance: Importance.max,
      priority: Priority.high,
      ticker: 'ticker',
    ); // настройки канала/приоритета [web:139]

    const details = NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(),
    );

    await _plugin.show(
      1, // id (можешь генерить по времени)
      title,
      body,
      details,
      payload: payload,
    ); // показать уведомление [web:139]
  }
}
