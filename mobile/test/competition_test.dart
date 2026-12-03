import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:junta11/api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:junta11/competition_view.dart';
import 'package:junta11/league_setup.dart';

void main() {
  test(
    'El fixture consulta exclusivamente la competencia y la liga elegidas',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final client = SupabaseClient(
        'http://127.0.0.1:${server.port}',
        'test-key',
      );
      addTearDown(client.dispose);
      final query = server.first.then((req) async {
        final uri = req.uri;
        req.response.headers.contentType = ContentType.json;
        req.response.write('[]');
        await req.response.close();
        return uri;
      });
      expect(
        await competitionMatches(LeagueApi(client), 'liga-a', 'copa-b'),
        isEmpty,
      );
      final uri = await query;
      expect(uri.path, '/rest/v1/matches');
      expect(uri.queryParameters['competition_id'], 'eq.copa-b');
      expect(uri.queryParameters['league_id'], 'eq.liga-a');
    },
  );

  test('Solo ofrece competencias de una división de la temporada correcta', () {
    final options = competitionOptions(
      [
        {'id': 's1', 'name': '2025', 'is_active': false},
        {'id': 's2', 'name': '2026', 'is_active': true},
      ],
      [
        {'id': 'd1', 'name': 'Primera', 'season_id': 's1'},
        {'id': 'd2', 'name': 'Primera', 'season_id': 's2'},
      ],
      [
        {'id': 'c1', 'name': 'Liga', 'season_id': 's1', 'division_id': 'd1'},
        {'id': 'c2', 'name': 'Liga', 'season_id': 's2', 'division_id': 'd2'},
        {'id': 'bad', 'name': 'Copa', 'season_id': 's2', 'division_id': 'd1'},
      ],
    );
    expect(options.map((o) => o.id), ['c1', 'c2']);
    expect(
      options.singleWhere((o) => o.activeSeason).label,
      '2026 / Primera / Liga',
    );
  });
  test(
    'Respeta puntaje de liga, empate cero y equipos retirados con historial',
    () {
      final rows = positions(
        {'points_win': 4, 'points_draw': 2, 'points_loss': 0},
        [
          {'id': 'a', 'name': 'Norte', 'is_active': true},
          {'id': 'b', 'name': 'Sur', 'is_active': false},
          {'id': 'c', 'name': 'Este', 'is_active': false},
        ],
        [
          {
            'status': 'completed',
            'home_team_id': 'a',
            'away_team_id': 'b',
            'home_score': 0,
            'away_score': 0,
          },
          {
            'status': 'completed',
            'home_team_id': 'b',
            'away_team_id': 'a',
            'home_score': 1,
            'away_score': 3,
          },
          {
            'status': 'scheduled',
            'home_team_id': 'a',
            'away_team_id': 'b',
            'home_score': null,
            'away_score': null,
          },
        ],
      );
      expect(rows.map((row) => row.name), ['Norte', 'Sur']);
      expect(rows.map((row) => row.points), [6, 2]);
      expect(rows.first.played, 2);
      expect(rows.first.difference, 2);
    },
  );
  test('La creación independiente recibe un identificador UUID v4', () {
    final id = creationId();
    expect(
      id,
      matches(
        RegExp(
          r'^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$',
        ),
      ),
    );
    expect(creationId(), isNot(id));
  });
}
