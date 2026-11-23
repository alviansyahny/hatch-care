import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'package:hatch_care/core/config/app_config.dart';
import 'package:hatch_care/core/network/api_client.dart';
import 'package:hatch_care/core/network/api_exception.dart';
import 'package:hatch_care/features/auth/presentation/providers/auth_provider.dart';
import 'package:hatch_care/features/notification/domain/models/notification_item.dart';

final notificationApiProvider = Provider<NotificationApi>((ref) {
  return NotificationApi(
    ref.watch(apiClientProvider),
    ref.watch(authSessionProvider)?.token,
  );
});

class NotificationApi {
  NotificationApi(this.client, this.authToken);

  final http.Client client;
  final String? authToken;

  Map<String, String> _headers({String? overrideToken, bool jsonBody = false}) {
    final token = overrideToken ?? authToken;
    return <String, String>{
      'Accept': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      if (jsonBody) 'Content-Type': 'application/json',
    };
  }

  Future<List<NotificationItem>> fetchNotifications({int limit = 50}) async {
    try {
      final uri = Uri.parse(
        '${AppConfig.apiBaseUrl}/api/incubator/notifications?limit=$limit',
      );
      final response = await client
          .get(uri, headers: _headers())
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) {
        throw ApiException(
          'Gagal memuat notifikasi (kode ${response.statusCode}).',
        );
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) throw ApiException.dataTidakValid;
      final list = decoded['notifications'];
      if (list is! List) return const [];
      return list
          .whereType<Map<String, dynamic>>()
          .map(NotificationItem.fromJson)
          .toList(growable: false);
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException.from(e);
    }
  }

  Future<void> registerDeviceToken(
    String fcmToken, {
    String? overrideAuthToken,
    String platform = 'android',
  }) async {
    final token = overrideAuthToken ?? authToken;
    if (token == null || token.isEmpty || fcmToken.isEmpty) return;
    final uri = Uri.parse('${AppConfig.apiBaseUrl}/api/device-tokens');
    await client
        .post(
          uri,
          headers: _headers(overrideToken: token, jsonBody: true),
          body: jsonEncode({'token': fcmToken, 'platform': platform}),
        )
        .timeout(const Duration(seconds: 10));
  }

  Future<void> unregisterDeviceToken(
    String fcmToken, {
    String? overrideAuthToken,
  }) async {
    final token = overrideAuthToken ?? authToken;
    if (token == null || token.isEmpty || fcmToken.isEmpty) return;
    final uri = Uri.parse('${AppConfig.apiBaseUrl}/api/device-tokens');
    await client
        .delete(
          uri,
          headers: _headers(overrideToken: token, jsonBody: true),
          body: jsonEncode({'token': fcmToken}),
        )
        .timeout(const Duration(seconds: 10));
  }
}
