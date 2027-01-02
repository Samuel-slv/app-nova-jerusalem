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

/// Tela inicial: um bloco só, com os próximos eventos em linhas curtas, no máximo [limite]. Primeiro os da
/// semana (cultos da congregação + calendário geral, cada dia some à meia-noite), depois os gerais.
/// Lê a agenda do banco e se atualiza sozinho quando a liderança muda algo (tempo real).
class EventosDestaque extends StatefulWidget {
  /// true = cores para fundo escuro (tela inicial)
  final bool escuro;

  final VoidCallback? onVerTodos;

  /// Quantos eventos mostrar (padrão 4)
  final int limite;

  const EventosDestaque({
    super.key,
    this.escuro = false,
    this.onVerTodos,
    this.limite = 4,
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
    final linhas = [
      ...semana,
      for (final e in eventosDepoisDaSemana(_eventos!, _cats, hoje, widget.limite)) ItemSemana(e),
    ].take(widget.limite).toList();
    if (linhas.isEmpty) return const SizedBox.shrink();

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _titulo('PRÓXIMOS EVENTOS', Icons.church_outlined),
      Material(
        color: widget.escuro ? Colors.white.withValues(alpha: 0.12) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          for (final (i, item) in linhas.indexed) ...[
            if (i > 0) Divider(height: 1, color: widget.escuro ? Colors.white12 : Colors.black12),
            _linha(item, hoje),
          ],
        ]),
      ),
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

  /// Linha curta: dia na cor do tipo, nome e horário. O resto aparece ao tocar.
  Widget _linha(ItemSemana item, DateTime hoje) {
    final e = item.evento;
    final ehHoje = e.data == hoje;
    final dia = DateFormat('EEE', 'pt_BR').format(e.data).replaceAll('.', '').toUpperCase();
    return InkWell(
      onTap: () => abrirEvento(context, e, _cats, aposMudar: _carregar),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(children: [
            Container(
              constraints: const BoxConstraints(minWidth: 78),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
              decoration: BoxDecoration(
                  color: ehHoje ? Cores.dourado : catPorId(_cats, e.categoriaId)?.color ?? Colors.grey,
                  borderRadius: BorderRadius.circular(8)),
              child: Text(ehHoje ? 'HOJE' : '$dia ${DateFormat('dd/MM').format(e.data)}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: ehHoje ? Colors.black : Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(e.titulo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: _texto, fontSize: 15, fontWeight: FontWeight.w600)),
            ),
            const SizedBox(width: 8),
            Text(
                item.ate != null
                    ? 'até ${DateFormat('dd/MM').format(item.ate!)}'
                    : (e.horario.length > 7 ? '' : e.horario),
                style: TextStyle(color: _textoFraco, fontSize: 13)),
          ]),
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
