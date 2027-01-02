import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../config.dart';
import '../../services/auth.dart';
import '../../services/db.dart';
import '../../theme.dart';
import '../../widgets/comum.dart';
import '../../widgets/instalar_sql.dart';

/// Abre "Novos administradores". Só o administrador principal passa, confirmando a senha dele
/// (o banco confere as duas coisas). Para os outros, aparece o aviso.
Future<void> abrirNovosAdministradores(BuildContext context) async {
  if (!Auth.isPrincipal.value) {
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.lock_outline, color: Color(0xFFC62828), size: 36),
        title: const Text('Acesso não permitido'),
        content: const Text('Só o administrador principal pode adicionar administradores.'),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Entendi'))],
      ),
    );
    return;
  }
  final senha = await showDialog<String>(context: context, builder: (_) => const _PedirSenha());
  if (senha == null || !context.mounted) return;
  Navigator.push(context, MaterialPageRoute(builder: (_) => EquipeAdmin(minhaSenha: senha)));
}

bool _faltaInstalar(Object e) => faltaInstalar(e);
Future<void> _mostrarInstalacao(BuildContext context) =>
    mostrarInstalacao(context, '005_login_por_usuario.sql', 'Pronto! Login por usuário instalado.');

String _textoErro(Object e) {
  final m = '$e';
  if (m.contains('administrador incorreta')) return 'Senha incorreta.';
  if (m.contains('já existe')) return 'Já existe um administrador com esse nome. Acrescente outro sobrenome.';
  if (m.contains('nome inválido')) return 'Digite o nome da pessoa (3 letras ou mais).';
  if (m.contains('senha curta')) return 'A senha precisa ter de 8 a 72 caracteres.';
  if (m.contains('senha fraca')) {
    return 'Essa senha é fácil demais para ficar definitiva. Marque "Trocar a senha no próximo login" ou use outra.';
  }
  if (m.contains('só o dono')) return 'Só o dono do site pode fazer isso.';
  if (m.contains('criar a senha dela')) return 'A pessoa precisa entrar e criar a senha dela antes.';
  if (m.contains('só o administrador principal')) return 'Só o administrador principal pode fazer isso.';
  if (m.contains('PGRST202')) return 'Falta um passo no Supabase para liberar esta opção.';
  return 'Não foi possível concluir. Verifique a internet e tente de novo.';
}

/// Abas que o principal pode liberar: (área no banco, nome, o que inclui)
const _areas = [
  ('agenda', 'Agenda e programação', 'Agenda, eventos da semana, programações recorrentes e cores'),
  ('horarios', 'Horários dos cultos', null),
  ('pix', 'Ofertas (PIX)', null),
  ('ministerios', 'Ministérios e grupos', null),
  ('fotos', 'Fotos', 'Colocar e apagar fotos públicas'),
  ('aniversarios', 'Aniversariantes', null),
  ('igreja', 'Dados da igreja', null),
  ('pedidos', 'Pedidos de oração', 'Mostra nomes, telefones e pedidos privados'),
];

class _EscolherAbas extends StatelessWidget {
  final Set<String> marcadas;
  final VoidCallback aoMudar;
  const _EscolherAbas(this.marcadas, this.aoMudar);

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('O que esta pessoa pode mexer:', style: TextStyle(fontWeight: FontWeight.w700)),
        for (final (area, nome, detalhe) in _areas)
          CheckboxListTile(
            value: marcadas.contains(area),
            onChanged: (v) {
              v == true ? marcadas.add(area) : marcadas.remove(area);
              aoMudar();
            },
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(nome, style: const TextStyle(fontSize: 15)),
            subtitle: detalhe == null ? null : Text(detalhe),
          ),
      ]);
}

/// Muda as abas de quem já existe
class _FormAbas extends StatefulWidget {
  final String nome;
  final Set<String> marcadas;
  const _FormAbas(this.nome, this.marcadas);
  @override
  State<_FormAbas> createState() => _FormAbasState();
}

class _FormAbasState extends State<_FormAbas> {
  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.nome),
        content: SingleChildScrollView(child: _EscolherAbas(widget.marcadas, () => setState(() {}))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(context, widget.marcadas.toList()), child: const Text('Salvar')),
        ],
      );
}

class _PedirSenha extends StatefulWidget {
  const _PedirSenha();
  @override
  State<_PedirSenha> createState() => _PedirSenhaState();
}

class _PedirSenhaState extends State<_PedirSenha> {
  final _senha = TextEditingController();
  bool _carregando = false;
  String? _erro;

  @override
  void dispose() {
    _senha.dispose();
    super.dispose();
  }

  Future<void> _conferir() async {
    if (_carregando || _senha.text.isEmpty) return;
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      await Db.conferirPrincipal(_senha.text);
      if (mounted) Navigator.pop(context, _senha.text);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _carregando = false;
        _erro = _textoErro(e);
      });
      if (_faltaInstalar(e)) await _mostrarInstalacao(context);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Confirme a sua senha'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('É a mesma senha que você usa para entrar neste painel.'),
          const SizedBox(height: 14),
          TextField(
            controller: _senha,
            autofocus: true,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            autofillHints: const [AutofillHints.password],
            onSubmitted: (_) => _conferir(),
            decoration: InputDecoration(
                labelText: 'Sua senha', errorText: _erro, errorMaxLines: 3, prefixIcon: const Icon(Icons.lock_outline)),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          FilledButton(onPressed: _carregando ? null : _conferir, child: Text(_carregando ? 'Conferindo…' : 'Continuar')),
        ],
      );
}

/// Formulário de administrador: nome (só ao criar), senha e "Trocar a senha no próximo login".
class _FormAdministrador extends StatefulWidget {
  /// null = administrador novo; senão, só troca a senha desta pessoa
  final String? nome;

  /// Grava e devolve o nome de usuário; o erro aparece no próprio formulário, sem perder o que foi digitado
  final Future<String> Function(String nome, String senha, bool trocar, List<String> permissoes) gravar;
  const _FormAdministrador({this.nome, required this.gravar});
  @override
  State<_FormAdministrador> createState() => _FormAdministradorState();
}

class _FormAdministradorState extends State<_FormAdministrador> {
  final _nome = TextEditingController();
  final _senha = TextEditingController(text: '12345678');
  final _abas = <String>{};
  bool _trocar = true;
  bool _carregando = false;
  String? _erro;

  @override
  void dispose() {
    _nome.dispose();
    _senha.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    if (_carregando) return;
    if (widget.nome == null && Auth.normalizarUsuario(_nome.text).length < 3) {
      setState(() => _erro = 'Digite o nome da pessoa (3 letras ou mais).');
      return;
    }
    if (widget.nome == null && _abas.isEmpty) {
      setState(() => _erro = 'Marque pelo menos uma aba.');
      return;
    }
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      final usuario = await widget.gravar(_nome.text, _senha.text, _trocar, _abas.toList());
      if (mounted) Navigator.pop(context, (usuario: usuario, senha: _senha.text, trocar: _trocar));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _carregando = false;
        _erro = _textoErro(e);
      });
      if (_faltaInstalar(e)) await _mostrarInstalacao(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final usuario = Auth.normalizarUsuario(_nome.text);
    return AlertDialog(
      title: Text(widget.nome == null ? 'Novo administrador' : 'Nova senha para ${widget.nome}'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (widget.nome == null) ...[
            TextField(
              controller: _nome,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              autocorrect: false,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Nome',
                hintText: 'Ex.: Maria Souza',
                helperText: usuario.isEmpty ? 'A pessoa entra com esse nome' : 'Usuário: $usuario',
                prefixIcon: const Icon(Icons.person_outline),
              ),
            ),
            const SizedBox(height: 14),
          ],
          TextField(
            controller: _senha,
            autocorrect: false,
            enableSuggestions: false,
            onSubmitted: (_) => _salvar(),
            decoration: const InputDecoration(labelText: 'Senha', prefixIcon: Icon(Icons.lock_outline)),
          ),
          CheckboxListTile(
            value: _trocar,
            onChanged: (v) => setState(() => _trocar = v ?? true),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('Trocar a senha no próximo login'),
          ),
          if (widget.nome == null) ...[
            const Divider(),
            _EscolherAbas(_abas, () => setState(() {})),
          ],
          if (_erro != null) Text(_erro!, style: const TextStyle(color: Color(0xFFC62828))),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(onPressed: _carregando ? null : _salvar, child: Text(_carregando ? 'Salvando…' : 'Salvar')),
      ],
    );
  }
}

/// Administradores do site: criar, trocar a senha e remover (só o administrador principal).
class EquipeAdmin extends StatefulWidget {
  /// Senha do administrador principal, já conferida; o banco confere de novo em cada mudança
  final String minhaSenha;
  const EquipeAdmin({super.key, required this.minhaSenha});
  @override
  State<EquipeAdmin> createState() => _EquipeAdminState();
}

class _EquipeAdminState extends State<EquipeAdmin> {
  late Future<List<Map<String, dynamic>>> _futuro = _buscar();
  bool _souLider = false;
  bool _temLider = false; // o banco já tem o nível Líder (arquivo 008)?

  Future<List<Map<String, dynamic>>> _buscar() async {
    final l = await Db.equipe();
    _temLider = l.any((p) => p.containsKey('lider'));
    _souLider = l.any((p) => _souEu(p) && p['lider'] == true);
    // as contas do dono do site (principal que entra com e-mail) não aparecem
    return [for (final p in l) if (p['principal'] != true || p['usuario'] != null) p];
  }

  void _recarregar() => setState(() => _futuro = _buscar());

  bool _souEu(Map<String, dynamic> p) =>
      '${p['usuario'] ?? p['email']}'.toLowerCase() == (Auth.nomeAtual ?? '').toLowerCase();

  Future<void> _instalar008() =>
      mostrarInstalacao(context, '008_nivel_lider.sql', 'Pronto! Nível Líder instalado.');

  /// [p] null = administrador novo; senão, senha nova para esta pessoa
  Future<void> _formulario([Map<String, dynamic>? p]) async {
    final r = await showDialog<({String usuario, String senha, bool trocar})>(
      context: context,
      builder: (_) => _FormAdministrador(
        nome: p == null ? null : (p['nome'] ?? p['usuario']) as String,
        gravar: (nome, senha, trocar, abas) async {
          if (p == null) return Db.criarUsuario(nome, senha, trocar, abas, widget.minhaSenha);
          final usuario = p['usuario'] as String;
          await Db.trocarSenhaUsuario(usuario, senha, trocar, widget.minhaSenha);
          return usuario;
        },
      ),
    );
    if (r == null || !mounted) return;
    _recarregar();
    _mostrarAcesso(r.usuario, r.senha, r.trocar, p == null ? 'Administrador criado' : 'Senha trocada');
  }

  void _mostrarAcesso(String usuario, String senha, bool trocar, String titulo) {
    final texto = 'A paz do Senhor! Este é o seu acesso à Área da Liderança do site da '
        '${Config.nomeCongregacao}.\n\n'
        '1. Abra o site e toque no cadeado do topo\n'
        '2. Usuário: $usuario\n'
        '3. Senha: $senha'
        '${trocar ? '\n4. Crie a sua senha nova\n\nEntre hoje mesmo: essa senha vale por 48 horas.' : ''}';
    Widget linha(String r, String v) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(r, style: const TextStyle(color: Colors.black54, fontSize: 13)),
            SelectableText(v, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Cores.principal)),
          ]),
        );
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(titulo),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          linha('Usuário', usuario),
          linha('Senha', senha),
          if (trocar) const Text('Vale por 48 horas. Peça para a pessoa entrar logo e criar a senha dela.'),
        ]),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: texto));
              mostrarMsg(ctx, 'Mensagem copiada.');
            },
            child: const Text('Copiar mensagem'),
          ),
          FilledButton.icon(
            onPressed: () => abrirLink(ctx, linkCompartilharWhatsapp(texto)),
            icon: const Icon(Icons.chat),
            label: const Text('Enviar no WhatsApp'),
          ),
        ],
      ),
    );
  }

  Future<void> _remover(Map<String, dynamic> p) async {
    final nome = p['nome'] ?? p['usuario'] ?? p['email'];
    if (!await confirmar(context, 'Excluir o administrador $nome? Ele perde o acesso na hora.', sim: 'Excluir')) return;
    try {
      await Db.removerAdministrador((p['usuario'] ?? p['email']) as String, widget.minhaSenha);
      _recarregar();
    } catch (e) {
      await _falha(e);
    }
  }

  Future<void> _falha(Object e) async {
    if (!mounted) return;
    _faltaInstalar(e) ? await _mostrarInstalacao(context) : mostrarMsg(context, _textoErro(e));
  }

  /// Desliga por um tempo (sem excluir) ou religa antes do prazo
  Future<void> _desligar(Map<String, dynamic> p) async {
    final nome = p['nome'] ?? p['usuario'] ?? p['email'];
    int? dias = 0;
    if (_desligado(p)) {
      if (!await confirmar(context, 'Religar $nome agora? A senha continua a mesma.', sim: 'Religar')) return;
    } else {
      const ate = -1; // até religar
      final r = await showDialog<int>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: Text('Desligar $nome por quanto tempo?'),
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text('A pessoa não entra no painel nesse período. Nada é excluído.'),
            ),
            for (final (d, t) in const [
              (7, '7 dias'),
              (15, '15 dias'),
              (30, '30 dias'),
              (90, '90 dias'),
              (ate, 'Até eu religar'),
            ])
              SimpleDialogOption(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                onPressed: () => Navigator.pop(ctx, d),
                child: Text(t, style: const TextStyle(fontSize: 16)),
              ),
          ],
        ),
      );
      if (r == null) return;
      dias = r == ate ? null : r;
    }
    try {
      await Db.desligarAdministrador((p['usuario'] ?? p['email']) as String, dias, widget.minhaSenha);
      _recarregar();
    } catch (e) {
      await _falha(e);
    }
  }

  DateTime? _fimDesligado(Map<String, dynamic> p) => DateTime.tryParse('${p['desligado_ate']}')?.toLocal();

  bool _desligado(Map<String, dynamic> p) =>
      p['desligado_ate'] == 'infinity' || (_fimDesligado(p)?.isAfter(DateTime.now()) ?? false);

  Future<void> _mudarAbas(Map<String, dynamic> p) async {
    final r = await showDialog<List<String>>(
      context: context,
      builder: (_) => _FormAbas((p['nome'] ?? p['usuario'] ?? p['email']) as String, _abasDe(p).toSet()),
    );
    if (r == null) return;
    try {
      await Db.mudarPermissoes((p['usuario'] ?? p['email']) as String, r, widget.minhaSenha);
      _recarregar();
    } catch (e) {
      await _falha(e);
    }
  }

  List<String> _abasDe(Map<String, dynamic> p) => List<String>.from(p['permissoes'] as List? ?? const []);

  /// "Pode mexer em: ..." (vazio se o banco ainda não tem permissões)
  String _resumoAbas(Map<String, dynamic> p) {
    if (p['permissoes'] == null) return '';
    if (p['principal'] == true) return '\nPode mexer em tudo';
    final abas = _abasDe(p);
    final nomes = [for (final (area, nome, _) in _areas) if (abas.contains(area)) nome];
    return '\nPode mexer em: ${nomes.isEmpty ? 'nada' : nomes.join(', ')}';
  }

  Future<void> _nivel(Map<String, dynamic> p) async {
    final tirar = p['principal'] == true;
    final nome = p['nome'] ?? p['usuario'];
    if (!await confirmar(
        context,
        tirar
            ? 'Tirar o nível principal de $nome? A pessoa continua como administrador comum.'
            : 'Dar a $nome o nível principal? A pessoa vai poder mexer em tudo, ver os pedidos de oração, adicionar, trocar a senha e excluir os outros '
                'administradores comuns. Ela não pode excluir você.',
        sim: tirar ? 'Tirar' : 'Dar nível principal')) {
      return;
    }
    try {
      await Db.mudarNivel(p['usuario'] as String, !tirar, widget.minhaSenha);
      _recarregar();
    } catch (e) {
      await _falha(e);
    }
  }

  Future<void> _renomear(Map<String, dynamic> p) async {
    if (!_temLider) return _instalar008();
    final campo = TextEditingController(text: (p['nome'] ?? p['usuario'] ?? '') as String);
    final nome = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Renomear'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextField(
            controller: campo,
            autofocus: true,
            maxLength: 60,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nome', border: OutlineInputBorder()),
            onSubmitted: (v) => Navigator.pop(ctx, v),
          ),
          if (p['usuario'] != null) Text('Para entrar no painel, o usuário continua: ${p['usuario']}'),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, campo.text), child: const Text('Salvar')),
        ],
      ),
    );
    if (nome == null) return;
    try {
      await Db.renomearAdministrador((p['usuario'] ?? p['email']) as String, nome, widget.minhaSenha);
      _recarregar();
    } catch (e) {
      await _falha(e);
    }
  }

  Future<void> _lider(Map<String, dynamic> p) async {
    if (!_temLider) return _instalar008();
    final tirar = p['lider'] == true;
    final nome = p['nome'] ?? p['usuario'];
    if (!await confirmar(
        context,
        tirar
            ? 'Tirar o nível Líder de $nome? A pessoa vira administrador comum: confira as Permissões dela depois.'
            : 'Dar a $nome o nível Líder? A pessoa vai poder mexer em tudo, ver os pedidos de oração, criar e excluir '
                'administradores e dar ou tirar o nível principal. Ela não pode mexer na sua conta.',
        sim: tirar ? 'Tirar' : 'Dar nível Líder')) {
      return;
    }
    try {
      await Db.mudarLider(p['usuario'] as String, !tirar, widget.minhaSenha);
      _recarregar();
    } catch (e) {
      await _falha(e);
    }
  }

  /// Ações de cada pessoa (o banco confere de novo). Na própria conta, só Renomear; em um principal, só o
  /// dono e o líder mexem; em um líder, só o dono.
  Widget? _acoes(Map<String, dynamic> p) {
    final usuario = p['usuario'];
    final principal = p['principal'] == true;
    final lider = p['lider'] == true;
    final eu = _souEu(p);
    if (!eu && principal && !Auth.ehDono && (lider || !_souLider)) return null;
    final mudaNivel = usuario != null && (principal || p['trocar_senha'] != true);
    Widget botao(IconData icone, String texto, VoidCallback onTap, [Color cor = Cores.principal]) => TextButton.icon(
          style: TextButton.styleFrom(
            foregroundColor: cor,
            minimumSize: const Size(48, 44),
            padding: const EdgeInsets.symmetric(horizontal: 10),
          ),
          onPressed: onTap,
          icon: Icon(icone, size: 20),
          label: Text(texto),
        );
    final desligado = _desligado(p);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
      child: Wrap(children: [
        botao(Icons.edit_outlined, 'Renomear', () => _renomear(p)),
        if (!principal) botao(Icons.checklist, 'Permissões', () => _mudarAbas(p)),
        if (!eu && usuario != null) botao(Icons.key, 'Trocar senha', () => _formulario(p)),
        if (!eu)
          botao(desligado ? Icons.power : Icons.power_settings_new, desligado ? 'Religar' : 'Desligar',
              () => _desligar(p), desligado ? const Color(0xFF15803D) : const Color(0xFF8A5A00)),
        if (mudaNivel && Auth.ehDono)
          botao(lider ? Icons.workspace_premium : Icons.workspace_premium_outlined,
              lider ? 'Tirar nível Líder' : 'Dar nível Líder', () => _lider(p), const Color(0xFF8A6A00)),
        if (!eu && mudaNivel && !lider && (Auth.ehDono || _souLider))
          botao(principal ? Icons.star : Icons.star_border, principal ? 'Tirar nível principal' : 'Dar nível principal',
              () => _nivel(p), const Color(0xFF8A6A00)),
        if (!eu) botao(Icons.delete_outline, 'Excluir', () => _remover(p), const Color(0xFFC62828)),
      ]),
    );
  }

  String _status(Map<String, dynamic> p) {
    if (_desligado(p)) {
      final fim = _fimDesligado(p);
      return fim == null ? 'Desligado até você religar' : 'Desligado até ${DateFormat("dd/MM/y 'às' HH:mm").format(fim)}';
    }
    if (p['lider'] == true && p['trocar_senha'] != true) return 'Líder';
    if (p['principal'] == true && p['trocar_senha'] != true) return 'Administrador principal';
    if (p['ativado'] != true) return 'Convite antigo, sem acesso';
    if (p['trocar_senha'] != true) return 'Acesso ativo';
    final exp = DateTime.tryParse('${p['senha_expira']}')?.toLocal();
    if (exp == null || exp.isBefore(DateTime.now())) return 'Senha vencida: toque em Trocar senha';
    return 'Ainda não criou a senha (até ${DateFormat("dd/MM 'às' HH:mm").format(exp)})';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Administradores')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _formulario,
        icon: const Icon(Icons.person_add),
        label: const Text('Novo administrador'),
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _futuro,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Carregando();
          if (snap.hasError) return ErroView(mensagem: '${snap.error}', onTentar: _recarregar);
          return Centralizado(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 90),
              children: [
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Cada pessoa só vê as abas marcadas em Permissões. Os pedidos de oração são privados: marque só quem '
                    'o pastor autorizar.\nAlguém esqueceu a senha? Toque em Trocar senha.\n'
                    'As contas do dono do site não aparecem nesta lista.',
                    style: TextStyle(color: Colors.black54),
                  ),
                ),
                if (snap.data!.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('Nenhum administrador ainda. Toque em Novo administrador.', textAlign: TextAlign.center),
                  ),
                for (final p in snap.data!)
                  Card(
                    margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    color: Colors.white,
                    surfaceTintColor: Colors.white,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      ListTile(
                        leading: CircleAvatar(
                          backgroundColor: _desligado(p)
                              ? Colors.grey
                              : p['principal'] == true
                                  ? Cores.dourado
                                  : (p['ativado'] == true && p['trocar_senha'] != true ? Cores.principal : Colors.grey),
                          child: Icon(
                              _desligado(p)
                                  ? Icons.power_settings_new
                                  : p['lider'] == true
                                      ? Icons.workspace_premium
                                      : (p['principal'] == true ? Icons.star : Icons.person),
                              color: Colors.white),
                        ),
                        title: Text('${p['nome'] ?? p['usuario'] ?? p['email']}${_souEu(p) ? ' (você)' : ''}'),
                        subtitle: Text('${p['usuario'] ?? p['email']}\n${_status(p)}${_resumoAbas(p)}'),
                        isThreeLine: true,
                      ),
                      if (_acoes(p) case final Widget acoes) acoes,
                    ]),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
