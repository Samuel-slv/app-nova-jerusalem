import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../screens/evento_form_screen.dart';
import '../services/ao_vivo.dart';
import '../services/db.dart';
import '../services/evento_acoes.dart';
import '../theme.dart';
import '../util/semana.dart';
import '../util/tempo.dart';
import 'evento_widgets.dart';

/// Tela inicial: "Eventos da semana" (até o outro domingo: cultos da congregação + calendário geral,
/// cada dia some à meia-noite) e "Próximos eventos" gerais, no máximo [limite].
/// Lê a agenda do banco e se atualiza sozinho quando a liderança muda algo (tempo real).
class EventosDestaque extends StatefulWidget {
  /// true = cores para fundo escuro (tela inicial)
  final bool escuro;

  /// Mantido por compatibilidade: a prévia é sempre resumida
  final bool compacto;
  final VoidCallback? onVerTodos;

  /// Quantos eventos mostrar (padrão 3)
  final int limite;

  const EventosDestaque({
    super.key,
    this.escuro = false,
    this.compacto = false,
    this.onVerTodos,
    this.limite = 3,
  });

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
      final evs = await Db.eventos(desde: hojeIgreja());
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
  Color get _destaque => widget.escuro ? Cores.douradoClaro : Cores.principal;

  @override
  Widget build(BuildContext context) {
    if (_eventos == null) {
      if (_erro) return const SizedBox.shrink();
      return const SizedBox(height: 8);
    }
    final hoje = hojeIgreja();
    final semana = eventosDaSemana(_eventos!, _cats, hoje);
    final proximos = eventosDepoisDaSemana(_eventos!, _cats, hoje, widget.limite);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _titulo('EVENTOS DA SEMANA', Icons.church_outlined),
      if (semana.isEmpty)
        _vazio('Nada mais marcado nesta semana. No domingo entra a programação da semana nova.')
      else
        for (final i in semana) _linhaSemana(i, hoje),
      if (proximos.isNotEmpty) ...[
        const SizedBox(height: 10),
        _titulo('PRÓXIMOS EVENTOS', Icons.upcoming_outlined),
        for (final e in proximos) _item(e, hoje),
      ],
      if (widget.onVerTodos != null)
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: widget.onVerTodos,
            style: TextButton.styleFrom(foregroundColor: _destaque, minimumSize: const Size(48, 44)),
            icon: const Icon(Icons.arrow_forward),
            label: const Text('Ver todos os eventos'),
          ),
        ),
    ]);
  }

  Widget _titulo(String t, IconData icone) => Padding(
        padding: const EdgeInsets.only(bottom: 8, top: 4),
        child: Semantics(
          header: true,
          child: Row(children: [
            Icon(icone, size: 18, color: _destaque),
            const SizedBox(width: 6),
            Text(t,
                style: TextStyle(color: _destaque, fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 1)),
          ]),
        ),
      );

  Widget _vazio(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8, left: 2),
        child: Text(t, style: TextStyle(color: _textoFraco, fontSize: 14)),
      );

  /// Linha compacta da semana: dia na cor do tipo, nome, horário e local
  Widget _linhaSemana(ItemSemana item, DateTime hoje) {
    final e = item.evento;
    final cor = catPorId(_cats, e.categoriaId)?.color ?? Colors.grey;
    final ehHoje = e.data == hoje;
    final dia = DateFormat('EEE', 'pt_BR').format(e.data).replaceAll('.', '').toUpperCase();
    final detalhes = [
      if (item.ate != null) 'todo dia até ${DateFormat('EEEE, dd/MM', 'pt_BR').format(item.ate!)}',
      e.horario,
      if (e.local != null) e.local!,
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: widget.escuro ? Colors.white.withValues(alpha: ehHoje ? 0.24 : 0.12) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => abrirEvento(context, e, _cats, aposMudar: _carregar),
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Row(children: [
              Container(
                width: 46,
                padding: const EdgeInsets.symmetric(vertical: 5),
                decoration: BoxDecoration(color: cor, borderRadius: BorderRadius.circular(8)),
                child: Column(children: [
                  Text(dia, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                  Text('${e.data.day}',
                      style:
                          const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800, height: 1.1)),
                ]),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(e.titulo,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: _texto, fontSize: 15, fontWeight: FontWeight.w700, height: 1.2)),
                  Text(detalhes,
                      maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: _textoFraco, fontSize: 13)),
                ]),
              ),
              if (ehHoje)
                Container(
                  margin: const EdgeInsets.only(left: 6, right: 4),
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: Cores.dourado, borderRadius: BorderRadius.circular(8)),
                  child: const Text('HOJE',
                      style: TextStyle(color: Colors.black, fontSize: 10, fontWeight: FontWeight.w800)),
                ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _item(Evento e, DateTime hoje) {
    final cat = catPorId(_cats, e.categoriaId);
    final cor = cat?.color ?? Colors.grey;
    final dif = DateTime(e.data.year, e.data.month, e.data.day).difference(hoje).inDays;
    final selo = dif == 0 ? 'HOJE' : (dif == 1 ? 'AMANHÃ' : null);
    final semana = DateFormat('EEE', 'pt_BR').format(e.data).replaceAll('.', '').toUpperCase();
    final mes = DateFormat('MMM', 'pt_BR').format(e.data).replaceAll('.', '').toUpperCase();
    final detalhes = [e.horario, if (e.local != null) e.local!].join(' · ');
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
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: borda)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // bloco da data, na cor do tipo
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
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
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
                  Row(children: [
                    Icon(Icons.schedule, size: 14, color: _textoFraco),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(detalhes,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: _textoFraco, fontSize: 13)),
                    ),
                  ]),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Abre os detalhes de um evento; com [gerenciar] (Área da Liderança) permite editar ou apagar.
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
        if (await apagarEvento(context, e)) aposMudar?.call();
      },
    ),
  );
}
