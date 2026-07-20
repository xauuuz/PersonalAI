import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Local (toast/heads-up) notifications, used on every platform, for task
/// completion and approval alerts. Fired the moment a response/approval
/// arrives in-app — see README for why remote FCM push isn't wired in.
class NotificationService {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static const _channelId = 'jarvis_alerts';
  static const _channelName = 'Jarvis Alerts';

  Future<void> init() async {
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const windowsInit = WindowsInitializationSettings(
      appName: 'JARVIS',
      appUserModelId: 'ORSYN.Jarvis.Butler',
      guid: '5a1c9f2e-6b3a-4e7d-9c1f-0a2b3c4d5e6f',
    );

    final settings = InitializationSettings(
      android: androidInit,
      windows: windowsInit,
    );

    await _plugin.initialize(settings);

    if (Platform.isAndroid) {
      const androidChannel = AndroidNotificationChannel(
        _channelId,
        _channelName,
        description: 'Task completions and approval requests from Jarvis',
        importance: Importance.high,
      );
      await _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(androidChannel);
      await _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
    }
  }

  Future<void> notify({required String title, required String body}) async {
    try {
      await _plugin.show(
        DateTime.now().millisecondsSinceEpoch ~/ 1000,
        title,
        body,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            _channelName,
            importance: Importance.high,
            priority: Priority.high,
          ),
          windows: WindowsNotificationDetails(),
        ),
      );
    } catch (e) {
      debugPrint('Local notification failed: $e');
    }
  }
}
