import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hatch_care/app/app.dart';
import 'package:hatch_care/features/auth/presentation/providers/auth_provider.dart';
import 'package:hatch_care/features/notification/presentation/services/push_notification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final pushService = PushNotificationService();
  await pushService.initialize();
  runApp(
    ProviderScope(
      overrides: [
        sessionStoreProvider.overrideWithValue(prefs),
        pushNotificationServiceProvider.overrideWithValue(pushService),
      ],
      child: const HatchCareApp(),
    ),
  );
}
