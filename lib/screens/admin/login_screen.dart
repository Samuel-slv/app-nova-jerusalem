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
    final largura = MediaQuery.sizeOf(context).width;
    final largo = largura >= 860;
    final marca = Container(
      decoration: const BoxDecoration(
          gradient: LinearGradient(
              begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF143A6B), Cores.azulEscuro])),
      child: CustomPaint(
        painter: _DesenhoIgreja(),
        child: Padding(
          padding: EdgeInsets.all(largo ? 36 : 22),
          child: largo
              ? const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [_Logo(72), SizedBox(height: 40), _Nome(30)])
              : const Row(children: [_Logo(60), SizedBox(width: 16), Expanded(child: _Nome(20))]),
        ),
      ),
    );
    final form = Padding(padding: EdgeInsets.all(largo ? 42 : 24), child: _formulario());
    return Scaffold(
      backgroundColor: Cores.azulEscuro,
      body: Container(
        decoration: const BoxDecoration(
            gradient: RadialGradient(
                center: Alignment(-0.6, 0.4), radius: 1.1, colors: [Color(0xFF1D4E89), Cores.azulEscuro])),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(largo ? 32 : 16),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: largo ? 930 : 460),
                child: Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  clipBehavior: Clip.antiAlias,
                  child: largo
                      ? IntrinsicHeight(
                          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            Expanded(flex: 46, child: marca),
                            Expanded(flex: 54, child: form),
                          ]),
                        )
                      : Column(mainAxisSize: MainAxisSize.min, children: [marca, form]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _formulario() {
    Widget rotulo(String t) => ExcludeSemantics(
        child: Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(t, style: const TextStyle(fontWeight: FontWeight.w600, color: Cores.azulEscuro))));
    InputDecoration caixa([String? dica]) {
      final b = OutlineInputBorder(
          borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFF8592A6)));
      return InputDecoration(hintText: dica, border: b, enabledBorder: b);
    }

    return AutofillGroup(
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Acessar o painel',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: Cores.azulEscuro)),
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
              backgroundColor: const Color(0xFF1857B6), minimumSize: const Size.fromHeight(48)),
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
        child: Image.asset('assets/logo.png',
            semanticLabel: 'Logo Nova Jerusalém', errorBuilder: (_, __, ___) => const SizedBox()),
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
              style: TextStyle(color: Color(0xFFF0C95A), fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.5)),
          const SizedBox(height: 8),
          Text('AD3 Nova Jerusalém',
              style: TextStyle(color: Colors.white, fontSize: tamanho, fontWeight: FontWeight.w700, height: 1.2)),
        ],
      );
}

/// Igreja em traços no pé do quadro azul (só quando há espaço)
class _DesenhoIgreja extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    if (s.height < 360) return;
    final w = s.width, chao = s.height - 24, cx = w * 0.56, u = w / 430;
    final azul = Paint()
      ..color = const Color(0x997FA8D0)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final ouro = Paint()
      ..color = const Color(0xCCC9A227)
      ..strokeWidth = 1.5;
    canvas.drawCircle(Offset(cx + 40 * u, chao - 90 * u), 86 * u, Paint()..color = const Color(0x336FA8DC));
    void linha(double x1, double y1, double x2, double y2, Paint p) =>
        canvas.drawLine(Offset(cx + x1 * u, chao - y1 * u), Offset(cx + x2 * u, chao - y2 * u), p);
    for (final (meia, topo, beiral) in [(135.0, 130.0, 52.0), (100.0, 113.0, 57.0), (66.0, 96.0, 57.0)]) {
      for (final lado in [-1.0, 1.0]) {
        linha(0, topo, meia * lado, beiral, azul);
        linha(meia * lado, beiral, meia * lado, 0, azul);
      }
    }
    final porta = Path()
      ..moveTo(cx - 33 * u, chao)
      ..lineTo(cx - 33 * u, chao - 40 * u)
      ..arcToPoint(Offset(cx + 33 * u, chao - 40 * u), radius: Radius.circular(33 * u))
      ..lineTo(cx + 33 * u, chao);
    canvas.drawPath(porta, azul);
    linha(0, 0, 0, 73, azul);
    linha(0, 122, 0, 176, ouro);
    linha(-15, 160, 15, 160, ouro);
    canvas.drawLine(Offset(0, chao), Offset(w, chao), ouro);
  }

  @override
  bool shouldRepaint(_DesenhoIgreja _) => false;
}
