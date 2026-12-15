import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../config.dart';
import '../../models.dart';
import '../../services/auth.dart';
import '../../services/db.dart';
import '../../theme.dart';
import '../../widgets/comum.dart';

/// Pedidos de oração para o pastor e a liderança.
/// O telefone fica sempre visível (emergências). Ao marcar como atendido,
/// o app mostra o contato da pessoa para a liderança falar com ela.
class PedidosAdmin extends StatefulWidget {
  const PedidosAdmin({super.key});
  @override
  State<PedidosAdmin> createState() => _PedidosAdminState();
}

class _PedidosAdminState extends State<PedidosAdmin> {
  static String _ultimoQuem = '';
  List<PedidoOracao>? _pedidos;
  String? _erro;

  @override
  void initState() {
    super.initState();
    if (_ultimoQuem.isEmpty) _ultimoQuem = (Auth.emailAtual ?? '').split('@').first;
    // Política de retenção: apaga pedidos com mais de 12 meses
    Db.limparPedidosAntigos().catchError((_) => 0).whenComplete(_carregar);
  }

  Future<void> _carregar() async {
    setState(() => _erro = null);
    try {
      final p = await Db.todosPedidos();
      if (mounted) setState(() => _pedidos = p);
    } catch (e) {
      if (mounted) setState(() => _erro = '$e');
    }
  }

  String _msgWhatsapp(PedidoOracao p, String quem) =>
      'Olá, ${p.primeiroNome}! A paz do Senhor. Aqui é $quem, da ${Config.nomeCongregacao}. '
      'Recebemos o seu pedido de oração e estamos orando com você. Como você está?';

  Future<void> _marcarAtendido(PedidoOracao p) async {
    final quem = TextEditingController(text: _ultimoQuem);
    final obs = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Marcar como atendido'),
        content: SizedBox(
          width: 400,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: quem,
              decoration: const InputDecoration(labelText: 'Quem atendeu', hintText: 'Ex.: Pr. João, Irmã Maria'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: obs,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Observação (opcional)', hintText: 'Ex.: Visitamos no hospital'),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirmar')),
        ],
      ),
    );
    if (ok != true) return;
    final nomeQuem = quem.text.trim().isEmpty ? 'Liderança' : quem.text.trim();
    _ultimoQuem = nomeQuem;
    try {
      await Db.marcarAtendido(p.id, quem: nomeQuem, observacao: obs.text);
      await _carregar();
      if (mounted) _mostrarContato(p, nomeQuem);
    } catch (e) {
      if (mounted) mostrarMsg(context, 'Erro: $e');
    }
  }

  void _mostrarContato(PedidoOracao p, String quem) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Row(children: [
              Icon(Icons.check_circle, color: Colors.green),
              SizedBox(width: 8),
              Text('Pedido atendido!', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ]),
            const SizedBox(height: 12),
            Text('Agora fale com ${p.nome ?? 'a pessoa'}:', style: const TextStyle(fontSize: 15)),
            const SizedBox(height: 4),
            SelectableText(p.telefone ?? 'sem telefone',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 16),
            if (p.telefone != null)
              Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFF25D366)),
                  onPressed: () => abrirLink(ctx, linkWhatsapp(p.telefone!, texto: _msgWhatsapp(p, quem))),
                  icon: const Icon(Icons.chat),
                  label: const Text('WhatsApp'),
                ),
                OutlinedButton.icon(
                  onPressed: () => abrirLink(ctx, 'tel:${p.telefone!.replaceAll(RegExp(r'[^0-9+]'), '')}'),
                  icon: const Icon(Icons.phone),
                  label: const Text('Ligar'),
                ),
              ]),
          ]),
        ),
      ),
    );
  }

  Future<void> _acao(PedidoOracao p, String acao) async {
    try {
      switch (acao) {
        case 'reabrir':
          await Db.reabrir(p.id);
        case 'aprovar':
          await Db.aprovarNoMural(p.id, true);
        case 'desaprovar':
          await Db.aprovarNoMural(p.id, false);
        case 'privado':
          await Db.atualizar('pedidos_oracao', p.id, {'publico': false, 'aprovado_mural': false});
        case 'apagar':
          if (!await confirmar(context, 'Apagar o pedido de ${p.nome ?? 'Anônimo'}?')) return;
          await Db.apagar('pedidos_oracao', p.id);
      }
      _carregar();
    } catch (e) {
      if (mounted) mostrarMsg(context, 'Erro: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget corpo(bool atendidos) {
      if (_erro != null) return ErroView(mensagem: _erro!, onTentar: _carregar);
      if (_pedidos == null) return const Carregando();
      final l = _pedidos!.where((p) => p.atendido == atendidos).toList();
      if (!atendidos) {
        l.sort((a, b) {
          if (a.urgente != b.urgente) return a.urgente ? -1 : 1;
          return b.criadoEm.compareTo(a.criadoEm);
        });
      }
      if (l.isEmpty) {
        return Vazio(texto: atendidos ? 'Nenhum pedido atendido ainda.' : 'Nenhum pedido em aberto. Glória a Deus!');
      }
      return RefreshIndicator(
        onRefresh: _carregar,
        child: Centralizado(
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [for (final p in l) _card(p)],
          ),
        ),
      );
    }

    final abertos = _pedidos?.where((p) => !p.atendido).length ?? 0;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Pedidos de Oração'),
          actions: [IconButton(onPressed: _carregar, icon: const Icon(Icons.refresh))],
          bottom: TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Cores.dourado,
            tabs: [Tab(text: 'Abertos ($abertos)'), const Tab(text: 'Atendidos')],
          ),
        ),
        body: TabBarView(children: [corpo(false), corpo(true)]),
      ),
    );
  }

  Widget _card(PedidoOracao p) {
    Widget selo(String t, Color c) => Container(
          margin: const EdgeInsets.only(right: 6, top: 4),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
          child: Text(t, style: TextStyle(color: c, fontSize: 11, fontWeight: FontWeight.w700)),
        );

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      color: p.urgente && !p.atendido ? const Color(0xFFFFF1F0) : Colors.white,
      surfaceTintColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: p.urgente && !p.atendido ? const BorderSide(color: Color(0xFFC62828), width: 1.5) : BorderSide.none,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 4, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.nome ?? 'Anônimo', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                Text(DateFormat("dd/MM/yyyy 'às' HH:mm").format(p.criadoEm),
                    style: const TextStyle(color: Colors.black54, fontSize: 12)),
                Wrap(children: [
                  if (p.urgente) selo('URGENTE', Color(0xFFC62828)),
                  selo(p.publico ? 'PÚBLICO' : 'PRIVADO', p.publico ? const Color(0xFF1D4ED8) : Colors.black87),
                  if (p.publico && !p.aprovadoMural) selo('AGUARDANDO APROVAÇÃO', const Color(0xFFB45309)),
                  if (p.publico && p.aprovadoMural) selo('NO MURAL', const Color(0xFF15803D)),
                  if (p.motivo != null) selo(p.motivo!.toUpperCase(), Cores.azul),
                  if (p.publico && p.orando > 0) selo('${p.orando} ORARAM', const Color(0xFF15803D)),
                ]),
              ]),
            ),
            PopupMenuButton<String>(
              tooltip: 'Mais opções',
              onSelected: (a) => _acao(p, a),
              itemBuilder: (_) => [
                if (p.atendido) const PopupMenuItem(value: 'reabrir', child: Text('Reabrir pedido')),
                if (p.publico && !p.aprovadoMural)
                  const PopupMenuItem(value: 'aprovar', child: Text('Aprovar para o mural')),
                if (p.publico && p.aprovadoMural)
                  const PopupMenuItem(value: 'desaprovar', child: Text('Tirar do mural')),
                if (p.publico) const PopupMenuItem(value: 'privado', child: Text('Tornar privado')),
                const PopupMenuItem(value: 'apagar', child: Text('Apagar', style: TextStyle(color: Color(0xFFC62828)))),
              ],
            ),
          ]),
          if (p.porQuem != null) ...[
            const SizedBox(height: 8),
            Text('Orar por: ${p.porQuem}', style: const TextStyle(fontStyle: FontStyle.italic)),
          ],
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Text(p.pedido, style: const TextStyle(fontSize: 15)),
          ),
          const SizedBox(height: 8),
          // Contato sempre visível para a liderança (emergências)
          Row(children: [
            const Icon(Icons.phone, size: 16, color: Colors.black54),
            const SizedBox(width: 6),
            Expanded(child: SelectableText(p.telefone ?? 'sem telefone', style: const TextStyle(fontWeight: FontWeight.w600))),
            if (p.telefone != null) ...[
              IconButton(
                tooltip: 'WhatsApp',
                icon: const Icon(Icons.chat, color: Color(0xFF25D366)),
                onPressed: () => abrirLink(context, linkWhatsapp(p.telefone!, texto: _msgWhatsapp(p, _ultimoQuem))),
              ),
              IconButton(
                tooltip: 'Ligar',
                icon: const Icon(Icons.call, color: Cores.azul),
                onPressed: () => abrirLink(context, 'tel:${p.telefone!.replaceAll(RegExp(r'[^0-9+]'), '')}'),
              ),
            ],
          ]),
          if (p.publico && !p.aprovadoMural && !p.atendido)
            Padding(
              padding: const EdgeInsets.only(top: 4, right: 8),
              child: OutlinedButton.icon(
                onPressed: () => _acao(p, 'aprovar'),
                icon: const Icon(Icons.public),
                label: const Text('Aprovar para o mural'),
              ),
            ),
          if (p.atendido)
            Container(
              margin: const EdgeInsets.only(top: 4, right: 12),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: const Color(0xFFE8F5E9), borderRadius: BorderRadius.circular(8)),
              child: Text(
                'Atendido por ${p.atendidoPor ?? '-'}'
                '${p.atendidoEm != null ? ' em ${DateFormat('dd/MM/yyyy').format(p.atendidoEm!)}' : ''}'
                '${p.observacao != null ? '\n${p.observacao}' : ''}',
                style: const TextStyle(color: Color(0xFF1B5E20)),
              ),
            )
          else
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(right: 8, top: 4),
                child: FilledButton.icon(
                  onPressed: () => _marcarAtendido(p),
                  icon: const Icon(Icons.check),
                  label: const Text('Marcar como atendido'),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}
