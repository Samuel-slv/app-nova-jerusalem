import 'package:flutter/material.dart';

import '../../services/auth.dart';
import '../../services/db.dart';
import '../../theme.dart';
import '../../widgets/comum.dart';

/// Lista de acesso: só estes e-mails conseguem entrar na Área da Liderança.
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
    if (!email.contains('@')) {
      if (mounted) mostrarMsg(context, 'E-mail inválido.');
      return;
    }
    try {
      await Db.adicionarNaEquipe(email, r['nome'] as String?);
      _recarregar();
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Acesso liberado'),
          content: Text('Agora peça para a pessoa abrir o app, tocar no cadeado do topo, '
              'escolher "Primeiro acesso" e criar a senha com o e-mail:\n\n$email'),
          actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Entendi'))],
        ),
      );
    } catch (e) {
      if (mounted) mostrarMsg(context, 'Erro (talvez o e-mail já esteja na lista): $e');
    }
  }

  Future<void> _remover(String email) async {
    if (email.toLowerCase() == (Auth.emailAtual ?? '').toLowerCase()) {
      mostrarMsg(context, 'Você não pode remover o seu próprio acesso.');
      return;
    }
    if (!await confirmar(context, 'Remover o acesso de $email?', sim: 'Remover')) return;
    try {
      await Db.removerDaEquipe(email);
      _recarregar();
    } catch (e) {
      if (mounted) mostrarMsg(context, 'Erro: $e');
    }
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
                    'Só os e-mails desta lista entram na Área da Liderança e veem os pedidos de oração privados '
                    'e os telefones. Quem estiver "aguardando" ainda não criou a senha.',
                    style: TextStyle(color: Colors.black54),
                  ),
                ),
                for (final p in l)
                  Card(
                    margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    color: Colors.white,
                    surfaceTintColor: Colors.white,
                    child: ListTile(
                      leading: const CircleAvatar(
                        backgroundColor: Cores.azul,
                        child: Icon(Icons.person, color: Colors.white),
                      ),
                      title: Text((p['nome'] ?? p['email']) as String),
                      subtitle: Text('${p['email']}\n${p['tem_conta'] == true ? 'Senha criada ✓' : 'Aguardando primeiro acesso'}'),
                      isThreeLine: true,
                      trailing: IconButton(
                        tooltip: 'Remover acesso',
                        icon: const Icon(Icons.person_remove_outlined, color: Colors.red),
                        onPressed: () => _remover(p['email'] as String),
                      ),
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
