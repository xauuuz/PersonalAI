import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:jarvis_core/jarvis_core.dart';

/// Remote push via Firebase Cloud Messaging - Android only. This is why
/// push notifications live in the Android app shell rather than
/// jarvis_core: Firebase's Windows C++ SDK doesn't link against the
/// Windows build's MSVC toolchain, so anything Firebase-touching has to
/// stay out of the code both app shells share. Everything here no-ops
/// safely if Firebase isn't configured yet (no
/// android/app/google-services.json), so the app works identically before
/// and after a Firebase project is wired up.
///
/// Uses topic subscription rather than per-device token registration: this
/// is a single-user app, so there's no device registry to maintain on the
/// n8n side - the Morning Briefing / Job Scout workflows just publish to
/// the "jarvis-paulo" topic and every signed-in device gets it.
///
/// Sending to a topic requires the FCM HTTP v1 API (the legacy server-key
/// API this was originally scoped against is deprecated) - that means a
/// Firebase service account JSON (Project Settings -> Service Accounts ->
/// Generate new private key), not just a server key.
class FirebasePushNotificationService implements PushNotificationHandler {
  static const topic = 'jarvis-paulo';

  final NotificationService _notifications;
  @override
  void Function(Map<String, dynamic> data)? onNotificationTapped;

  FirebasePushNotificationService(this._notifications);

  @override
  Future<void> init() async {
    if (!Platform.isAndroid) return;

    try {
      await Firebase.initializeApp();
    } catch (e) {
      // Expected until android/app/google-services.json exists.
      debugPrint('Firebase not configured yet, push notifications inert: $e');
      return;
    }

    await FirebaseMessaging.instance.subscribeToTopic(topic);

    FirebaseMessaging.onMessage.listen((message) {
      final notification = message.notification;
      if (notification == null) return;
      _notifications.notify(
        title: notification.title ?? 'Jarvis',
        body: notification.body ?? '',
      );
    });

    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      onNotificationTapped?.call(message.data);
    });

    final initialMessage = await FirebaseMessaging.instance.getInitialMessage();
    if (initialMessage != null) {
      onNotificationTapped?.call(initialMessage.data);
    }
  }
}
