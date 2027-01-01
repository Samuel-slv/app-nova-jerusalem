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
  if (m.contains('PGRST202')) return 'Falta instalar o login por usuário no banco (005_login_por_usuario.sql).';
  return 'Não foi possível concluir. Verifique a internet e tente de novo.';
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
  final Future<String> Function(String nome, String senha, bool trocar) gravar;
  const _FormAdministrador({this.nome, required this.gravar});
  @override
  State<_FormAdministrador> createState() => _FormAdministradorState();
}

class _FormAdministradorState extends State<_FormAdministrador> {
  final _nome = TextEditingController();
  final _senha = TextEditingController(text: '12345678');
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
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      final usuario = await widget.gravar(_nome.text, _senha.text, _trocar);
      if (mounted) Navigator.pop(context, (usuario: usuario, senha: _senha.text, trocar: _trocar));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _carregando = false;
        _erro = _textoErro(e);
      });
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
        gravar: (nome, senha, trocar) async {
          if (p == null) return Db.criarUsuario(nome, senha, trocar, widget.minhaSenha);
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
      if (mounted) mostrarMsg(context, _textoErro(e));
    }
  }

  Future<void> _nivel(Map<String, dynamic> p) async {
    final tirar = p['principal'] == true;
    final nome = p['nome'] ?? p['usuario'];
    if (!await confirmar(
        context,
        tirar
            ? 'Tirar o nível principal de $nome? A pessoa continua como administrador comum.'
            : 'Dar a $nome o nível principal? A pessoa vai poder adicionar, trocar a senha e excluir os outros '
                'administradores. Ela não pode excluir você.',
        sim: tirar ? 'Tirar' : 'Dar nível principal')) {
      return;
    }
    try {
      await Db.mudarNivel(p['usuario'] as String, !tirar, widget.minhaSenha);
      _recarregar();
    } catch (e) {
      if (mounted) mostrarMsg(context, _textoErro(e));
    }
  }

  /// Ações de cada pessoa. No dono, nenhuma; em outro principal, só o dono mexe.
  Widget? _acoes(Map<String, dynamic> p) {
    final usuario = p['usuario'];
    final principal = p['principal'] == true;
    if (principal && (usuario == null || !Auth.ehDono)) return null;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      if (usuario != null && Auth.ehDono && (principal || p['trocar_senha'] != true))
        IconButton(
          tooltip: principal ? 'Tirar o nível principal' : 'Dar o nível principal',
          icon: Icon(principal ? Icons.star : Icons.star_border, color: const Color(0xFF8A6A00)),
          onPressed: () => _nivel(p),
        ),
      if (usuario != null)
        IconButton(tooltip: 'Trocar a senha', icon: const Icon(Icons.key), onPressed: () => _formulario(p)),
      IconButton(
        tooltip: 'Excluir administrador',
        icon: const Icon(Icons.delete_outline, color: Color(0xFFC62828)),
        onPressed: () => _remover(p),
      ),
    ]);
  }

  String _status(Map<String, dynamic> p) {
    if (p['principal'] == true && p['trocar_senha'] != true) return 'Administrador principal';
    if (p['ativado'] != true) return 'Convite antigo, sem acesso';
    if (p['trocar_senha'] != true) return 'Acesso ativo';
    final exp = DateTime.tryParse('${p['senha_expira']}')?.toLocal();
    if (exp == null || exp.isBefore(DateTime.now())) return 'Senha vencida: toque na chave para criar outra';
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
                    'Estas pessoas entram na Área da Liderança e veem pedidos de oração privados e telefones. '
                    'Alguém esqueceu a senha? Toque na chave.',
                    style: TextStyle(color: Colors.black54),
                  ),
                ),
                for (final p in snap.data!)
                  Card(
                    margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    color: Colors.white,
                    surfaceTintColor: Colors.white,
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: p['principal'] == true
                            ? Cores.dourado
                            : (p['ativado'] == true && p['trocar_senha'] != true ? Cores.azul : Colors.grey),
                        child: Icon(p['principal'] == true ? Icons.star : Icons.person, color: Colors.white),
                      ),
                      title: Text((p['nome'] ?? p['usuario'] ?? p['email']) as String),
                      subtitle: Text('${p['usuario'] ?? p['email']}\n${_status(p)}'),
                      isThreeLine: true,
                      trailing: _acoes(p),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
