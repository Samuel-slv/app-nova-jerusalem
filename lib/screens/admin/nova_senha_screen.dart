import 'package:flutter/material.dart';

import '../../services/auth.dart';
import '../../theme.dart';
import '../../widgets/comum.dart';
import 'admin_screen.dart';
import 'login_screen.dart';
import 'mfa_screen.dart';

/// Aberta pelo link "Redefinir senha" que chega por e-mail.
/// A pessoa já volta logada pelo link (válido por pouco tempo) e só cria a senha nova aqui.
class NovaSenhaScreen extends StatefulWidget {
  const NovaSenhaScreen({super.key});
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
    final regra = Auth.validarSenhaNova(_senha.text);
    if (regra != null) {
      setState(() => _erro = regra);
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
    // Com o autenticador cadastrado, o Supabase só troca a senha depois do código
    if (await Auth.precisaCodigoParaTrocarSenha()) {
      if (!mounted) return;
      final ok = await Navigator.push<bool>(
          context, MaterialPageRoute(builder: (_) => const MfaScreen(modo: ModoMfa.verificar)));
      if (!mounted) return;
      if (ok != true) {
        setState(() {
          _carregando = false;
          _erro = 'Para trocar a senha, confirme o código do app autenticador.';
        });
        return;
      }
    }
    final erro = await Auth.salvarNovaSenha(_senha.text);
    if (!mounted) return;
    if (erro != null) {
      setState(() {
        _carregando = false;
        _erro = erro;
      });
      return;
    }
    mostrarMsg(context, 'Senha nova salva. Por segurança, os outros aparelhos conectados foram desconectados.');
    final passo = await Auth.proximoPasso();
    if (!mounted) return;
    if (passo == PassoAcesso.painel) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const AdminScreen()));
    } else if (passo == PassoAcesso.semAcesso || passo == PassoAcesso.erro) {
      await Auth.sair();
      if (mounted) Navigator.pop(context);
    } else {
      // falta o código / o cadastro do autenticador: a tela de entrada continua daqui
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Criar nova senha')),
      body: Centralizado(
        max: 440,
        child: AutofillGroup(
          child: ListView(padding: const EdgeInsets.all(24), children: [
            const Icon(Icons.lock_reset, size: 64, color: Cores.azul),
            const SizedBox(height: 8),
            Text(
              'Crie a sua nova senha${Auth.emailAtual == null ? '' : ' para ${Auth.emailAtual}'}.',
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
                labelText: 'Nova senha (mín. 12, com letras e números)',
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
    );
  }
}
