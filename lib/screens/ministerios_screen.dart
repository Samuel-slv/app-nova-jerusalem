import 'package:flutter/material.dart';

import '../services/ao_vivo.dart';
import '../services/auth.dart';
import '../services/db.dart';
import '../theme.dart';
import '../widgets/comum.dart';
import 'fotos_screen.dart';

class MinisteriosScreen extends StatefulWidget {
  /// true só quando aberta pela Área da Liderança
  final bool gerenciar;
  const MinisteriosScreen({super.key, this.gerenciar = false});
  @override
  State<MinisteriosScreen> createState() => _MinisteriosScreenState();
}

class _MinisteriosScreenState extends State<MinisteriosScreen> {
  late Future<List<Map<String, dynamic>>> _futuro = Db.lista('ministerios');
  List<Foto> _fotos = const [];
  AoVivo? _aoVivo;
  bool get _podeGerenciar => widget.gerenciar && Auth.isAdmin.value;

  @override
  void initState() {
    super.initState();
    _carregarFotos();
    _aoVivo = AoVivo(['ministerios'], () {
      if (mounted) setState(() => _futuro = Db.lista('ministerios'));
    });
  }

  @override
  void dispose() {
    _aoVivo?.parar();
    super.dispose();
  }

  static const _campos = [
    Campo('nome', 'Nome do grupo', obrigatorio: true, dica: 'Ex.: Jovens, Banda, Círculo de Oração'),
    Campo('lider', 'Líder / Responsável'),
    Campo('contato', 'WhatsApp do líder (opcional)'),
    Campo('reunioes', 'Quando se reúne (opcional)', dica: 'Ex.: Toda terça às 15h'),
    Campo('descricao', 'Sobre o grupo', tipo: TipoCampo.multilinha),
  ];

  Future<void> _carregarFotos() async {
    try {
      final l = await carregarFotos();
      if (mounted) setState(() => _fotos = l);
    } catch (_) {} // sem fotos, a lista de grupos aparece do mesmo jeito
  }

  void _recarregar() => setState(() => _futuro = Db.lista('ministerios'));

  Future<void> _editar([Map<String, dynamic>? item]) async {
    final r = await formularioDialog(
      context,
      titulo: item == null ? 'Novo grupo' : 'Editar grupo',
      campos: _campos,
      valores: item,
      podeApagar: item != null,
    );
    if (r == null) return;
    try {
      if (r['_apagar'] == true) {
        if (!mounted || !await confirmar(context, 'Apagar este grupo? As fotos dele continuam na galeria.')) return;
        await Db.apagar('ministerios', (item!['id'] as num).toInt());
      } else if (item == null) {
        await Db.inserir('ministerios', r);
      } else {
        await Db.atualizar('ministerios', (item['id'] as num).toInt(), r);
      }
      _recarregar();
    } catch (e) {
      if (mounted) mostrarMsg(context, 'Erro: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ministérios e grupos')),
      floatingActionButton: _podeGerenciar
          ? FloatingActionButton.extended(
              onPressed: () => _editar(), icon: const Icon(Icons.add), label: const Text('Novo grupo'))
          : null,
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _futuro,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Carregando();
          if (snap.hasError) return ErroView(mensagem: '${snap.error}', onTentar: _recarregar);
          final itens = snap.data!;
          if (itens.isEmpty) return const Vazio(texto: 'Nenhum grupo cadastrado ainda.', icone: Icons.groups);
          return Centralizado(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(0, 8, 0, 90),
              children: [
                for (final m in itens)
                  Card(
                    margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    color: Colors.white,
                    surfaceTintColor: Colors.white,
                    child: ExpansionTile(
                      shape: const Border(),
                      leading: CircleAvatar(
                        backgroundColor: Cores.principal,
                        child: Text(_inicial(m['nome'] as String?),
                            style: const TextStyle(color: Colors.white)),
                      ),
                      title: Text((m['nome'] ?? '') as String, style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: m['lider'] == null ? null : Text('Líder: ${m['lider']}'),
                      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      expandedCrossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (m['reunioes'] != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(children: [
                              const Icon(Icons.schedule, size: 18, color: Colors.black54),
                              const SizedBox(width: 8),
                              Expanded(child: Text(m['reunioes'] as String)),
                            ]),
                          ),
                        if (m['descricao'] != null) Text(m['descricao'] as String),
                        FaixaDeFotos([for (final f in _fotos) if (f.ministerioId == m['id']) f]),
                        Row(children: [
                          if (m['contato'] != null)
                            TextButton.icon(
                              onPressed: () => abrirLink(context, linkWhatsapp(m['contato'] as String)),
                              icon: const Icon(Icons.chat),
                              label: const Text('Falar com o líder'),
                            ),
                          const Spacer(),
                          if (_podeGerenciar)
                            TextButton.icon(
                              onPressed: () => _editar(m),
                              icon: const Icon(Icons.edit),
                              label: const Text('Editar'),
                            ),
                        ]),
                      ],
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

String _inicial(String? s) {
  final t = (s ?? '').trim();
  return t.isEmpty ? '?' : t.substring(0, 1).toUpperCase();
}
