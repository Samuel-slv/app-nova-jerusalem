import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../screens/evento_form_screen.dart';
import '../services/ao_vivo.dart';
import '../services/db.dart';
import '../theme.dart';
import 'comum.dart';
import 'evento_widgets.dart';

/// Eventos em Destaque: "Esta semana" (de hoje até sábado) e "Próximos eventos".
/// Lê tudo da agenda no banco e se atualiza sozinho quando a liderança
/// marca, edita ou apaga um evento (tempo real).
class EventosDestaque extends StatefulWidget {
  /// true = cores para fundo escuro (tela inicial)
  final bool escuro;

  /// true = versão resumida (tela inicial), com botão "Ver todos"
  final bool compacto;
  final VoidCallback? onVerTodos;

  const EventosDestaque({super.key, this.escuro = false, this.compacto = false, this.onVerTodos});

  @override
  State<EventosDestaque> createState() => _EventosDestaqueState();
}

class _EventosDestaqueState extends State<EventosDestaque> {
  List<Evento>? _eventos;
  List<Categoria> _cats = [];
  bool _erro = false;
  late final AoVivo _aoVivo;

  @override
  void initState() {
    super.initState();
    _carregar();
    _aoVivo = AoVivo(['eventos', 'categorias'], _carregar);
  }

  @override
  void dispose() {
    _aoVivo.parar();
    super.dispose();
  }

  Future<void> _carregar() async {
    try {
      final hoje = DateTime.now();
      final evs = await Db.eventos(desde: DateTime(hoje.year, hoje.month, hoje.day));
      final cats = await Db.categorias();
      if (!mounted) return;
      setState(() {
        _eventos = evs;
        _cats = cats;
        _erro = false;
      });
    } catch (_) {
      if (mounted) setState(() => _erro = true);
    }
  }

  Color get _texto => widget.escuro ? Colors.white : Colors.black87;
  Color get _textoFraco => widget.escuro ? Colors.white70 : Colors.black54;

  @override
  Widget build(BuildContext context) {
    if (_eventos == null) {
      if (_erro) return const SizedBox.shrink();
      return widget.compacto ? const SizedBox(height: 8) : const Carregando();
    }
    final hoje = DateTime.now();
    final h = DateTime(hoje.year, hoje.month, hoje.day);
    final sabado = h.add(Duration(days: 6 - (h.weekday % 7))); // semana de domingo a sábado
    final semana = _eventos!.where((e) => !e.data.isAfter(sabado)).toList();
    final proximos = _eventos!.where((e) => e.data.isAfter(sabado)).toList();

    final maxSemana = widget.compacto ? 4 : semana.length;
    final maxProximos = widget.compacto ? 3 : (proximos.length < 15 ? proximos.length : 15);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _titulo('Esta semana', Icons.today),
      if (semana.isEmpty)
        _vazio('Nenhum evento marcado até sábado.')
      else
        for (final e in semana.take(maxSemana)) _item(e, h),
      if (widget.compacto && semana.length > maxSemana)
        _mais('+ ${semana.length - maxSemana} evento(s) nesta semana'),
      const SizedBox(height: 10),
      _titulo('Próximos eventos', Icons.upcoming_outlined),
      if (proximos.isEmpty)
        _vazio('Nenhum outro evento marcado por enquanto.')
      else
        for (final e in proximos.take(maxProximos)) _item(e, h),
      if (widget.onVerTodos != null)
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: widget.onVerTodos,
            style: TextButton.styleFrom(foregroundColor: widget.escuro ? Cores.dourado : Cores.azul),
            icon: const Icon(Icons.arrow_forward),
            label: const Text('Ver todos os eventos'),
          ),
        ),
    ]);
  }

  Widget _titulo(String t, IconData i) => Padding(
        padding: const EdgeInsets.only(bottom: 8, top: 4),
        child: Semantics(
          header: true,
          child: Row(children: [
            Icon(i, size: 18, color: widget.escuro ? Cores.dourado : Cores.azul),
            const SizedBox(width: 6),
            Text(t.toUpperCase(),
                style: TextStyle(
                    color: widget.escuro ? Cores.dourado : Cores.azul,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1)),
          ]),
        ),
      );

  Widget _vazio(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8, left: 2),
        child: Text(t, style: TextStyle(color: _textoFraco, fontSize: 14)),
      );

  Widget _mais(String t) => Padding(
        padding: const EdgeInsets.only(left: 2, bottom: 4),
        child: Text(t, style: TextStyle(color: _textoFraco, fontSize: 13)),
      );

  Widget _item(Evento e, DateTime hoje) {
    final cat = catPorId(_cats, e.categoriaId);
    final cor = cat?.color ?? Colors.grey;
    final dif = e.data.difference(hoje).inDays;
    final selo = dif == 0 ? 'HOJE' : (dif == 1 ? 'AMANHÃ' : null);
    final semana = DateFormat('EEE', 'pt_BR').format(e.data).replaceAll('.', '').toUpperCase();
    final mes = DateFormat('MMM', 'pt_BR').format(e.data).replaceAll('.', '').toUpperCase();
    final detalhes = [
      e.horario,
      if (e.local != null) e.local!,
    ].join(' · ');

    final fundo = widget.escuro ? Colors.white.withValues(alpha: 0.12) : Colors.white;
    final borda = widget.escuro ? Colors.white.withValues(alpha: 0.25) : Colors.black12;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: fundo,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => abrirEvento(context, e, _cats, aposMudar: _carregar),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: borda),
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // bloco da data
              Container(
                width: 54,
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(color: cor, borderRadius: BorderRadius.circular(10)),
                child: Column(children: [
                  Text(semana, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)),
                  Text('${e.data.day}',
                      style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold, height: 1.1)),
                  Text(mes, style: const TextStyle(color: Colors.white, fontSize: 11)),
                ]),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(
                      child: Text(e.titulo,
                          style: TextStyle(color: _texto, fontSize: 16, fontWeight: FontWeight.w600)),
                    ),
                    if (selo != null)
                      Container(
                        margin: const EdgeInsets.only(left: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(color: Cores.dourado, borderRadius: BorderRadius.circular(8)),
                        child: Text(selo,
                            style: const TextStyle(color: Colors.black, fontSize: 10, fontWeight: FontWeight.w800)),
                      ),
                  ]),
                  if (cat != null && cat.nome != e.titulo)
                    Text(cat.nome, style: TextStyle(color: _textoFraco, fontSize: 12, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(detalhes, style: TextStyle(color: _textoFraco, fontSize: 13)),
                  if (!widget.compacto && e.descricao != null) ...[
                    const SizedBox(height: 4),
                    Text(e.descricao!,
                        maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(color: _texto, fontSize: 14)),
                  ],
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Abre os detalhes de um evento; para a liderança, permite editar ou apagar.
void abrirEvento(BuildContext context, Evento e, List<Categoria> cats,
    {VoidCallback? aposMudar, bool gerenciar = false}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => EventoDetalhes(
      evento: e,
      categoria: catPorId(cats, e.categoriaId),
      gerenciar: gerenciar,
      onEditar: () async {
        Navigator.pop(ctx);
        final ok = await Navigator.push<bool>(
          context,
          MaterialPageRoute(builder: (_) => EventoFormScreen(categorias: cats, dataInicial: e.data, evento: e)),
        );
        if (ok == true) aposMudar?.call();
      },
      onApagar: () async {
        Navigator.pop(ctx);
        if (!await confirmar(context, 'Apagar "${e.titulo}" do dia ${DateFormat('dd/MM/yyyy').format(e.data)}?')) {
          return;
        }
        try {
          await Db.apagar('eventos', e.id);
          aposMudar?.call();
        } catch (err) {
          if (context.mounted) mostrarMsg(context, 'Erro ao apagar: $err');
        }
      },
    ),
  );
}
