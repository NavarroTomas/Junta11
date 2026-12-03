import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'admin_access.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'home.dart';
import 'widgets.dart';

const passwordHint = 'Usá al menos 8 caracteres, una mayúscula y un carácter especial (por ejemplo, !).';

bool validNewPassword(String value) =>
    value.runes.length >= 8 &&
    RegExp(r'\p{Lu}', unicode: true).hasMatch(value) &&
    RegExp(r'[\p{P}\p{S}]', unicode: true).hasMatch(value);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const environment = String.fromEnvironment(
    'JUNTA11_ENV',
    defaultValue: 'test',
  );
  final production = jsonDecode(
    await rootBundle.loadString('assets/platform.json'),
  );
  final String url;
  final String key;
  if (environment == 'production') {
    url = production['NEXT_PUBLIC_SUPABASE_URL'];
    key = production['NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY'];
  } else {
    url = const String.fromEnvironment('JUNTA11_TEST_SUPABASE_URL');
    key = const String.fromEnvironment('JUNTA11_TEST_SUPABASE_PUBLISHABLE_KEY');
    final uri = Uri.tryParse(url);
    if (environment != 'test' ||
        uri == null ||
        !RegExp(r'^https://[a-z0-9]+\.supabase\.co$').hasMatch(url) ||
        uri.origin ==
            Uri.parse(production['NEXT_PUBLIC_SUPABASE_URL']).origin ||
        !RegExp(r'^sb_publishable_[A-Za-z0-9_-]+$').hasMatch(key)) {
      runApp(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: Text(
                'Configurá el proyecto de pruebas de Junta11 para iniciar la app.',
              ),
            ),
          ),
        ),
      );
      return;
    }
  }
  final previous = await SharedPreferences.getInstance();
  await previous.remove(
    'sb-${Uri.parse(url).host.split('.').first}-auth-token',
  );
  await Supabase.initialize(
    url: url,
    publishableKey: key,
    authOptions: const FlutterAuthClientOptions(
      localStorage: EmptyLocalStorage(),
    ),
  );
  runApp(Junta11(LeagueApi(Supabase.instance.client)));
}

class Junta11 extends StatelessWidget {
  const Junta11(this.api, {super.key});
  final LeagueApi api;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Junta11',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: orange),
      scaffoldBackgroundColor: Colors.white,
      appBarTheme: const AppBarTheme(backgroundColor: Colors.white),
      inputDecorationTheme: const InputDecorationTheme(
        border: UnderlineInputBorder(),
      ),
    ),
    home: AccountRoot(api),
  );
}

class AccountRoot extends StatefulWidget {
  const AccountRoot(this.api, {super.key});
  final LeagueApi api;
  @override
  State<AccountRoot> createState() => _AccountRootState();
}

class _AccountRootState extends State<AccountRoot> {
  late final StreamSubscription<AuthState> subscription;
  @override
  void initState() {
    super.initState();
    subscription = widget.api.client.auth.onAuthStateChange.listen(
      (state) {
        if (!mounted) return;
        setState(() {
          if (state.event == AuthChangeEvent.passwordRecovery) recovery = true;
          if (state.session == null) recovery = false;
        });
      },
      onError: (Object e) {
        if (mounted) setState(() => failure = message(e));
      },
    );
  }

  bool recovery = false;
  String? failure;

  @override
  void dispose() {
    subscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.api.client.auth.currentUser;
    if (failure != null) {
      return FormPage('Acceso', [
        Text(failure!),
        TextButton(
          onPressed: () => setState(() => failure = null),
          child: const Text('Reintentar'),
        ),
      ]);
    }
    if (user == null) return Login(widget.api);
    return AdminAccess(
      widget.api,
      Navigator(
        key: ValueKey(recovery),
        onGenerateRoute: (_) => MaterialPageRoute<void>(
          builder: (_) => recovery
              ? ChangePassword(
                  widget.api,
                  () => setState(() => recovery = false),
                )
              : LeagueHome(widget.api),
        ),
      ),
      key: ValueKey(user.id),
    );
  }
}

class ChangePassword extends StatefulWidget {
  const ChangePassword(this.api, this.done, {super.key});
  final LeagueApi api;
  final VoidCallback done;
  @override
  State<ChangePassword> createState() => _ChangePasswordState();
}

class _ChangePasswordState extends State<ChangePassword> {
  final password = TextEditingController();
  String? error;
  bool busy = false;
  @override
  void dispose() {
    password.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (!validNewPassword(password.text)) {
        throw const FormatException(passwordHint);
      }
      await widget.api.client.auth.updateUser(
        UserAttributes(password: password.text),
      );
      if (mounted) widget.done();
    } catch (e) {
      if (mounted) setState(() => error = message(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FormPage('Nueva contraseña', [
    TextField(
      controller: password,
      obscureText: true,
      autofillHints: const [AutofillHints.newPassword],
      decoration: const InputDecoration(
        labelText: 'Nueva contraseña',
        helperText: passwordHint,
        helperMaxLines: 3,
      ),
    ),
    if (error != null) Semantics(liveRegion: true, child: Text(error!)),
    FilledButton(
      onPressed: busy ? null : save,
      child: const Text('Guardar contraseña'),
    ),
  ]);
}

class Login extends StatefulWidget {
  const Login(this.api, {super.key});
  final LeagueApi api;
  @override
  State<Login> createState() => _LoginState();
}

class _LoginState extends State<Login> {
  final email = TextEditingController(), password = TextEditingController();
  bool busy = false, hidden = true;
  String error = '', notice = '';
  String mode = 'login';
  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final address = email.text.trim();
      if (!address.contains('@')) {
        throw const FormatException('Revisá el correo electrónico.');
      }
      const callback = 'ar.junta11.app://auth/callback';
      if (mode == 'register') {
        if (!validNewPassword(password.text)) {
          throw const FormatException(passwordHint);
        }
        await widget.api.client.auth.signUp(
          email: address,
          password: password.text,
          emailRedirectTo: callback,
        );
        if (mounted) {
          setState(
            () => notice =
                'Revisá tu correo para confirmar la cuenta y volvé a Junta11.',
          );
        }
      } else if (mode == 'reset') {
        await widget.api.client.auth.resetPasswordForEmail(
          address,
          redirectTo: callback,
        );
        if (mounted) {
          setState(
            () => notice = 'Si existe una cuenta, recibirás un enlace para elegir una contraseña.',
          );
        }
      } else {
        await widget.api.login(address, password.text);
      }
      if (mounted) password.clear();
    } catch (e) {
      if (mounted) setState(() => error = message(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FormPage(
    mode == 'login'
        ? 'Iniciar sesión'
        : mode == 'register'
        ? 'Crear cuenta'
        : 'Recuperar acceso',
    [
      TextField(
        controller: email,
        keyboardType: TextInputType.emailAddress,
        autofillHints: const [AutofillHints.email],
        decoration: const InputDecoration(labelText: 'Correo electrónico'),
      ),
      if (mode != 'reset')
        TextField(
          controller: password,
          obscureText: hidden,
          onSubmitted: (_) => submit(),
          decoration: InputDecoration(
            labelText: 'Contraseña',
              helperText: mode == 'register' ? passwordHint : null,
              helperMaxLines: 3,
            suffixIcon: IconButton(
              tooltip: hidden ? 'Mostrar contraseña' : 'Ocultar contraseña',
              onPressed: () => setState(() => hidden = !hidden),
              icon: Icon(
                hidden
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
            ),
          ),
        ),
      if (error.isNotEmpty) Semantics(liveRegion: true, child: Text(error)),
      if (notice.isNotEmpty) Semantics(liveRegion: true, child: Text(notice)),
      OutlinedButton(
        onPressed: busy ? null : submit,
        child: Text(
          busy
              ? 'Un momento…'
              : mode == 'login'
              ? 'Ingresar'
              : mode == 'register'
              ? 'Crear cuenta'
              : 'Enviar enlace',
        ),
      ),
      for (final option in {
        'login': 'Volver a iniciar sesión',
        'register': 'Crear una cuenta',
        'reset': 'Olvidé mi contraseña',
      }.entries)
        if (option.key != mode)
          TextButton(
            onPressed: busy
                ? null
                : () => setState(() {
                    mode = option.key;
                    error = '';
                    notice = '';
                    password.clear();
                  }),
            child: Text(option.value),
          ),
    ],
  );
}
