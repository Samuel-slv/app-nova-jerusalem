import 'package:flutter/material.dart';

import '../../services/auth.dart';
import '../../theme.dart';
import 'admin_screen.dart';
import 'nova_senha_screen.dart';

/// Entrada da Área da Liderança: nome de usuário e senha (o administrador principal usa o e-mail).
/// No primeiro login, com a senha inicial, a pessoa é levada a criar a senha dela.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _login = TextEditingController();
  final _senha = TextEditingController();
  final _focoSenha = FocusNode();
  bool _carregando = false;
  bool _verSenha = false;
  String? _erro;

  @override
  void dispose() {
    _login.dispose();
    _senha.dispose();
    _focoSenha.dispose();
    super.dispose();
  }

  Future<void> _entrar() async {
    if (_carregando) return;
    if (_login.text.trim().isEmpty || _senha.text.isEmpty) {
      setState(() => _erro = 'Digite o usuário e a senha.');
      return;
    }
    setState(() {
      _carregando = true;
      _erro = null;
    });
    final erro = await Auth.entrar(_login.text, _senha.text);
    if (!mounted) return;
    if (erro == null || erro == Auth.precisaCriarSenha) {
      Navigator.pushReplacement(
          context,
          MaterialPageRoute(
              builder: (_) => erro == null ? const AdminScreen() : const NovaSenhaScreen(primeiroLogin: true)));
      return;
    }
    setState(() {
      _carregando = false;
      _erro = erro;
    });
  }

  void _aviso(IconData icone, String titulo, String texto) => showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: Icon(icone, color: Cores.azul, size: 36),
          title: Text(titulo),
          content: Text(texto),
          actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Entendi'))],
        ),
      );

  Future<void> _esqueci() async {
    final login = _login.text.trim();
    if (!login.contains('@')) {
      _aviso(Icons.chat_outlined, 'Esqueceu a senha?',
          'Peça uma senha nova ao administrador pelo WhatsApp. Ele libera na hora e você cria outra ao entrar.');
      return;
    }
    setState(() {
      _carregando = true;
      _erro = null;
    });
    final erro = await Auth.enviarRedefinicao(login);
    if (!mounted) return;
    setState(() {
      _carregando = false;
      _erro = erro;
    });
    if (erro != null) return;
    _aviso(
        Icons.mark_email_read_outlined,
        'Confira o seu e-mail',
        'Se $login tiver acesso à Área da Liderança, enviamos um link para criar uma senha nova.\n\n'
            'Abra o e-mail neste mesmo aparelho e toque em "Criar nova senha". '
            'O link vale por 1 hora. Se não chegar, confira a caixa de spam.');
  }

  @override
  Widget build(BuildContext context) {
    final tela = MediaQuery.sizeOf(context);
    final largo = tela.width >= 860;
    final form = Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(horizontal: largo ? 48 : 24, vertical: 28),
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: _formulario()),
      ),
    );
    return Theme(
      data: Theme.of(context)
          .copyWith(colorScheme: ColorScheme.fromSeed(seedColor: _Verde.fachada, primary: _Verde.escuro)),
      child: Scaffold(
        backgroundColor: Colors.white,
        body: largo
            ? Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(
                  flex: 52,
                  child: CustomPaint(
                    painter: const _Fachada(),
                    child: const Padding(
                      padding: EdgeInsets.all(44),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        _Logo(76),
                        SizedBox(width: 20),
                        Expanded(child: Padding(padding: EdgeInsets.only(top: 8), child: _Nome(34))),
                      ]),
                    ),
                  ),
                ),
                Expanded(flex: 48, child: form),
              ])
            : Column(children: [
                CustomPaint(
                  painter: const _Listas(),
                  child: const SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(20, 20, 20, 58),
                      child: Row(children: [_Logo(60), SizedBox(width: 16), Expanded(child: _Nome(22))]),
                    ),
                  ),
                ),
                Expanded(child: form),
              ]),
      ),
    );
  }

  Widget _formulario() {
    Widget rotulo(String t) => ExcludeSemantics(
        child: Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(t, style: const TextStyle(fontWeight: FontWeight.w600, color: _Verde.maisEscuro))));
    InputDecoration caixa([String? dica]) {
      final b = OutlineInputBorder(
          borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFF8592A6)));
      return InputDecoration(hintText: dica, border: b, enabledBorder: b);
    }

    return AutofillGroup(
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Acessar o painel',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: _Verde.maisEscuro)),
        const SizedBox(height: 4),
        const Text('Acesso restrito ao pastor e à liderança', style: TextStyle(color: Color(0xFF55637A))),
        const SizedBox(height: 22),
        rotulo('Usuário ou e-mail'),
        Semantics(
          label: 'Usuário ou e-mail',
          child: TextField(
            controller: _login,
            autofillHints: const [AutofillHints.username],
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.next,
            onSubmitted: (_) => _focoSenha.requestFocus(),
            decoration: caixa('Ex.: Maria Souza'),
          ),
        ),
        const SizedBox(height: 18),
        rotulo('Senha'),
        Semantics(
          label: 'Senha',
          child: TextField(
            controller: _senha,
            focusNode: _focoSenha,
            obscureText: !_verSenha,
            autocorrect: false,
            enableSuggestions: false,
            keyboardType: TextInputType.visiblePassword,
            autofillHints: const [AutofillHints.password],
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _entrar(),
            decoration: caixa(),
          ),
        ),
        CheckboxListTile(
          value: _verSenha,
          onChanged: (v) => setState(() => _verSenha = v ?? false),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text('Mostrar senha', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        ),
        const Text('Primeira vez? Entre com a senha inicial que o administrador passou e crie a sua.',
            style: TextStyle(fontSize: 13, color: Color(0xFF55637A))),
        if (_erro != null)
          Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Text(_erro!, style: const TextStyle(color: Color(0xFFC62828)))),
        const SizedBox(height: 22),
        FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: _Verde.escuro, minimumSize: const Size.fromHeight(48)),
          onPressed: _carregando ? null : _entrar,
          child: _carregando
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Entrar', style: TextStyle(fontWeight: FontWeight.w700)),
        ),
        const SizedBox(height: 8),
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size.fromHeight(44)),
          onPressed: _carregando ? null : _esqueci,
          child: const Text('Esqueci minha senha', style: TextStyle(fontWeight: FontWeight.w600)),
        ),
        const SizedBox(height: 4),
        OutlinedButton(
          style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(46),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
          onPressed: () => Navigator.maybePop(context),
          child: const Text('Voltar para o site'),
        ),
      ]),
    );
  }
}

class _Logo extends StatelessWidget {
  final double lado;
  const _Logo(this.lado);
  @override
  Widget build(BuildContext context) => Container(
        width: lado,
        height: lado,
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
        child: Image.asset('assets/logo_ad3.png',
            color: _Verde.escuro,
            semanticLabel: 'Logo AD3', errorBuilder: (_, __, ___) => const SizedBox()),
      );
}

class _Nome extends StatelessWidget {
  final double tamanho;
  const _Nome(this.tamanho);
  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('ÁREA DA LIDERANÇA',
              style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.5)),
          const SizedBox(height: 8),
          Text('AD3 Jerusalém',
              style: TextStyle(color: Colors.white, fontSize: tamanho, fontWeight: FontWeight.w700, height: 1.2)),
        ],
      );
}

/// Cores da fachada da Nova Jerusalém
class _Verde {
  static const fachada = Color(0xFF2F7D2B);
  static const escuro = Color(0xFF1F5E1E);
  static const maisEscuro = Color(0xFF17491A);
}

/// Faixas verdes, umas mais escuras, separadas por listas brancas (como a parede da igreja)
void _faixas(Canvas canvas, Rect r, double alturaFaixa, double lista) {
  const tons = [_Verde.fachada, _Verde.escuro, _Verde.fachada, _Verde.fachada, _Verde.maisEscuro];
  canvas.save();
  canvas.clipRect(r);
  var i = 0;
  for (var y = r.top; y < r.bottom; y += alturaFaixa, i++) {
    canvas.drawRect(Rect.fromLTWH(r.left, y, r.width, alturaFaixa + 1), Paint()..color = tons[i % tons.length]);
    if (i > 0) canvas.drawRect(Rect.fromLTWH(r.left, y, r.width, lista), Paint()..color = Colors.white);
  }
  canvas.restore();
}

/// Celular: cabeçalho verde com as listas no pé
class _Listas extends CustomPainter {
  const _Listas();
  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawRect(Offset.zero & s, Paint()..color = _Verde.fachada);
    _faixas(canvas, Rect.fromLTRB(0, s.height - 39, s.width, s.height), 13, 2);
    canvas.drawRect(Rect.fromLTWH(0, s.height - 39, s.width, 2), Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_Listas _) => false;
}

/// Computador: a frente da igreja
class _Fachada extends CustomPainter {
  const _Fachada();

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    void caixa(double x, double y, double l, double a, Color c) =>
        canvas.drawRect(Rect.fromLTWH(x, y, l, a), Paint()..color = c);
    caixa(0, 0, w, h, _Verde.escuro);
    if (h < 420) return;
    // u: tamanho do desenho; cabe na largura e sobra lugar para o nome em cima
    final u = (w / 640).clamp(0.0, (h - 190) / 400), chao = h - 56 * u, x0 = (w - 560 * u) / 2;
    double x(double v) => x0 + v * u;
    double y(double v) => chao - v * u;
    canvas.drawCircle(Offset(x(300), y(190)), 250 * u, Paint()..color = const Color(0x1FFFFFFF));
    // parede branca do templo, com janelas
    caixa(x(0), y(190), 260 * u, 190 * u, const Color(0xFFF4F6F2));
    caixa(x(0), y(214), 260 * u, 24 * u, const Color(0xFF8C9489));
    for (final v in [24.0, 104.0]) {
      caixa(x(v), y(130), 58 * u, 74 * u, const Color(0xFF26332B));
      caixa(x(v + 28), y(130), 2 * u, 74 * u, const Color(0xFFF4F6F2));
    }
    // pórtico verde com as listas brancas
    _faixas(canvas, Rect.fromLTRB(x(190), y(274), x(540), chao), 34 * u, 2.5 * u);
    caixa(x(190), y(340), 350 * u, 66 * u, _Verde.fachada);
    caixa(x(190), y(274), 350 * u, 2.5 * u, Colors.white);
    final letreiro = TextPainter(
      text: TextSpan(
          text: 'ASSEMBLEIA DE DEUS',
          style: TextStyle(color: Colors.white, fontSize: 24 * u, fontWeight: FontWeight.w700, letterSpacing: 1.5 * u)),
      textDirection: TextDirection.ltr,
    )..layout();
    letreiro.paint(canvas, Offset(x(365) - letreiro.width / 2, y(307) - letreiro.height / 2));
    // entrada: parede branca com a cruz, marquise e portas de vidro
    caixa(x(275), y(274), 180 * u, 274 * u, Colors.white);
    caixa(x(362), y(258), 6 * u, 64 * u, const Color(0xFFC9A227));
    caixa(x(347), y(240), 36 * u, 6 * u, const Color(0xFFC9A227));
    caixa(x(262), y(178), 206 * u, 30 * u, const Color(0xFF15191A));
    caixa(x(286), y(140), 158 * u, 140 * u, const Color(0xFF26332B));
    for (final v in [324.0, 364.0, 404.0]) {
      caixa(x(v), y(140), 2 * u, 140 * u, const Color(0xFFB9C4BB));
    }
    // gramado e calçada
    caixa(0, chao, w, h - chao, _Verde.maisEscuro);
    canvas.drawPath(
        Path()..addPolygon([Offset(x(286), chao), Offset(x(444), chao), Offset(x(480), h), Offset(x(250), h)], true),
        Paint()..color = const Color(0xFFD5DAD3));
    final folha = Paint()..color = const Color(0xFF4C9A3F);
    for (final v in [20.0, 52.0, 88.0, 212.0, 242.0, 478.0, 508.0]) {
      canvas.drawArc(Rect.fromCircle(center: Offset(x(v), chao), radius: 20 * u), 3.1416, 3.1416, true, folha);
    }
  }

  @override
  bool shouldRepaint(_Fachada _) => false;
}
