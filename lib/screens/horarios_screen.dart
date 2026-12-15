import 'package:flutter/material.dart';

import '../models.dart';
import '../services/auth.dart';
import '../services/db.dart';
import '../theme.dart';
import '../widgets/comum.dart';

class HorariosScreen extends StatefulWidget {
  const HorariosScreen({super.key});
  @override
  State<HorariosScreen> createState() => _HorariosScreenState();
}

class _HorariosScreenState extends State<HorariosScreen> {
  late Future<List<Map<String, dynamic>>> _futuro;

  static const _campos = [
    Campo('dia_semana', 'Dia da semana', tipo: TipoCampo.diaSemana),
    Campo('titulo', 'Nome do culto', obrigatorio: true, dica: 'Ex.: Culto de Doutrina'),
    Campo('hora', 'Horário', tipo: TipoCampo.hora),
    Campo('descricao', 'Observação (opcional)', dica: 'Ex.: Escola Bíblica antes do culto'),
  ];

  @override
  void initState() {
    super.initState();
    _futuro = _carregar();
  }

  Future<List<Map<String, dynamic>>> _carregar() async {
    final l = await Db.lista('horarios');
    l.sort((a, b) {
      final d = (a['dia_semana'] as num).compareTo(b['dia_semana'] as num);
      return d != 0 ? d : (a['hora'] ?? '').toString().compareTo((b['hora'] ?? '').toString());
    });
    return l;
  }

  void _recarregar() => setState(() => _futuro = _carregar());

  Future<void> _editar([Map<String, dynamic>? item]) async {
    final r = await formularioDialog(
      context,
      titulo: item == null ? 'Novo horário' : 'Editar horário',
      campos: _campos,
      valores: item,
      podeApagar: item != null,
    );
    if (r == null) return;
    try {
      if (r['_apagar'] == true) {
        if (!mounted || !await confirmar(context, 'Apagar este horário?')) return;
        await Db.apagar('horarios', (item!['id'] as num).toInt());
      } else if (item == null) {
        await Db.inserir('horarios', r);
      } else {
        await Db.atualizar('horarios', (item['id'] as num).toInt(), r);
      }
      _recarregar();
    } catch (e) {
      if (mounted) mostrarMsg(context, 'Erro: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Horário dos Cultos')),
      floatingActionButton: ValueListenableBuilder<bool>(
        valueListenable: Auth.isAdmin,
        builder: (context, admin, _) => admin
            ? FloatingActionButton(onPressed: () => _editar(), child: const Icon(Icons.add))
            : const SizedBox.shrink(),
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _futuro,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Carregando();
          if (snap.hasError) return ErroView(mensagem: '${snap.error}', onTentar: _recarregar);
          final itens = snap.data!;
          if (itens.isEmpty) return const Vazio(texto: 'Nenhum horário cadastrado ainda.', icone: Icons.access_time);

          final porDia = <int, List<Map<String, dynamic>>>{};
          for (final h in itens) {
            porDia.putIfAbsent((h['dia_semana'] as num).toInt(), () => []).add(h);
          }
          final hoje = DateTime.now().weekday % 7; // 0 = domingo

          return Centralizado(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 90),
              children: [
                for (final dia in porDia.keys) ...[
                  Secao(dia == hoje ? '${diasSemana[dia]} · hoje' : diasSemana[dia]),
                  for (final h in porDia[dia]!)
                    Card(
                      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      color: dia == hoje ? const Color(0xFFFFF8E1) : Colors.white,
                      surfaceTintColor: Colors.white,
                      child: ListTile(
                        leading: Container(
                          // Hora em destaque (texto branco sobre azul escuro: contraste alto)
                          width: 64,
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(color: Cores.azul, borderRadius: BorderRadius.circular(10)),
                          child: Text(horaBonita(h['hora'] as String?),
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                        ),
                        title: Text((h['titulo'] ?? '') as String, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: h['descricao'] == null ? null : Text(h['descricao'] as String),
                        trailing: Auth.isAdmin.value ? const Icon(Icons.edit, size: 18) : null,
                        onTap: Auth.isAdmin.value ? () => _editar(h) : null,
                      ),
                    ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}
