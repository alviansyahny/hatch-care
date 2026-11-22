import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:hatch_care/core/config/app_config.dart';
import 'package:hatch_care/core/network/api_client.dart';
import 'package:hatch_care/core/network/api_exception.dart';
import 'package:hatch_care/features/auth/presentation/providers/auth_provider.dart';

final remoteControlApiProvider = Provider<RemoteControlApi>((ref) {
  return RemoteControlApi(
    ref.watch(apiClientProvider),
    ref.watch(authSessionProvider)?.token,
  );
});

class RemoteControlApi {
  RemoteControlApi(this.client, this.token);
  final http.Client client;
  final String? token;

  Future<Map<String, dynamic>> request(
    String path, {
    Map<String, dynamic>? data,
  }) async {
    try {
      final headers = <String, String>{
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
        if (data != null) 'Content-Type': 'application/json',
      };
      final uri = Uri.parse('${AppConfig.apiBaseUrl}/api/$path');
      final response =
          await (data == null
                  ? client.get(uri, headers: headers)
                  : client.post(uri, headers: headers, body: jsonEncode(data)))
              .timeout(const Duration(seconds: 10));
      final decoded = jsonDecode(response.body);
      if (response.statusCode != 200) {
        throw ApiException(
          decoded is Map && decoded['message'] is String
              ? decoded['message'] as String
              : 'Server bermasalah (kode ${response.statusCode}).',
        );
      }
      if (decoded is! Map<String, dynamic>) throw ApiException.dataTidakValid;
      return decoded;
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException.from(e);
    }
  }
}
