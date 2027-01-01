import 'package:flutter/material.dart';

import '../../services/auth.dart';
import '../../theme.dart';
import '../../widgets/comum.dart';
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
    return Scaffold(
      appBar: AppBar(title: const Text('Área da Liderança')),
      body: Centralizado(
        max: 440,
        child: AutofillGroup(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Icon(Icons.admin_panel_settings, size: 64, color: Cores.azul),
              const SizedBox(height: 8),
              const Text('Acesso restrito ao pastor e à liderança.',
                  textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)),
              const SizedBox(height: 24),
              TextField(
                controller: _login,
                autofillHints: const [AutofillHints.username],
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.next,
                onSubmitted: (_) => _focoSenha.requestFocus(),
                decoration: const InputDecoration(
                    labelText: 'Usuário', hintText: 'Ex.: Maria Souza', prefixIcon: Icon(Icons.person_outline)),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _senha,
                focusNode: _focoSenha,
                obscureText: !_verSenha,
                autocorrect: false,
                enableSuggestions: false,
                keyboardType: TextInputType.visiblePassword,
                autofillHints: const [AutofillHints.password],
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _entrar(),
                decoration: InputDecoration(
                  labelText: 'Senha',
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    tooltip: _verSenha ? 'Esconder senha' : 'Mostrar senha',
                    icon: Icon(_verSenha ? Icons.visibility_off : Icons.visibility),
                    onPressed: () => setState(() => _verSenha = !_verSenha),
                  ),
                ),
              ),
              if (_erro != null) ...[
                const SizedBox(height: 14),
                Text(_erro!, style: const TextStyle(color: Color(0xFFC62828))),
              ],
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _carregando ? null : _entrar,
                child: _carregando
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Entrar'),
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: _carregando ? null : _esqueci,
                icon: const Icon(Icons.lock_reset),
                label: const Text('Esqueci minha senha'),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
