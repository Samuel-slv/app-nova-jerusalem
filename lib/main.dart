import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'screens/admin/nova_senha_screen.dart';
import 'screens/home_screen.dart';
import 'screens/legal_screen.dart';
import 'services/auth.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Acessibilidade no site: liga a árvore de leitores de tela SÓ no computador (Windows/Linux).
  // No celular/tablet (Android, iPhone, iPad — que pode se identificar como macOS) forçar a
  // semântica faz o toque cair nos nós de acessibilidade e o teclado não abre nos campos de texto.
  // Nesses aparelhos o Flutter mantém o botão próprio "Ativar acessibilidade" para leitores de tela.
  if (kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows || defaultTargetPlatform == TargetPlatform.linux)) {
    SemanticsBinding.instance.ensureSemantics();
  }
  await initializeDateFormatting('pt_BR');
  if (Config.configurado) {
    await Supabase.initialize(
      url: Config.supabaseUrl,
      anonKey: Config.supabaseAnonKey,
      // O login fica só na memória da aba: fechou o navegador ou desligou o aparelho, saiu do painel.
      authOptions: const FlutterAuthClientOptions(localStorage: EmptyLocalStorage()),
    );
    await Auth.esquecerLoginAntigo();
    await Auth.verificar();
  }
  runApp(const App());
  if (Config.configurado) _ouvirRedefinicaoDeSenha();
}

/// Navegação de fora das telas (link de "redefinir senha" que chega por e-mail)
final navegador = GlobalKey<NavigatorState>();
bool _telaNovaSenhaAberta = false;

void _abrirNovaSenha() {
  if (_telaNovaSenhaAberta) return;
  _telaNovaSenhaAberta = true;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    navegador.currentState
        ?.push(MaterialPageRoute(builder: (_) => const NovaSenhaScreen()))
        .whenComplete(() => _telaNovaSenhaAberta = false);
  });
}

void _ouvirRedefinicaoDeSenha() {
  final auth = Supabase.instance.client.auth;
  auth.onAuthStateChange.listen((s) {
    if (s.event == AuthChangeEvent.passwordRecovery) _abrirNovaSenha();
  });
  // garantia: voltou do link do e-mail (?redefinir=1) já com a sessão do link
  if (Auth.veioDoLinkDeRedefinicao && auth.currentSession != null) _abrirNovaSenha();
}

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navegador,
      title: Config.nomeCurto,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      initialRoute: '/',
      routes: {
        '/': (_) => Config.configurado ? const HomeScreen() : const _FaltaConfigurar(),
        '/privacidade': (_) => const LegalScreen(tipo: TipoLegal.privacidade),
        '/termos': (_) => const LegalScreen(tipo: TipoLegal.termos),
        '/exclusao-de-dados': (_) => const LegalScreen(tipo: TipoLegal.exclusao),
      },
    );
  }
}

/// Aparece só se as chaves do Supabase ainda não foram coladas em lib/config.dart
class _FaltaConfigurar extends StatelessWidget {
  const _FaltaConfigurar();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.settings_suggest, size: 64, color: Cores.principal),
            SizedBox(height: 16),
            Text('Quase lá!', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
            SizedBox(height: 8),
            Text(
              'Falta colar a Project URL e a chave do Supabase no arquivo lib/config.dart.',
              textAlign: TextAlign.center,
            ),
          ]),
        ),
      ),
    );
  }
}
