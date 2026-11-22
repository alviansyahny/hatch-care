import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:hatch_care/features/remote_control/remote_control_api.dart';

void main() {
  test(
    'uses the API route for candling settings and keeps incubator route',
    () async {
      final requests = <http.Request>[];
      final api = RemoteControlApi(
        MockClient((request) async {
          requests.add(request);
          return http.Response('{}', 200);
        }),
        'token',
      );

      await api.request('candling/settings');
      await api.request('candling/settings', data: {'quality': 10});
      await api.request('incubator/control');

      expect(requests.map((request) => request.url.path), [
        '/api/candling/settings',
        '/api/candling/settings',
        '/api/incubator/control',
      ]);
      expect(requests[0].headers['Authorization'], 'Bearer token');
      expect(requests[1].method, 'POST');
    },
  );
}
