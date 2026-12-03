import 'package:flutter_test/flutter_test.dart';
import 'package:junta11/api.dart';
import 'package:junta11/match.dart';
import 'package:junta11/panel.dart';
import 'package:material_ui/material_ui.dart';

class RecordingApi extends Fake implements LeagueApi {
  final calls = <DbRow>[];

  @override
  Future<void> rpc(String name, DbRow body) async {
    expect(name, 'save_match_result');
    calls.add(body);
  }
}

void main() {
  testWidgets('Conservar mantiene el marcador y confirmar anula una sola vez', (tester) async {
    final api = RecordingApi();
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) =>
      Scaffold(body: TextButton(
        child: const Text('Editar partido'),
        onPressed: () => Navigator.push(context, MaterialPageRoute<void>(
          builder: (_) => MatchResult(api, {
            'id': 'partido-qa', 'status': 'completed', 'home_score': 2, 'away_score': 1,
          }, LeagueData({'match_players': [], 'players': []}), 'Norte', 'Sur'),
        )),
      )),
    )));
    await tester.tap(find.text('Editar partido'));
    await tester.pumpAndSettle();
    final annul = find.text('Anular resultado');
    await tester.ensureVisible(annul);
    await tester.tap(annul);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Conservar resultado'));
    await tester.pumpAndSettle();
    expect(api.calls, isEmpty);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    await tester.tap(annul);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmar anulación'));
    await tester.pumpAndSettle();
    expect(api.calls, [
      {'p_match_id': 'partido-qa', 'p_home': null, 'p_away': null, 'p_players': []},
    ]);
    expect(find.text('Editar partido'), findsOneWidget);
  });
}
