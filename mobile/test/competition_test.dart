import 'package:flutter_test/flutter_test.dart';
import 'package:junta11/competition_view.dart';
import 'package:junta11/league_setup.dart';

void main() {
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
