import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/auth.dart';
import '../../theme.dart';
import '../../widgets/comum.dart';

enum ModoMfa { verificar, cadastrar }

/// Verificação em 2 etapas (app autenticador: Google Authenticator, Microsoft Authenticator...).
/// • cadastrar: mostra o QR Code e confirma o primeiro código.
/// • verificar: pede o código de 6 números no login.
/// Fecha devolvendo true quando deu certo.
class MfaScreen extends StatefulWidget {
  final ModoMfa modo;

  /// A liderança exige: sem "Agora não"
  final bool obrigatorio;

  const MfaScreen({super.key, required this.modo, this.obrigatorio = false});

  @override
  State<MfaScreen> createState() => _MfaScreenState();
}

class _MfaScreenState extends State<MfaScreen> {
  final _codigo = TextEditingController();
  CadastroMfa? _cadastro;
  bool _carregando = false;
  String? _erro;

  bool get _cadastrar => widget.modo == ModoMfa.cadastrar;

  @override
  void initState() {
    super.initState();
    if (_cadastrar) _iniciarCadastro();
  }

  @override
  void dispose() {
    _codigo.dispose();
    super.dispose();
  }

  Future<void> _iniciarCadastro() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      final c = await Auth.iniciarCadastroMfa();
      if (!mounted) return;
      setState(() {
        _cadastro = c;
        _carregando = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _carregando = false;
        _erro = 'Não foi possível preparar o cadastro do autenticador. Verifique a internet e tente de novo.';
      });
    }
  }

  Future<void> _confirmar() async {
    if (_cadastrar && _cadastro == null) return;
    setState(() {
      _carregando = true;
      _erro = null;
    });
    final erro = _cadastrar
        ? await Auth.confirmarCadastroMfa(_cadastro!.fatorId, _codigo.text)
        : await Auth.verificarCodigoMfa(_codigo.text);
    if (!mounted) return;
    if (erro != null) {
      setState(() {
        _carregando = false;
        _erro = erro;
      });
      return;
    }
    if (_cadastrar) mostrarMsg(context, 'Verificação em 2 etapas ativada.');
    Navigator.pop(context, true);
  }

  String _segredoEmGrupos(String s) {
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && i % 4 == 0) b.write(' ');
      b.write(s[i]);
    }
    return b.toString();
  }

  Future<void> _abrirNoAutenticador(String uri) async {
    bool ok = false;
    try {
      ok = await launchUrl(Uri.parse(uri), mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok && mounted) {
      mostrarMsg(context, 'Não abriu. Copie a chave e cole no app autenticador ("Inserir chave").');
    }
  }

  Widget _campoCodigo() => TextField(
        controller: _codigo,
        keyboardType: TextInputType.number,
        autofillHints: const [AutofillHints.oneTimeCode],
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 26, letterSpacing: 8, fontWeight: FontWeight.w600),
        decoration: const InputDecoration(labelText: 'Código de 6 números', counterText: ''),
        autofocus: !_cadastrar,
        onSubmitted: (_) => _confirmar(),
      );

  List<Widget> _telaCadastro() {
    final c = _cadastro;
    return [
      const Icon(Icons.phonelink_lock, size: 56, color: Cores.azul),
      const SizedBox(height: 8),
      Text(
        widget.obrigatorio
            ? 'A liderança agora exige a verificação em 2 etapas. Leva 2 minutos:'
            : 'Proteja a sua conta: além da senha, o login vai pedir um código do seu celular.',
        textAlign: TextAlign.center,
        style: const TextStyle(color: Colors.black87),
      ),
      const SizedBox(height: 16),
      const Text('1. Instale um app autenticador no celular (Google Authenticator, Microsoft Authenticator '
          'ou outro).'),
      const SizedBox(height: 8),
      const Text('2. No app autenticador, toque em "+" e escaneie o QR Code abaixo. '
          'Se estiver neste mesmo celular, toque em "Abrir no app autenticador" ou copie a chave.'),
      const SizedBox(height: 12),
      if (c == null && _carregando) const Carregando(),
      if (c == null && !_carregando)
        Center(
          child: OutlinedButton.icon(
              onPressed: _iniciarCadastro, icon: const Icon(Icons.refresh), label: const Text('Tentar de novo')),
        ),
      if (c != null) ...[
        Center(
          child: Container(
            padding: const EdgeInsets.all(8),
            color: Colors.white,
            child: QrImageView(data: c.uri, size: 220, backgroundColor: Colors.white),
          ),
        ),
        const SizedBox(height: 8),
        const Text('Chave para digitar (se não der para escanear):',
            textAlign: TextAlign.center, style: TextStyle(color: Colors.black54, fontSize: 13)),
        SelectableText(_segredoEmGrupos(c.segredo),
            textAlign: TextAlign.center,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 15, fontWeight: FontWeight.w600)),
        Wrap(alignment: WrapAlignment.center, spacing: 8, children: [
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: c.segredo));
              mostrarMsg(context, 'Chave copiada.');
            },
            icon: const Icon(Icons.copy, size: 18),
            label: const Text('Copiar chave'),
          ),
          TextButton.icon(
            onPressed: () => _abrirNoAutenticador(c.uri),
            icon: const Icon(Icons.open_in_new, size: 18),
            label: const Text('Abrir no app autenticador'),
          ),
        ]),
        const SizedBox(height: 12),
        const Text('3. Digite o código de 6 números que aparece no app:'),
        const SizedBox(height: 8),
        _campoCodigo(),
      ],
    ];
  }

  List<Widget> _telaVerificar() => [
        const Icon(Icons.phonelink_lock, size: 56, color: Cores.azul),
        const SizedBox(height: 8),
        const Text(
          'Abra o app autenticador no seu celular e digite o código de 6 números de "Nova Jerusalém".',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.black87),
        ),
        const SizedBox(height: 16),
        _campoCodigo(),
        const SizedBox(height: 8),
        const Text(
          'Perdeu o celular? Fale com o administrador principal para liberar um novo cadastro.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.black54, fontSize: 13),
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final podeConfirmar = !_carregando && (!_cadastrar || _cadastro != null);
    return Scaffold(
      appBar: AppBar(title: Text(_cadastrar ? 'Verificação em 2 etapas' : 'Código do autenticador')),
      body: Centralizado(
        max: 480,
        child: ListView(padding: const EdgeInsets.all(24), children: [
          ...(_cadastrar ? _telaCadastro() : _telaVerificar()),
          if (_erro != null) ...[
            const SizedBox(height: 14),
            Text(_erro!, style: const TextStyle(color: Color(0xFFC62828))),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: podeConfirmar ? _confirmar : null,
            child: _carregando && (_cadastro != null || !_cadastrar)
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : Text(_cadastrar ? 'Ativar' : 'Confirmar'),
          ),
          const SizedBox(height: 8),
          if (!(_cadastrar && widget.obrigatorio))
            TextButton(
              onPressed: _carregando ? null : () => Navigator.pop(context, false),
              child: Text(_cadastrar ? 'Agora não' : 'Cancelar'),
            )
          else
            TextButton(
              onPressed: _carregando ? null : () => Navigator.pop(context, false),
              child: const Text('Sair'),
            ),
        ]),
      ),
    );
  }
}

/// "Minha segurança": verificação em 2 etapas e sair de todos os aparelhos.
/// (Aberta pela Área da Liderança.)
class SegurancaContaScreen extends StatefulWidget {
  const SegurancaContaScreen({super.key});
  @override
  State<SegurancaContaScreen> createState() => _SegurancaContaScreenState();
}

class _SegurancaContaScreenState extends State<SegurancaContaScreen> {
  late Future<MeuAcesso?> _futuro = Auth.meuAcesso();
  bool _ocupado = false;

  void _recarregar() => setState(() => _futuro = Auth.meuAcesso());

  Future<void> _cadastrar() async {
    final ok = await Navigator.push<bool>(
        context, MaterialPageRoute(builder: (_) => const MfaScreen(modo: ModoMfa.cadastrar)));
    if (ok == true) _recarregar();
  }

  Future<void> _sairDeTodos() async {
    if (!await confirmar(
        context,
        'Sair de todos os aparelhos? A sua conta será desconectada em todos os celulares e computadores, '
        'inclusive neste. Use se perdeu um aparelho ou acha que alguém usou a sua senha.',
        sim: 'Sair de todos')) {
      return;
    }
    setState(() => _ocupado = true);
    final erro = await Auth.sairDeTodosOsAparelhos();
    if (!mounted) return;
    setState(() => _ocupado = false);
    mostrarMsg(context, erro ?? 'Pronto: a sua conta foi desconectada de todos os aparelhos.');
    Navigator.popUntil(context, (r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Minha segurança')),
      body: FutureBuilder<MeuAcesso?>(
        future: _futuro,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Carregando();
          if (snap.hasError) {
            return ErroView(mensagem: 'Verifique a internet e tente de novo.', onTentar: _recarregar);
          }
          final a = snap.data;
          final temMfa = a?.temFatorMfa == true;
          return Centralizado(
            child: ListView(padding: const EdgeInsets.all(16), children: [
              Card(
                color: Colors.white,
                surfaceTintColor: Colors.white,
                child: ListTile(
                  leading: Icon(temMfa ? Icons.verified_user : Icons.gpp_maybe_outlined,
                      color: temMfa ? const Color(0xFF15803D) : const Color(0xFFB45309)),
                  title: const Text('Verificação em 2 etapas'),
                  subtitle: Text(temMfa
                      ? 'Ativa: o login pede o código do app autenticador.'
                      : 'Desligada: qualquer pessoa com a sua senha consegue entrar.'),
                  trailing: temMfa ? null : FilledButton(onPressed: _cadastrar, child: const Text('Ativar')),
                ),
              ),
              const SizedBox(height: 8),
              Card(
                color: Colors.white,
                surfaceTintColor: Colors.white,
                child: ListTile(
                  leading: const Icon(Icons.devices_other, color: Color(0xFFC62828)),
                  title: const Text('Sair de todos os aparelhos'),
                  subtitle: const Text('Desconecta a sua conta em todos os celulares e computadores.'),
                  onTap: _ocupado ? null : _sairDeTodos,
                ),
              ),
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                  'Por segurança, a Área da Liderança fecha sozinha depois de 30 minutos sem uso e ao fechar '
                  'a aba ou o app. Para trocar a senha, use "Esqueci minha senha" na tela de entrada: '
                  'ao salvar a senha nova, os outros aparelhos são desconectados.',
                  style: TextStyle(color: Colors.black54, fontSize: 13),
                ),
              ),
            ]),
          );
        },
      ),
    );
  }
}
