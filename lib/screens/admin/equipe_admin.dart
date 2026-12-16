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

  void _recarregar() => setState(() => _futuro = Db.equipe());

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
          '4. Crie uma senha e digite o código: $codigo\n\n'
          'O código vale por 7 dias. Não compartilhe com ninguém.';
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Código de convite'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Envie este código só para $email:'),
            const SizedBox(height: 12),
            SelectableText(codigo,
                style: const TextStyle(fontSize: 30, fontWeight: FontWeight.bold, letterSpacing: 4, color: Cores.azul)),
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
      mostrarMsg(context, m.contains('já tem acesso') ? 'Esta pessoa já tem acesso ativo.' : 'Erro: $e');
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
          m.contains('último administrador principal')
              ? 'Esta pessoa é a única administradora principal. Torne outra pessoa principal antes.'
              : m.contains('último')
                  ? 'Não é possível remover o último administrador ativo.'
                  : 'Erro: $e');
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
          m.contains('último administrador principal')
              ? 'Precisa existir pelo menos um administrador principal. Torne outra pessoa principal antes.'
              : m.contains('ativar o acesso')
                  ? 'A pessoa precisa ativar o acesso (com o código de convite) antes de virar principal.'
                  : 'Erro: $e');
    }
  }

  String _status(Map<String, dynamic> p) {
    if (p['ativado'] == true) return p['principal'] == true ? 'Administrador principal' : 'Acesso ativo';
    final exp = p['convite_expira'] == null ? null : DateTime.parse(p['convite_expira'] as String).toLocal();
    if (exp == null || exp.isBefore(DateTime.now())) return 'Convite vencido — gere um novo código';
    return 'Convite pendente até ${DateFormat('dd/MM').format(exp)}';
  }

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
          if (snap.hasError) return ErroView(mensagem: '${snap.error}', onTentar: _recarregar);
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
                    'Toque na estrela para tornar alguém principal ou tirar.',
                    style: TextStyle(color: Colors.black54),
                  ),
                ),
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
                      subtitle: Text('${p['email']}\n${_status(p)}'),
                      isThreeLine: true,
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        if (p['ativado'] == true)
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
