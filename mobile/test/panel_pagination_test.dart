import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:junta11/api.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('Recupera todas las participaciones aunque el servidor limite cada página', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final client = SupabaseClient('http://127.0.0.1:${server.port}', 'test-key');
    addTearDown(client.dispose);
    final requests = <Uri>[];
    final data = List.generate(503, (i) => {'match_id': i, 'player_id': 1});
    server.listen((request) async {
      requests.add(request.uri);
      final params = request.uri.queryParameters;
      final offset = int.parse(params['offset'] ?? '0');
      // Simula un límite del servidor inferior al solicitado por la app.
      final result = data.skip(offset).take(100).toList();
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(result));
      await request.response.close();
    });

    final rows = await LeagueApi(client).list('match_players', 'liga-qa');
    expect(rows, data);
    expect(requests.map((uri) => uri.queryParameters['offset']),
        ['0', '100', '200', '300', '400', '500', '503']);
    for (final uri in requests) {
      expect(uri.queryParameters['league_id'], 'eq.liga-qa');
      expect(uri.queryParameters['order'], contains('player_id'));
      expect(uri.queryParameters['order'], contains('match_id'));
    }
  });
}
