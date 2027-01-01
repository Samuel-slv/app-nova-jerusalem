import 'package:flutter/material.dart';

import '../../services/auth.dart';
import '../../theme.dart';
import '../../widgets/comum.dart';
import 'admin_screen.dart';

/// Criar a senha nova. Aberta pelo link que chega por e-mail (administrador principal) ou, com
/// [primeiroLogin], logo depois de entrar com a senha inicial: sem criar a senha, não entra no painel.
class NovaSenhaScreen extends StatefulWidget {
  final bool primeiroLogin;
  const NovaSenhaScreen({super.key, this.primeiroLogin = false});
  @override
  State<NovaSenhaScreen> createState() => _NovaSenhaScreenState();
}

class _NovaSenhaScreenState extends State<NovaSenhaScreen> {
  final _senha = TextEditingController();
  final _senha2 = TextEditingController();
  final _foco2 = FocusNode();
  bool _ver = false;
  bool _carregando = false;
  String? _erro;

  @override
  void dispose() {
    _senha.dispose();
    _senha2.dispose();
    _foco2.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    if (_senha.text.length < 8) {
      setState(() => _erro = 'A senha precisa ter pelo menos 8 caracteres.');
      return;
    }
    if (_senha.text != _senha2.text) {
      setState(() => _erro = 'As duas senhas não são iguais.');
      return;
    }
    setState(() {
      _carregando = true;
      _erro = null;
    });
    final erro = widget.primeiroLogin
        ? await Auth.criarMinhaSenha(_senha.text)
        : await Auth.salvarNovaSenha(_senha.text);
    if (!mounted) return;
    if (erro != null) {
      setState(() {
        _carregando = false;
        _erro = erro;
      });
      return;
    }
    mostrarMsg(context, 'Senha nova salva.');
    if (Auth.isAdmin.value) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const AdminScreen()));
    } else {
      await Auth.sair();
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      onPopInvokedWithResult: (voltou, _) => voltou ? Auth.sair() : null, // desistiu: não fica conectado
      child: Scaffold(
      appBar: AppBar(title: const Text('Criar nova senha')),
      body: Centralizado(
        max: 440,
        child: AutofillGroup(
          child: ListView(padding: const EdgeInsets.all(24), children: [
            const Icon(Icons.lock_reset, size: 64, color: Cores.principal),
            const SizedBox(height: 8),
            Text(
              widget.primeiroLogin
                  ? 'Bem-vindo(a), ${Auth.nomeAtual ?? ''}! Antes de entrar, crie a sua senha. '
                      'Ela é só sua: não conte para ninguém.'
                  : 'Crie a sua nova senha${Auth.nomeAtual == null ? '' : ' para ${Auth.nomeAtual}'}.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.black54),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _senha,
              obscureText: !_ver,
              autocorrect: false,
              enableSuggestions: false,
              keyboardType: TextInputType.visiblePassword,
              autofillHints: const [AutofillHints.newPassword],
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => _foco2.requestFocus(),
              decoration: InputDecoration(
                labelText: 'Nova senha (mín. 8 caracteres)',
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  tooltip: _ver ? 'Esconder senha' : 'Mostrar senha',
                  icon: Icon(_ver ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => setState(() => _ver = !_ver),
                ),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _senha2,
              focusNode: _foco2,
              obscureText: !_ver,
              autocorrect: false,
              enableSuggestions: false,
              keyboardType: TextInputType.visiblePassword,
              autofillHints: const [AutofillHints.newPassword],
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _salvar(),
              decoration: const InputDecoration(labelText: 'Repita a nova senha', prefixIcon: Icon(Icons.lock_outline)),
            ),
            if (_erro != null) ...[
              const SizedBox(height: 14),
              Text(_erro!, style: const TextStyle(color: Color(0xFFC62828))),
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _carregando ? null : _salvar,
              child: _carregando
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Salvar nova senha'),
            ),
          ]),
        ),
      ),
      ),
    );
  }
}
