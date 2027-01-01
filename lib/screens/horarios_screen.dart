import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../services/ao_vivo.dart';
import '../services/auth.dart';
import '../services/db.dart';
import '../theme.dart';
import '../util/semana.dart';
import '../util/tempo.dart';
import '../widgets/comum.dart';
import '../widgets/eventos_destaque.dart';

class HorariosScreen extends StatefulWidget {
  /// true só quando aberta pela Área da Liderança (cadastrar, editar, apagar)
  final bool gerenciar;
  const HorariosScreen({super.key, this.gerenciar = false});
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

  List<Evento> _eventos = [];
  List<Categoria> _cats = [];
  AoVivo? _aoVivo;
  bool get _podeGerenciar => widget.gerenciar && Auth.isAdmin.value;

  @override
  void initState() {
    super.initState();
    _futuro = _carregar();
    _aoVivo = AoVivo(['horarios', 'eventos', 'categorias'], () {
      if (mounted) setState(() => _futuro = _carregar());
    });
  }

  @override
  void dispose() {
    _aoVivo?.parar();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _carregar() async {
    final l = await Db.lista('horarios');
    if (!widget.gerenciar) {
      try {
        final evs = await Db.eventos(desde: inicioSemana(hojeIgreja()));
        final cats = await Db.categorias();
        _eventos = evs;
        _cats = cats;
      } catch (_) {/* sem a agenda: mostra os horários fixos */}
    }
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
      appBar: AppBar(title: Text(widget.gerenciar ? 'Horários dos cultos (liderança)' : 'Horário dos Cultos')),
      floatingActionButton: _podeGerenciar
          ? FloatingActionButton.extended(
              onPressed: () => _editar(), icon: const Icon(Icons.add), label: const Text('Novo horário'))
          : null,
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _futuro,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Carregando();
          if (snap.hasError) return ErroView(mensagem: '${snap.error}', onTentar: _recarregar);
          final itens = snap.data!;
          if (!widget.gerenciar) return _semana(itens);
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
                          decoration: BoxDecoration(color: Cores.principal, borderRadius: BorderRadius.circular(10)),
                          child: Text(horaBonita(h['hora'] as String?),
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                        ),
                        title: Text((h['titulo'] ?? '') as String, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: h['descricao'] == null ? null : Text(h['descricao'] as String),
                        trailing: _podeGerenciar ? const Icon(Icons.edit, size: 18) : null,
                        onTap: _podeGerenciar ? () => _editar(h) : null,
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

  /// Visão pública: esta semana, seguindo a agenda (o calendário geral substitui o culto local)
  Widget _semana(List<Map<String, dynamic>> fixos) {
    final hoje = hojeIgreja();
    final dias = horarioDaSemana(_eventos, fixos, _cats, hoje);
    if (dias.isEmpty) return const Vazio(texto: 'Nenhum horário cadastrado ainda.', icone: Icons.access_time);
    final f = DateFormat("d 'de' MMMM", 'pt_BR');
    return Centralizado(
      child: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Text('Semana de ${f.format(inicioSemana(hoje))} a ${f.format(fimSemana(hoje))}',
                style: const TextStyle(color: Cores.principal, fontWeight: FontWeight.w700, fontSize: 15)),
          ),
          for (final d in dias) ...[
            Secao('${diasSemana[d.data.weekday % 7]}, ${DateFormat('dd/MM').format(d.data)}'
                '${d.data == hoje ? ' · hoje' : ''}'),
            for (final e in d.eventos)
              _linha(
                hora: e.horaInicio == null ? '' : horaBonita(e.horaInicio),
                titulo: e.titulo,
                detalhe: [
                  if (e.horaInicio == null) e.horario,
                  if (e.local != null) e.local!,
                  if (!e.cultoLocal) 'Calendário geral',
                ].join(' · '),
                cor: catPorId(_cats, e.categoriaId)?.color ?? Cores.principal,
                hoje: d.data == hoje,
                onTap: () => abrirEvento(context, e, _cats),
              ),
            for (final h in d.fixos)
              _linha(
                hora: horaBonita(h['hora'] as String?),
                titulo: (h['titulo'] ?? '') as String,
                detalhe: (h['descricao'] ?? '') as String,
                cor: Cores.principal,
                hoje: d.data == hoje,
              ),
          ],
        ],
      ),
    );
  }

  Widget _linha({
    required String hora,
    required String titulo,
    required String detalhe,
    required Color cor,
    required bool hoje,
    VoidCallback? onTap,
  }) =>
      Card(
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        color: hoje ? const Color(0xFFFFF8E1) : Colors.white,
        surfaceTintColor: Colors.white,
        child: ListTile(
          onTap: onTap,
          leading: Container(
            width: 64,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(color: cor, borderRadius: BorderRadius.circular(10)),
            child: hora.isEmpty
                ? const Icon(Icons.schedule, color: Colors.white)
                : Text(hora, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
          ),
          title: Text(titulo, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: detalhe.isEmpty ? null : Text(detalhe),
        ),
      );
}
