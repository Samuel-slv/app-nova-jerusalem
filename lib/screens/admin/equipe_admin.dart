import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../config.dart';
import '../../services/auth.dart';
import '../../services/db.dart';
import '../../theme.dart';
import '../../widgets/comum.dart';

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

/// O banco ainda não tem as funções desta tela?
bool _faltaInstalar(Object e) => '$e'.contains('PGRST202');

/// Passo único no Supabase: copia o comando certo e abre a página onde colar.
Future<void> _mostrarInstalacao(BuildContext context) async {
  final sql = await rootBundle.loadString('supabase/migracoes/005_login_por_usuario.sql');
  final projeto = Uri.parse(Config.supabaseUrl).host.split('.').first;
  if (!context.mounted) return;
  await showDialog(
    context: context,
    builder: (ctx) {
      var copiado = false;
      return StatefulBuilder(
        builder: (ctx, atualizar) => AlertDialog(
          title: const Text('Falta um passo no Supabase'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('Rode o comando mais novo para liberar esta opção. Faça no computador, se puder.'),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: sql));
                  atualizar(() => copiado = true);
                },
                icon: Icon(copiado ? Icons.check : Icons.copy),
                label: Text(copiado ? '1. Comando copiado' : '1. Copiar o comando'),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: copiado
                    ? () => abrirLink(ctx, 'https://supabase.com/dashboard/project/$projeto/sql/new')
                    : null,
                icon: const Icon(Icons.open_in_new),
                label: const Text('2. Abrir o Supabase'),
              ),
              const SizedBox(height: 14),
              const Text('3. Cole na área em branco (Ctrl+V).\n'
                  '4. Clique em Run. Se abrir um aviso, confirme.\n'
                  '5. Espere aparecer "Pronto! Login por usuário instalado."\n'
                  '6. Volte aqui e tente de novo.'),
            ]),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fechar'))],
        ),
      );
    },
  );
}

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
  ('ministerios', 'Ministérios', null),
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
  late Future<List<Map<String, dynamic>>> _futuro = Db.equipe();

  void _recarregar() => setState(() => _futuro = Db.equipe());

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
            SelectableText(v, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Cores.azul)),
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
                'administradores. Ela não pode excluir você.',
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

  /// Ações de cada pessoa. No dono, nenhuma; em outro principal, só o dono mexe.
  Widget? _acoes(Map<String, dynamic> p) {
    final usuario = p['usuario'];
    final principal = p['principal'] == true;
    if (principal && (usuario == null || !Auth.ehDono)) return null;
    Widget botao(IconData icone, String texto, VoidCallback onTap, [Color cor = Cores.azul]) => TextButton.icon(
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
        if (!principal) botao(Icons.checklist, 'Permissões', () => _mudarAbas(p)),
        if (usuario != null) botao(Icons.key, 'Trocar senha', () => _formulario(p)),
        botao(desligado ? Icons.power : Icons.power_settings_new, desligado ? 'Religar' : 'Desligar',
            () => _desligar(p), desligado ? const Color(0xFF15803D) : const Color(0xFF8A5A00)),
        if (usuario != null && Auth.ehDono && (principal || p['trocar_senha'] != true))
          botao(principal ? Icons.star : Icons.star_border, principal ? 'Tirar nível principal' : 'Dar nível principal',
              () => _nivel(p), const Color(0xFF8A6A00)),
        botao(Icons.delete_outline, 'Excluir', () => _remover(p), const Color(0xFFC62828)),
      ]),
    );
  }

  String _status(Map<String, dynamic> p) {
    if (_desligado(p)) {
      final fim = _fimDesligado(p);
      return fim == null ? 'Desligado até você religar' : 'Desligado até ${DateFormat("dd/MM/y 'às' HH:mm").format(fim)}';
    }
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
                    'o pastor autorizar.\nAlguém esqueceu a senha? Toque em Trocar senha.',
                    style: TextStyle(color: Colors.black54),
                  ),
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
                                  : (p['ativado'] == true && p['trocar_senha'] != true ? Cores.azul : Colors.grey),
                          child: Icon(
                              _desligado(p)
                                  ? Icons.power_settings_new
                                  : (p['principal'] == true ? Icons.star : Icons.person),
                              color: Colors.white),
                        ),
                        title: Text((p['nome'] ?? p['usuario'] ?? p['email']) as String),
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
