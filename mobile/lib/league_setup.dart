import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'widgets.dart';

String creationId() {
  final rng = Random.secure();
  final bytes = List.generate(16, (_) => rng.nextInt(256));
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return [
    hex.substring(0, 8),
    hex.substring(8, 12),
    hex.substring(12, 16),
    hex.substring(16, 20),
    hex.substring(20),
  ].join('-');
}

class NewLeague extends StatefulWidget {
  const NewLeague(this.api, {super.key});
  final LeagueApi api;
  @override
  State<NewLeague> createState() => _NewLeagueState();
}

class _NewLeagueState extends State<NewLeague> {
  final requestId = creationId(), name = TextEditingController();
  bool busy = false, friends = false;
  String? error;
  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final title = name.text.trim();
      if (title.isEmpty || title.length > 80) {
        throw const FormatException(
          'Ingresá un nombre de hasta 80 caracteres.',
        );
      }
      final slug = title
          .toLowerCase()
          .replaceAll(RegExp('[^a-z0-9]+'), '-')
          .replaceAll(RegExp(r'^-|-$'), '');
      final result = await widget.api.client
          .rpc(
            'create_league',
            params: {
              'p_request_id': requestId,
              'p_name': title,
              'p_slug': slug.isEmpty
                  ? 'liga'
                  : slug.substring(0, min(55, slug.length)),
              'p_mode': friends ? 'players' : 'teams',
              'p_purpose': friends ? 'friends' : 'amateur',
              'p_description': '',
              'p_expected': 0,
              'p_format': friends ? 'friendly' : 'round_robin',
              'p_primary': '#216348',
              'p_secondary': '#dbe99d',
            },
          )
          .timeout(const Duration(seconds: 20));
      if (result is! Map || result['slug'] is! String) {
        throw const FormatException(
          'No se confirmó la creación. Volvé a intentar.',
        );
      }
      if (mounted) Navigator.pop(context, result['slug']);
    } catch (e) {
      if (mounted) setState(() => error = message(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FormPage('Crear liga', [
    TextField(
      controller: name,
      enabled: !busy,
      maxLength: 80,
      decoration: const InputDecoration(labelText: 'Nombre de la liga'),
    ),
    SwitchListTile(
      value: friends,
      onChanged: busy ? null : (v) => setState(() => friends = v),
      title: const Text('Partidos entre amigos'),
      subtitle: Text(
        friends
            ? 'Jugadores con equipos que cambian en cada partido'
            : 'Liga por equipos, todos contra todos',
      ),
    ),
    if (error != null) Semantics(liveRegion: true, child: Text(error!)),
    FilledButton(
      onPressed: busy ? null : save,
      child: Text(busy ? 'Creando…' : 'Crear liga privada'),
    ),
  ]);
}
