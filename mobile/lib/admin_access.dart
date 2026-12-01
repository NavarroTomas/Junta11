import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'api.dart';
import 'widgets.dart';

/// Wrap the Navigator so expiry also hides any editor pushed on top of Home.
class AdminAccess extends StatefulWidget {
  const AdminAccess(this.api, this.child, {super.key});
  final LeagueApi api;
  final Widget child;
  @override
  State<AdminAccess> createState() => _AdminAccessState();
}

class _AdminAccessState extends State<AdminAccess> with WidgetsBindingObserver {
  final code = TextEditingController();
  List<Factor> factors = [];
  String? factor, secret, error;
  bool allowed = false, busy = true;
  DateTime lastTouch = DateTime.now(), lastInput = DateTime.now();
  Timer? timer;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    timer = Timer.periodic(const Duration(seconds: 5), (_) => checkIdle());
    inspect();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    code.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) checkIdle();
  }

  void checkIdle() {
    if (allowed &&
        DateTime.now().difference(lastInput) >= const Duration(minutes: 15)) {
      setState(() {
        allowed = false;
        busy = true;
      });
      logout();
    }
  }

  Future<void> logout() async {
    try {
      await widget.api.logout();
    } catch (e) {
      if (mounted) {
        setState(() {
          error = message(e);
          busy = false;
        });
      }
    }
  }

  Future<bool> lease() async =>
      await widget.api.client
          .rpc('touch_admin_session')
          .timeout(const Duration(seconds: 15)) ==
      true;
  Future<void> inspect() async {
    if (mounted) {
      setState(() {
        busy = true;
        error = null;
      });
    }
    try {
      final mfa = widget.api.client.auth.mfa;
      if (mfa.getAuthenticatorAssuranceLevel().currentLevel ==
          AuthenticatorAssuranceLevels.aal2) {
        if (!await lease()) {
          await logout();
          return;
        }
        if (mounted) {
          setState(() {
            allowed = true;
            secret = null;
            lastInput = lastTouch = DateTime.now();
          });
        }
      } else {
        final list = await mfa.listFactors();
        if (mounted) {
          setState(() {
            factors = list.totp;
            factor = factors.firstOrNull?.id;
          });
        }
      }
    } catch (e) {
      if (mounted) setState(() => error = message(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> activity() async {
    checkIdle();
    if (!allowed) return;
    lastInput = DateTime.now();
    if (lastInput.difference(lastTouch) < const Duration(seconds: 30)) return;
    lastTouch = lastInput;
    try {
      if (!await lease() && mounted) {
        setState(() => allowed = false);
        await logout();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          allowed = false;
          error = message(e);
        });
      }
    }
  }

  Future<void> verify() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final mfa = widget.api.client.auth.mfa;
      if (factor == null) {
        final enrolled = await mfa.enroll(issuer: 'Junta11');
        if (mounted) {
          setState(() {
            factor = enrolled.id;
            secret = enrolled.totp!.secret;
          });
        }
      } else {
        final value = code.text.trim();
        if (!RegExp(r'^[0-9]{6}$').hasMatch(value)) {
          throw const FormatException('Ingresá los seis dígitos.');
        }
        await mfa.challengeAndVerify(factorId: factor!, code: value);
        if (!mounted) return;
        code.clear();
        await inspect();
      }
    } catch (e) {
      if (mounted) setState(() => error = message(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (allowed) {
      return Listener(
        onPointerDown: (_) => activity(),
        onPointerSignal: (_) => activity(),
        child: widget.child,
      );
    }
    return FormPage('Verificación en dos pasos', [
      if (busy) const CircularProgressIndicator(),
      if (secret != null)
        SelectableText(
          'Agregá Junta11 en tu autenticador con esta clave: ${secret!}',
        ),
      if (factors.length > 1)
        DropdownButton<String>(
          value: factor,
          items: [
            for (final f in factors)
              DropdownMenuItem(
                value: f.id,
                child: Text(f.friendlyName ?? f.id),
              ),
          ],
          onChanged: busy ? null : (id) => setState(() => factor = id),
        ),
      if (factor != null)
        TextField(
          controller: code,
          keyboardType: TextInputType.number,
          autofillHints: const [AutofillHints.oneTimeCode],
          maxLength: 6,
          decoration: const InputDecoration(labelText: 'Código de 6 dígitos'),
        ),
      if (error != null) Semantics(liveRegion: true, child: Text(error!)),
      if (error != null)
        TextButton(
          onPressed: busy ? null : inspect,
          child: const Text('Volver a comprobar'),
        ),
      FilledButton(
        onPressed: busy ? null : verify,
        child: Text(
          factor == null ? 'Configurar autenticador' : 'Verificar código',
        ),
      ),
      TextButton(
        onPressed: busy ? null : logout,
        child: const Text('Cerrar sesión'),
      ),
    ]);
  }
}
