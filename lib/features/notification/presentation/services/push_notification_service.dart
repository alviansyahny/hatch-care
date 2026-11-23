import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hatch_care/features/notification/data/notification_api.dart';

const String kHatchCareAlertChannelId = 'hatchcare_alerts';
const String kHatchCareAlertChannelName = 'Peringatan Inkubator';
const String kHatchCareAlertChannelDesc =
    'Notifikasi telur retak, suhu keluar batas, dan status perangkat inkubator.';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (_) {
    // Firebase belum dikonfigurasi pada build ini.
  }
}

final pushNotificationServiceProvider = Provider<PushNotificationService>((
  ref,
) {
  return PushNotificationService();
});

/// Mengelola izin notifikasi Android, channel heads-up, dan push Firebase FCM.
///
/// Tetap aman dijalankan sebelum `google-services.json` dipasang: local
/// notification tetap aktif saat aplikasi terbuka, dan FCM aktif otomatis
/// begitu file konfigurasi Firebase ditambahkan.
class PushNotificationService {
  final FlutterLocalNotificationsPlugin _local =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  bool _localReady = false;
  bool _fcmReady = false;
  String? _currentToken;
  String? _pendingRoute;
  String? _activeAuthToken;
  NotificationApi? _activeApi;

  VoidCallback? onForegroundNotification;
  void Function(String route)? onNavigate;

  bool get fcmReady => _fcmReady;
  String? get currentToken => _currentToken;

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    await _initLocalNotifications();
    await _initFirebaseMessaging();
  }

  Future<void> _initLocalNotifications() async {
    try {
      const initSettings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      );
      await _local.initialize(
        settings: initSettings,
        onDidReceiveNotificationResponse: (response) {
          _dispatchRoute(response.payload);
        },
      );
      final androidImpl = _local
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await androidImpl?.createNotificationChannel(
        const AndroidNotificationChannel(
          kHatchCareAlertChannelId,
          kHatchCareAlertChannelName,
          description: kHatchCareAlertChannelDesc,
          importance: Importance.max,
        ),
      );
      await androidImpl?.requestNotificationsPermission();
      _localReady = true;
    } catch (e) {
      debugPrint('Local notifications tidak tersedia: $e');
    }
  }

  Future<void> _initFirebaseMessaging() async {
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(alert: true, badge: true, sound: true);
      await messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );
      _fcmReady = true;

      _currentToken = await messaging.getToken();
      messaging.onTokenRefresh.listen((nextToken) {
        _currentToken = nextToken;
        final authToken = _activeAuthToken;
        final api = _activeApi;
        if (authToken != null && api != null) {
          unawaited(
            api
                .registerDeviceToken(nextToken, overrideAuthToken: authToken)
                .catchError((_) {}),
          );
        }
      });

      FirebaseMessaging.onMessage.listen((message) {
        final title =
            message.notification?.title ??
            message.data['title']?.toString() ??
            'HATCH-CARE';
        final body =
            message.notification?.body ??
            message.data['body']?.toString() ??
            '';
        final route = message.data['route']?.toString() ?? '/notifications';
        final id =
            int.tryParse(message.data['notification_id']?.toString() ?? '') ??
            DateTime.now().millisecondsSinceEpoch.remainder(100000);
        unawaited(
          showLocalNotification(id: id, title: title, body: body, route: route),
        );
        onForegroundNotification?.call();
      });

      FirebaseMessaging.onMessageOpenedApp.listen((message) {
        _dispatchRoute(message.data['route']?.toString());
      });

      final initialMessage = await messaging.getInitialMessage();
      if (initialMessage != null) {
        _dispatchRoute(initialMessage.data['route']?.toString());
      }
    } catch (e) {
      // shortcut: sebelum google-services.json dipasang, FCM dilewati dengan aman.
      debugPrint('Firebase Messaging belum aktif: $e');
      _fcmReady = false;
    }
  }

  void attachNavigationHandler(void Function(String route) handler) {
    onNavigate = handler;
    final pending = _pendingRoute;
    if (pending != null) {
      _pendingRoute = null;
      handler(pending);
    }
  }

  void _dispatchRoute(String? route) {
    final target = (route != null && route.startsWith('/'))
        ? route
        : '/notifications';
    final handler = onNavigate;
    if (handler != null) {
      handler(target);
    } else {
      _pendingRoute = target;
    }
  }

  Future<void> syncTokenForSession(
    String? authToken,
    NotificationApi api,
  ) async {
    _activeAuthToken = authToken;
    _activeApi = api;
    if (!_fcmReady || authToken == null || authToken.isEmpty) return;
    try {
      _currentToken ??= await FirebaseMessaging.instance.getToken();
      final token = _currentToken;
      if (token != null && token.isNotEmpty) {
        await api.registerDeviceToken(token, overrideAuthToken: authToken);
      }
    } catch (e) {
      debugPrint('Gagal sinkronisasi token FCM: $e');
    }
  }

  Future<void> unregisterToken(String authToken, NotificationApi api) async {
    _activeAuthToken = null;
    final token = _currentToken;
    if (!_fcmReady || token == null || token.isEmpty) return;
    try {
      await api.unregisterDeviceToken(token, overrideAuthToken: authToken);
    } catch (_) {
      // Best-effort: tetap lanjutkan logout lokal bila server tidak terjangkau.
    }
  }

  Future<void> showLocalNotification({
    required int id,
    required String title,
    required String body,
    String? route,
  }) async {
    if (!_localReady) return;
    try {
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          kHatchCareAlertChannelId,
          kHatchCareAlertChannelName,
          channelDescription: kHatchCareAlertChannelDesc,
          importance: Importance.max,
          priority: Priority.high,
          playSound: true,
        ),
      );
      await _local.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: details,
        payload: route ?? '/notifications',
      );
    } catch (e) {
      debugPrint('Gagal menampilkan notifikasi lokal: $e');
    }
  }
}
