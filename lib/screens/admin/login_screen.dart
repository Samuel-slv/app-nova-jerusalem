import 'package:flutter/material.dart';

import '../../services/auth.dart';
import '../../theme.dart';
import '../../widgets/comum.dart';
import 'admin_screen.dart';

/// Entrada da Área da Liderança.
/// "Entrar": quem já tem senha.  "Primeiro acesso": quem foi incluído na lista e ainda não criou senha.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _senha = TextEditingController();
  final _senha2 = TextEditingController();
  final _codigo = TextEditingController();
  bool _primeiroAcesso = false;
  bool _carregando = false;
  bool _verSenha = false;
  String? _erro;

  @override
  void dispose() {
    _email.dispose();
    _senha.dispose();
    _senha2.dispose();
    _codigo.dispose();
    super.dispose();
  }

  Future<void> _continuar() async {
    final email = _email.text.trim();
    final senha = _senha.text;
    if (!email.contains('@')) {
      setState(() => _erro = 'Digite um e-mail válido.');
      return;
    }
    if (_primeiroAcesso && senha.length < 8) {
      setState(() => _erro = 'A senha precisa ter pelo menos 8 caracteres.');
      return;
    }
    if (senha.isEmpty) {
      setState(() => _erro = 'Digite a senha.');
      return;
    }
    if (_primeiroAcesso && senha != _senha2.text) {
      setState(() => _erro = 'As duas senhas não são iguais.');
      return;
    }
    setState(() {
      _carregando = true;
      _erro = null;
    });
    final erro = _primeiroAcesso ? await Auth.primeiroAcesso(email, senha, _codigo.text) : await Auth.entrar(email, senha);
    if (!mounted) return;
    if (erro != null) {
      setState(() {
        _carregando = false;
        _erro = erro;
      });
      return;
    }
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const AdminScreen()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Área da Liderança')),
      body: Centralizado(
        max: 440,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const Icon(Icons.admin_panel_settings, size: 64, color: Cores.azul),
            const SizedBox(height: 8),
            Text(
              _primeiroAcesso
                  ? 'Primeiro acesso: crie sua senha e digite o código de convite que o pastor enviou.'
                  : 'Acesso restrito ao pastor e à liderança.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.black54),
            ),
            const SizedBox(height: 16),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Entrar'), icon: Icon(Icons.login)),
                ButtonSegment(value: true, label: Text('Primeiro acesso'), icon: Icon(Icons.person_add_alt)),
              ],
              selected: {_primeiroAcesso},
              onSelectionChanged: (s) => setState(() {
                _primeiroAcesso = s.first;
                _erro = null;
              }),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'E-mail', prefixIcon: Icon(Icons.email_outlined)),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _senha,
              obscureText: !_verSenha,
              decoration: InputDecoration(
                labelText: _primeiroAcesso ? 'Crie uma senha (mín. 8 caracteres)' : 'Senha',
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  tooltip: _verSenha ? 'Esconder senha' : 'Mostrar senha',
                  icon: Icon(_verSenha ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => setState(() => _verSenha = !_verSenha),
                ),
              ),
              onSubmitted: (_) => _primeiroAcesso ? null : _continuar(),
            ),
            if (_primeiroAcesso) ...[
              const SizedBox(height: 14),
              TextField(
                controller: _senha2,
                obscureText: !_verSenha,
                decoration: const InputDecoration(labelText: 'Repita a senha', prefixIcon: Icon(Icons.lock_outline)),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _codigo,
                textCapitalization: TextCapitalization.characters,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'Código de convite',
                  helperText: 'O primeiro administrador pode deixar em branco.',
                  prefixIcon: Icon(Icons.vpn_key_outlined),
                ),
                onSubmitted: (_) => _continuar(),
              ),
            ],
            if (_erro != null) ...[
              const SizedBox(height: 14),
              Text(_erro!, style: const TextStyle(color: Color(0xFFC62828))),
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _carregando ? null : _continuar,
              child: _carregando
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(_primeiroAcesso ? 'Criar senha e entrar' : 'Entrar'),
            ),
            const SizedBox(height: 16),
            const Text(
              'Esqueceu a senha? Peça ao responsável pelo app para redefinir no Supabase.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.black54, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}
