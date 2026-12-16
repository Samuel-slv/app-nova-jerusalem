import 'package:flutter/material.dart';

import '../../services/auth.dart';
import '../../theme.dart';
import '../../widgets/comum.dart';
import 'admin_screen.dart';
import 'mfa_screen.dart';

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
  final _focoSenha = FocusNode();
  final _focoSenha2 = FocusNode();
  final _focoCodigo = FocusNode();
  bool _primeiroAcesso = false;
  bool _carregando = false;
  bool _verSenha = false;
  String? _erro;

  @override
  void initState() {
    super.initState();
    // Já está logado (ex.: falta o código do autenticador, ou veio da tela de senha nova): continua
    if (Auth.logado) WidgetsBinding.instance.addPostFrameCallback((_) => _aposLogin());
  }

  @override
  void dispose() {
    _email.dispose();
    _senha.dispose();
    _senha2.dispose();
    _codigo.dispose();
    _focoSenha.dispose();
    _focoSenha2.dispose();
    _focoCodigo.dispose();
    super.dispose();
  }

  Future<void> _continuar() async {
    final email = _email.text.trim();
    final senha = _senha.text;
    if (!email.contains('@')) {
      setState(() => _erro = 'Digite um e-mail válido.');
      return;
    }
    if (senha.isEmpty) {
      setState(() => _erro = 'Digite a senha.');
      return;
    }
    if (_primeiroAcesso) {
      final regra = Auth.validarSenhaNova(senha);
      if (regra != null) {
        setState(() => _erro = regra);
        return;
      }
      if (senha != _senha2.text) {
        setState(() => _erro = 'As duas senhas não são iguais.');
        return;
      }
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
    await _aposLogin();
  }

  void _falhou(String msg) {
    if (!mounted) return;
    setState(() {
      _carregando = false;
      _erro = msg;
    });
  }

  /// Depois da senha: código do autenticador / cadastro do autenticador / painel
  Future<void> _aposLogin() async {
    if (!mounted) return;
    setState(() {
      _carregando = true;
      _erro = null;
    });
    final passo = await Auth.proximoPasso();
    if (!mounted) return;

    if (passo == PassoAcesso.painel) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const AdminScreen()));
      return;
    }
    if (passo == PassoAcesso.codigoMfa) {
      final ok = await Navigator.push<bool>(
          context, MaterialPageRoute(builder: (_) => const MfaScreen(modo: ModoMfa.verificar)));
      if (!mounted) return;
      if (ok == true) return _aposLogin();
      await Auth.sair();
      _falhou('Para entrar, digite o código do app autenticador.');
      return;
    }
    if (passo == PassoAcesso.cadastrarMfa || passo == PassoAcesso.oferecerMfa) {
      final obrigatorio = passo == PassoAcesso.cadastrarMfa;
      final ok = await Navigator.push<bool>(context,
          MaterialPageRoute(builder: (_) => MfaScreen(modo: ModoMfa.cadastrar, obrigatorio: obrigatorio)));
      if (!mounted) return;
      if (ok == true) return _aposLogin();
      if (!obrigatorio && Auth.isAdmin.value) {
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const AdminScreen()));
        return;
      }
      await Auth.sair();
      _falhou('A liderança exige a verificação em 2 etapas. Entre de novo e cadastre o app autenticador.');
      return;
    }
    await Auth.sair();
    _falhou(passo == PassoAcesso.erro
        ? 'Não foi possível conferir o seu acesso. Verifique a internet e tente de novo.'
        : 'Acesso não liberado. Se você recebeu um código de convite, use "Primeiro acesso".');
  }

  Future<void> _esqueci() async {
    final email = _email.text.trim();
    if (!email.contains('@')) {
      setState(() => _erro = 'Digite o seu e-mail acima e toque de novo em "Esqueci minha senha".');
      return;
    }
    setState(() {
      _carregando = true;
      _erro = null;
    });
    final erro = await Auth.enviarRedefinicao(email);
    if (!mounted) return;
    setState(() => _carregando = false);
    if (erro != null) {
      setState(() => _erro = erro);
      return;
    }
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.mark_email_read_outlined, color: Cores.azul, size: 36),
        title: const Text('Confira o seu e-mail'),
        content: Text(
          'Se $email tiver acesso à Área da Liderança, enviamos um link para criar uma senha nova.\n\n'
          'Abra o e-mail neste mesmo aparelho e toque em "Criar nova senha". '
          'O link vale por 1 hora. Se não chegar, confira a caixa de spam.',
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Entendi'))],
      ),
    );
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
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.admin_panel_settings, size: 64, color: Cores.azul),
            const SizedBox(height: 8),
            Text(
              _primeiroAcesso
                  ? 'Primeiro acesso: crie sua senha e digite o código de convite que o administrador principal enviou.'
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
              autofillHints: const [AutofillHints.email, AutofillHints.username],
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => _focoSenha.requestFocus(),
              decoration: const InputDecoration(labelText: 'E-mail', prefixIcon: Icon(Icons.email_outlined)),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _senha,
              focusNode: _focoSenha,
              obscureText: !_verSenha,
              autocorrect: false,
              enableSuggestions: false,
              keyboardType: TextInputType.visiblePassword,
              autofillHints: [_primeiroAcesso ? AutofillHints.newPassword : AutofillHints.password],
              textInputAction: _primeiroAcesso ? TextInputAction.next : TextInputAction.done,
              decoration: InputDecoration(
                labelText: _primeiroAcesso ? 'Crie uma senha (mín. 12, com letras e números)' : 'Senha',
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  tooltip: _verSenha ? 'Esconder senha' : 'Mostrar senha',
                  icon: Icon(_verSenha ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => setState(() => _verSenha = !_verSenha),
                ),
              ),
              onSubmitted: (_) {
                if (_primeiroAcesso) {
                  _focoSenha2.requestFocus();
                } else {
                  _continuar();
                }
              },
            ),
            if (_primeiroAcesso) ...[
              const SizedBox(height: 14),
              TextField(
                controller: _senha2,
                focusNode: _focoSenha2,
                obscureText: !_verSenha,
                autocorrect: false,
                enableSuggestions: false,
                keyboardType: TextInputType.visiblePassword,
                autofillHints: const [AutofillHints.newPassword],
                textInputAction: TextInputAction.next,
                onSubmitted: (_) => _focoCodigo.requestFocus(),
                decoration: const InputDecoration(labelText: 'Repita a senha', prefixIcon: Icon(Icons.lock_outline)),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _codigo,
                focusNode: _focoCodigo,
                textInputAction: TextInputAction.done,
                textCapitalization: TextCapitalization.characters,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'Código de convite',
                  hintText: 'XXXX-XXXX-XXXX',
                  helperText: 'Primeiro administrador do app: deixe em branco (o acesso é liberado pelo banco).',
                  helperMaxLines: 2,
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
            if (!_primeiroAcesso) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: _carregando ? null : _esqueci,
                icon: const Icon(Icons.lock_reset),
                label: const Text('Esqueci minha senha'),
              ),
            ],
          ],
          ),
          ),
        ),
      ),
    );
  }
}
