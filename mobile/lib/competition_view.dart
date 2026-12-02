import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'widgets.dart';

class TeamPosition {
  TeamPosition(this.name);
  final String name;
  int played = 0, points = 0, scored = 0, against = 0;
  int get difference => scored - against;
}

List<TeamPosition> positions(
  DbRow league,
  List<DbRow> teams,
  List<DbRow> matches,
) {
  final finished = matches.where(
    (m) =>
        m['status'] == 'completed' &&
        m['home_score'] is int &&
        m['away_score'] is int,
  );
  final played = {
    for (final m in finished) ...[m['home_team_id'], m['away_team_id']],
  };
  final rows = {
    for (final t in teams)
      if (t['is_active'] != false || played.contains(t['id']))
        t['id']: TeamPosition(t['name']),
  };
  for (final m in finished) {
    for (final side in ['home', 'away']) {
      final row = rows[m['${side}_team_id']];
      if (row == null) continue;
      final gf = m['${side}_score'] as int,
          ga = m[side == 'home' ? 'away_score' : 'home_score'] as int;
      row.played++;
      row.scored += gf;
      row.against += ga;
      row.points +=
          league[gf > ga
                  ? 'points_win'
                  : gf == ga
                  ? 'points_draw'
                  : 'points_loss']
              as int;
    }
  }
  return rows.values.toList()..sort((a, b) {
    final byPoints = b.points.compareTo(a.points);
    if (byPoints != 0) return byPoints;
    final byDiff = b.difference.compareTo(a.difference);
    if (byDiff != 0) return byDiff;
    final byGoals = b.scored.compareTo(a.scored);
    return byGoals != 0 ? byGoals : a.name.compareTo(b.name);
  });
}

typedef CompetitionOption = ({String id, String label, bool activeSeason});

List<CompetitionOption> competitionOptions(
  List<DbRow> seasons,
  List<DbRow> divisions,
  List<DbRow> competitions,
) {
  final seasonById = {for (final row in seasons) row['id']: row};
  final divisionById = {for (final row in divisions) row['id']: row};
  final options = <CompetitionOption>[];
  for (final c in competitions) {
    final season = seasonById[c['season_id']];
    final division = divisionById[c['division_id']];
    if (season == null ||
        division == null ||
        division['season_id'] != season['id'])
      continue;
    options.add((
      id: c['id'] as String,
      label: "${season['name']} / ${division['name']} / ${c['name']}",
      activeSeason: season['is_active'] == true,
    ));
  }
  return options;
}

Future<List<DbRow>> _pages(
  LeagueApi api,
  String leagueId,
  String table,
  String fields, {
  String? competitionId,
}) async {
  final rows = <DbRow>[];
  const limit = 250;
  for (var offset = 0; ; offset += limit) {
    var query = api.client.from(table).select(fields).eq('league_id', leagueId);
    if (competitionId != null)
      query = query.eq('competition_id', competitionId);
    final page = await query
        .order('created_at')
        .order('id')
        .range(offset, offset + limit - 1)
        .timeout(const Duration(seconds: 20));
    rows.addAll(page);
    if (page.length < limit) return rows;
  }
}

Future<List<DbRow>> competitionMatches(
  LeagueApi api,
  String leagueId,
  String competitionId,
) => _pages(
  api,
  leagueId,
  'matches',
  'id,round,status,starts_at,home_score,away_score,home_team_id,away_team_id,home_label,away_label',
  competitionId: competitionId,
);

class CompetitionView extends StatefulWidget {
  const CompetitionView(this.api, this.league, {super.key});
  final LeagueApi api;
  final DbRow league;
  @override
  State<CompetitionView> createState() => _CompetitionViewState();
}

class _CompetitionViewState extends State<CompetitionView> {
  String? selection;
  late var catalog = loadCatalog();
  Future<List<CompetitionOption>> loadCatalog() async {
    final id = widget.league['id'] as String;
    final data = await Future.wait([
      _pages(widget.api, id, 'seasons', 'id,name,is_active'),
      _pages(widget.api, id, 'divisions', 'id,name,season_id'),
      _pages(widget.api, id, 'competitions', 'id,name,season_id,division_id'),
    ]);
    return competitionOptions(data[0], data[1], data[2]);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Fixture y posiciones')),
    body: RequestView(
      request: catalog,
      retry: () => setState(() => catalog = loadCatalog()),
      builder: (options) {
        if (options.isEmpty)
          return const Center(
            child: Text('Todavía no hay una competencia disponible.'),
          );
        final selected =
            options.where((c) => c.id == selection).firstOrNull ??
            options.where((c) => c.activeSeason).firstOrNull ??
            options.first;
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: options.length == 1
                  ? Text(selected.label)
                  : DropdownButton<String>(
                      isExpanded: true,
                      value: selected.id,
                      items: [
                        for (final c in options)
                          DropdownMenuItem(
                            value: c.id,
                            child: Text(
                              c.label,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (id) => setState(() => selection = id),
                    ),
            ),
            Expanded(
              child: _CompetitionResults(
                widget.api,
                widget.league,
                selected.id,
                key: ValueKey(selected.id),
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _CompetitionResults extends StatefulWidget {
  const _CompetitionResults(
    this.api,
    this.league,
    this.competitionId, {
    super.key,
  });
  final LeagueApi api;
  final DbRow league;
  final String competitionId;
  @override
  State<_CompetitionResults> createState() => _CompetitionResultsState();
}

class _CompetitionResultsState extends State<_CompetitionResults> {
  late var request = load();
  Future<List<List<DbRow>>> load() {
    final id = widget.league['id'] as String;
    return Future.wait([
      _pages(widget.api, id, 'teams', 'id,name,is_active'),
      competitionMatches(widget.api, id, widget.competitionId),
    ]);
  }

  @override
  Widget build(BuildContext context) => RequestView(
    request: request,
    retry: () => setState(() => request = load()),
    builder: (data) {
      final names = {for (final t in data[0]) t['id']: t['name']};
      final games = [...data[1]]
        ..sort((a, b) {
          final round = (a['round'] as int? ?? 0).compareTo(
            b['round'] as int? ?? 0,
          );
          if (round != 0) return round;
          final date = (a['starts_at'] as String? ?? 'z').compareTo(
            b['starts_at'] as String? ?? 'z',
          );
          return date != 0 ? date : (a['id'] as String).compareTo(b['id']);
        });
      final table = widget.league['mode'] == 'teams'
          ? positions(widget.league, data[0], games)
          : <TeamPosition>[];
      return ListView(
        children: [
          if (table.isNotEmpty) const ListTile(title: Text('Posiciones')),
          for (final row in table)
            ListTile(
              title: Text(row.name),
              subtitle: Text('${row.played} PJ · DG ${row.difference}'),
              trailing: Text('${row.points} pts'),
            ),
          const ListTile(title: Text('Fixture')),
          if (games.isEmpty)
            const ListTile(title: Text('Todavía no hay partidos.')),
          for (final game in games)
            ListTile(
              title: Text(
                "${names[game['home_team_id']] ?? game['home_label'] ?? 'Local'} – ${names[game['away_team_id']] ?? game['away_label'] ?? 'Visitante'}",
              ),
              subtitle: Text(
                "Fecha ${game['round'] ?? 'por definir'} · ${game['status'] == 'completed' ? "${game['home_score']} – ${game['away_score']}" : 'Programado'}",
              ),
            ),
        ],
      );
    },
  );
}
