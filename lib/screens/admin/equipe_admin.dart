import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../config.dart';
import '../../services/auth.dart';
import '../../services/db.dart';
import '../../theme.dart';
import '../../widgets/comum.dart';

/// Lista de acesso: só estes e-mails, depois de ativados com o código de convite,
/// entram na Área da Liderança. Só o administrador principal abre esta tela
/// (o banco também bloqueia convites e remoções de quem não é principal).
class EquipeAdmin extends StatefulWidget {
  const EquipeAdmin({super.key});
  @override
  State<EquipeAdmin> createState() => _EquipeAdminState();
}

class _EquipeAdminState extends State<EquipeAdmin> {
  late Future<List<Map<String, dynamic>>> _futuro = Db.equipe();
  bool _salvandoMfa = false;

  void _recarregar() => setState(() => _futuro = Db.equipe());

  static bool _sim(Object? v) => v == true;

  Future<void> _adicionar() async {
    final r = await formularioDialog(
      context,
      titulo: 'Dar acesso a alguém',
      campos: const [
        Campo('nome', 'Nome', dica: 'Ex.: Pr. João, Irmã Maria'),
        Campo('email', 'E-mail da pessoa', obrigatorio: true),
      ],
    );
    if (r == null) return;
    final email = (r['email'] ?? '').toString().trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      if (mounted) mostrarMsg(context, 'E-mail inválido.');
      return;
    }
    await _gerar(email, r['nome'] as String?);
  }

  Future<void> _gerar(String email, String? nome) async {
    try {
      final codigo = await Db.gerarConvite(email, nome);
      _recarregar();
      if (!mounted) return;
      final texto = 'A paz do Senhor! Você recebeu acesso à Área da Liderança do app da '
          '${Config.nomeCongregacao}.\n\n'
          '1. Abra o app e toque no cadeado do topo\n'
          '2. Escolha "Primeiro acesso"\n'
          '3. E-mail: $email\n'
          '4. Crie uma senha (mínimo 12 caracteres, com letras e números) e digite o código: $codigo\n\n'
          'O código vale por 7 dias. Não compartilhe com ninguém.';
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Código de convite'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Envie este código só para $email:'),
            const SizedBox(height: 12),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: SelectableText(codigo,
                  style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold, letterSpacing: 2, color: Cores.azul)),
            ),
            const SizedBox(height: 8),
            const Text('Vale por 7 dias. Depois de 5 tentativas erradas ele é bloqueado.',
                textAlign: TextAlign.center, style: TextStyle(color: Colors.black54, fontSize: 13)),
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
    } catch (e) {
      if (!mounted) return;
      final m = '$e';
      mostrarMsg(
          context,
          m.contains('já tem acesso')
              ? 'Esta pessoa já tem acesso ativo.'
              : m.contains('inválido')
                  ? 'E-mail inválido.'
                  : 'Não foi possível gerar o código. Verifique a internet e tente de novo.');
    }
  }

  Future<void> _remover(String email) async {
    if (email.toLowerCase() == (Auth.emailAtual ?? '').toLowerCase()) {
      mostrarMsg(context, 'Para sair da lista, use "Excluir minha conta" na Área da Liderança.');
      return;
    }
    if (!await confirmar(context, 'Remover o acesso de $email?', sim: 'Remover')) return;
    try {
      await Db.removerDaEquipe(email);
      _recarregar();
    } catch (e) {
      if (!mounted) return;
      final m = '$e';
      mostrarMsg(
          context,
          m.contains('dono')
              ? 'O dono do sistema não pode ser removido pelo app.'
              : m.contains('último administrador principal')
                  ? 'Esta pessoa é a única administradora principal. Torne outra pessoa principal antes.'
                  : m.contains('último')
                      ? 'Não é possível remover o último administrador ativo.'
                      : 'Não foi possível remover. Verifique a internet e tente de novo.');
    }
  }

  Future<void> _principal(Map<String, dynamic> p) async {
    final email = p['email'] as String;
    final ehPrincipal = p['principal'] == true;
    final eu = email.toLowerCase() == (Auth.emailAtual ?? '').toLowerCase();
    final pergunta = ehPrincipal
        ? (eu
            ? 'Deixar de ser administrador principal? Você continua na liderança, mas não poderá mais '
                'mexer na Lista de acesso.'
            : 'Tirar $email de administrador principal? A pessoa continua na liderança.')
        : 'Tornar $email administrador principal? A pessoa poderá dar e remover acessos, '
            'inclusive o seu.';
    if (!await confirmar(context, pergunta, sim: ehPrincipal ? 'Tirar' : 'Tornar principal')) return;
    try {
      await Db.definirPrincipal(email, !ehPrincipal);
      if (eu) {
        await Auth.verificar();
        if (mounted) Navigator.pop(context);
        return;
      }
      _recarregar();
    } catch (e) {
      if (!mounted) return;
      final m = '$e';
      mostrarMsg(
          context,
          m.contains('dono')
              ? 'O dono do sistema é sempre administrador principal.'
              : m.contains('último administrador principal')
                  ? 'Precisa existir pelo menos um administrador principal. Torne outra pessoa principal antes.'
                  : m.contains('ativar o acesso')
                      ? 'A pessoa precisa ativar o acesso (com o código de convite) antes de virar principal.'
                      : 'Não foi possível alterar. Verifique a internet e tente de novo.');
    }
  }

  /// Liga/desliga "exigir verificação em 2 etapas" para toda a liderança
  Future<void> _exigirMfa(bool exigir, List<Map<String, dynamic>> lista) async {
    final semMfa = lista.where((p) => _sim(p['ativado']) && !_sim(p['tem_mfa'])).length;
    final pergunta = exigir
        ? 'Exigir a verificação em 2 etapas de toda a liderança?\n\n'
            '${semMfa == 0 ? 'Todos já cadastraram o app autenticador.' : '$semMfa pessoa(s) ainda não cadastraram: no próximo login o app vai pedir o cadastro antes de liberar o painel.'}'
        : 'Deixar de exigir a verificação em 2 etapas? Quem não cadastrou o app autenticador volta a entrar só com a senha.';
    if (!await confirmar(context, pergunta, sim: exigir ? 'Exigir' : 'Deixar de exigir')) return;
    setState(() => _salvandoMfa = true);
    final erro = await Auth.definirExigirMfa(exigir);
    if (!mounted) return;
    setState(() => _salvandoMfa = false);
    mostrarMsg(context, erro ?? (exigir ? 'Verificação em 2 etapas agora é obrigatória.' : 'Verificação em 2 etapas agora é opcional.'));
    _recarregar();
  }

  Widget _cartaoMfa(List<Map<String, dynamic>> lista) {
    final a = Auth.acesso;
    final exigindo = a?.precisaMfa == true;
    final podeMudar = a != null && a.principal && a.aal2 && !_salvandoMfa;
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      color: Colors.white,
      surfaceTintColor: Colors.white,
      child: Column(children: [
        SwitchListTile(
          value: exigindo,
          onChanged: podeMudar ? (v) => _exigirMfa(v, lista) : null,
          secondary: const Icon(Icons.phonelink_lock, color: Cores.azul),
          title: const Text('Exigir verificação em 2 etapas'),
          subtitle: Text(exigindo
              ? 'Ninguém da liderança entra só com a senha.'
              : 'Ligue depois que todos cadastrarem o app autenticador ("Minha segurança").'),
        ),
        if (a != null && !a.aal2)
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Text(
              'Para mudar esta opção, ative a verificação em 2 etapas na sua conta e entre de novo com o código.',
              style: TextStyle(color: Color(0xFFB45309), fontSize: 13),
            ),
          ),
      ]),
    );
  }

  String _status(Map<String, dynamic> p) {
    if (p['ativado'] == true) {
      if (_sim(p['dono'])) return 'Dono do sistema · administrador principal';
      return p['principal'] == true ? 'Administrador principal' : 'Acesso ativo';
    }
    if (_sim(p['convite_bloqueado'])) return 'Convite bloqueado (5 códigos errados) — gere um novo código';
    if (p['convite_expira'] == null) return 'Sem acesso — gere um código de convite';
    final exp = p['convite_expira'] == null ? null : DateTime.parse(p['convite_expira'] as String).toLocal();
    if (exp == null || exp.isBefore(DateTime.now())) return 'Convite vencido — gere um novo código';
    return 'Convite pendente até ${DateFormat('dd/MM').format(exp)}';
  }

  Widget _etiqueta(String texto, IconData icone, Color cor) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: cor.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icone, size: 14, color: cor),
          const SizedBox(width: 4),
          Text(texto, style: TextStyle(fontSize: 12, color: cor)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Lista de acesso')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _adicionar,
        icon: const Icon(Icons.person_add),
        label: const Text('Adicionar'),
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _futuro,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Carregando();
          if (snap.hasError) {
            return ErroView(mensagem: 'Verifique a internet e tente de novo.', onTentar: _recarregar);
          }
          final l = snap.data!;
          return Centralizado(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 90),
              children: [
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Só as pessoas desta lista, depois de ativar o acesso com o código de convite, entram na '
                    'Área da Liderança e veem pedidos privados e telefones. Dê acesso apenas a quem cuida dos pedidos.\n\n'
                    'Só o administrador principal (estrela dourada) vê esta lista, dá e remove acessos. '
                    'Toque na estrela para tornar alguém principal ou tirar. O dono do sistema não pode ser '
                    'removido nem rebaixado pelo app.',
                    style: TextStyle(color: Colors.black54),
                  ),
                ),
                _cartaoMfa(l),
                for (final p in l)
                  Card(
                    margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    color: Colors.white,
                    surfaceTintColor: Colors.white,
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: p['principal'] == true
                            ? Cores.dourado
                            : (p['ativado'] == true ? Cores.azul : Colors.grey),
                        child: Icon(p['principal'] == true ? Icons.star : Icons.person, color: Colors.white),
                      ),
                      title: Text((p['nome'] ?? p['email']) as String),
                      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${p['email']}\n${_status(p)}'),
                        const SizedBox(height: 4),
                        Wrap(spacing: 6, runSpacing: 4, children: [
                          if (_sim(p['dono'])) _etiqueta('Dono', Icons.workspace_premium, const Color(0xFF8A6A00)),
                          if (_sim(p['tem_conta']))
                            _etiqueta('Conta criada', Icons.account_circle_outlined, Cores.azul)
                          else
                            _etiqueta('Ainda sem conta', Icons.no_accounts_outlined, Colors.black54),
                          if (_sim(p['tem_mfa']))
                            _etiqueta('Verificação em 2 etapas ativa', Icons.verified_user, const Color(0xFF15803D))
                          else if (_sim(p['ativado']))
                            _etiqueta('Sem verificação em 2 etapas', Icons.gpp_maybe_outlined, const Color(0xFFB45309)),
                        ]),
                        if (!_sim(p['ativado']) && _sim(p['tem_conta']))
                          const Padding(
                            padding: EdgeInsets.only(top: 4),
                            child: Text(
                              'Já existe uma conta com este e-mail. Se não foi a própria pessoa que criou, peça a ela '
                              'para usar "Esqueci minha senha" antes de digitar o código.',
                              style: TextStyle(color: Color(0xFFB45309), fontSize: 12),
                            ),
                          ),
                      ]),
                      isThreeLine: true,
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        if (p['ativado'] == true && !_sim(p['dono']))
                          IconButton(
                            tooltip: p['principal'] == true
                                ? 'Tirar de administrador principal'
                                : 'Tornar administrador principal',
                            icon: Icon(p['principal'] == true ? Icons.star : Icons.star_border,
                                color: const Color(0xFF8A6A00)),
                            onPressed: () => _principal(p),
                          ),
                        if (p['ativado'] != true)
                          IconButton(
                            tooltip: 'Gerar novo código de convite',
                            icon: const Icon(Icons.vpn_key_outlined),
                            onPressed: () => _gerar(p['email'] as String, p['nome'] as String?),
                          ),
                        if (!_sim(p['dono']))
                          IconButton(
                            tooltip: 'Remover acesso',
                            icon: const Icon(Icons.person_remove_outlined, color: Color(0xFFC62828)),
                            onPressed: () => _remover(p['email'] as String),
                          ),
                      ]),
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
