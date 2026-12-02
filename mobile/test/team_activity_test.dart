import 'package:flutter_test/flutter_test.dart';
import 'package:junta11/api.dart';
import 'package:junta11/panel.dart';
import 'package:material_ui/material_ui.dart';

class TeamApi extends Fake implements LeagueApi {
  final saved = <DbRow>[];

  @override
  Future<void> save(String table, String league, DbRow data, {String? id}) async {
    expect(table, 'teams');
    expect(league, 'liga');
    expect(id, 'norte');
    saved.add(data);
  }
}

void main() {
  for (final initiallyActive in [true, false]) {
    testWidgets('Cambiar actividad de equipo con estado inicial $initiallyActive', (tester) async {
      final api = TeamApi();
      await tester.pumpWidget(MaterialApp(
        home: EntityEditor(api, {'id': 'liga'}, 'teams', LeagueData({}),
          row: {'id': 'norte', 'name': 'Norte', 'is_active': initiallyActive}),
      ));
      await tester.tap(find.text('Equipo activo'));
      await tester.pumpAndSettle();
      expect(api.saved, isEmpty);
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(api.saved, [{'name': 'Norte', 'is_active': !initiallyActive}]);
    });
  }
}
