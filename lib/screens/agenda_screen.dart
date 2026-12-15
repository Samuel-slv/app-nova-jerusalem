import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:table_calendar/table_calendar.dart';

import '../models.dart';
import '../services/ao_vivo.dart';
import '../services/auth.dart';
import '../services/db.dart';
import '../theme.dart';
import '../widgets/comum.dart';
import 'evento_form_screen.dart';

/// Agenda do Campo: calendário colorido por tipo de culto/evento.
/// Todos podem ver. Só a liderança (lista de acesso) marca, edita e apaga.
class AgendaScreen extends StatefulWidget {
  const AgendaScreen({super.key});
  @override
  State<AgendaScreen> createState() => _AgendaScreenState();
}

class _AgendaScreenState extends State<AgendaScreen> {
  List<Categoria> _cats = [];
  List<Evento> _todos = [];
  final Map<String, List<Evento>> _porDia = {};
  final Set<int> _ocultas = {};
  DateTime _focado = DateTime.now();
  DateTime _selecionado = DateTime.now();
  bool _carregando = true;
  bool _listaDoMes = false;
  String? _erro;

  AoVivo? _aoVivo;

  @override
  void initState() {
    super.initState();
    _carregar();
    // Atualiza sozinho quando a liderança marca, edita ou apaga um evento
    _aoVivo = AoVivo(['eventos', 'categorias'], () => _carregar(silencioso: true));
  }

  @override
  void dispose() {
    _aoVivo?.parar();
    super.dispose();
  }

  Future<void> _carregar({bool silencioso = false}) async {
    if (!silencioso) {
      setState(() {
        _carregando = true;
        _erro = null;
      });
    }
    try {
      final cats = await Db.categorias();
      final evs = await Db.eventos(desde: DateTime.now().subtract(const Duration(days: 400)));
      _porDia.clear();
      for (final e in evs) {
        _porDia.putIfAbsent(chaveDia(e.data), () => []).add(e);
      }
      if (!mounted) return;
      setState(() {
        _cats = cats;
        _todos = evs;
        _carregando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = '$e';
        _carregando = false;
      });
    }
  }

  bool _visivel(Evento e) => e.categoriaId == null || !_ocultas.contains(e.categoriaId);

  List<Evento> _doDia(DateTime d) => (_porDia[chaveDia(d)] ?? const <Evento>[]).where(_visivel).toList();

  Future<void> _novo() async {
    if (_cats.isEmpty) {
      mostrarMsg(context, 'Cadastre primeiro os tipos de evento (Área da liderança > Tipos e cores).');
      return;
    }
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => EventoFormScreen(categorias: _cats, dataInicial: _selecionado),
      ),
    );
    if (ok == true) _carregar();
  }

  Future<void> _editar(Evento e) async {
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => EventoFormScreen(categorias: _cats, dataInicial: e.data, evento: e),
      ),
    );
    if (ok == true) _carregar();
  }

  Future<void> _apagar(Evento e) async {
    if (!await confirmar(context, 'Apagar "${e.titulo}" do dia ${DateFormat('dd/MM/yyyy').format(e.data)}?')) return;
    try {
      await Db.apagar('eventos', e.id);
      _carregar();
    } catch (err) {
      if (mounted) mostrarMsg(context, 'Erro ao apagar: $err');
    }
  }

  void _detalhes(Evento e) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => EventoDetalhes(
        evento: e,
        categoria: catPorId(_cats, e.categoriaId),
        onEditar: () {
          Navigator.pop(ctx);
          _editar(e);
        },
        onApagar: () {
          Navigator.pop(ctx);
          _apagar(e);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Agenda do Campo'),
        actions: [
          IconButton(
            tooltip: _listaDoMes ? 'Ver o dia selecionado' : 'Ver todos do mês',
            icon: Icon(_listaDoMes ? Icons.today : Icons.view_list),
            onPressed: () => setState(() => _listaDoMes = !_listaDoMes),
          ),
          IconButton(tooltip: 'Atualizar', icon: const Icon(Icons.refresh), onPressed: _carregar),
        ],
      ),
      floatingActionButton: ValueListenableBuilder<bool>(
        valueListenable: Auth.isAdmin,
        builder: (context, admin, _) => admin
            ? FloatingActionButton.extended(
                onPressed: _novo,
                icon: const Icon(Icons.add),
                label: const Text('Marcar evento'),
              )
            : const SizedBox.shrink(),
      ),
      body: _carregando
          ? const Carregando()
          : _erro != null
              ? ErroView(mensagem: _erro!, onTentar: _carregar)
              : _corpo(),
    );
  }

  Widget _corpo() {
    final lista = _listaDoMes
        ? _todos
            .where((e) => e.data.year == _focado.year && e.data.month == _focado.month && _visivel(e))
            .toList()
        : _doDia(_selecionado);
    final titulo = _listaDoMes
        ? 'Eventos de ${DateFormat('MMMM y', 'pt_BR').format(_focado)}'
        : DateFormat("EEEE, d 'de' MMMM", 'pt_BR').format(_selecionado);

    return RefreshIndicator(
      onRefresh: _carregar,
      child: Centralizado(
        max: 720,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 100),
          children: [
            Card(
              margin: const EdgeInsets.fromLTRB(12, 12, 12, 8),
              color: Colors.white,
              surfaceTintColor: Colors.white,
              child: Padding(padding: const EdgeInsets.only(bottom: 8), child: _calendario()),
            ),
            _legenda(),
            Secao(titulo),
            if (lista.isEmpty)
              const Vazio(texto: 'Nenhum evento marcado.', icone: Icons.event_busy),
            for (final e in lista)
              EventoCard(
                evento: e,
                categoria: catPorId(_cats, e.categoriaId),
                mostrarData: _listaDoMes,
                onTap: () => _detalhes(e),
              ),
          ],
        ),
      ),
    );
  }

  Widget _calendario() {
    return TableCalendar<Evento>(
      locale: 'pt_BR',
      firstDay: DateTime.utc(2020, 1, 1),
      lastDay: DateTime.utc(2040, 12, 31),
      focusedDay: _focado,
      selectedDayPredicate: (d) => isSameDay(d, _selecionado),
      startingDayOfWeek: StartingDayOfWeek.sunday,
      availableCalendarFormats: const {CalendarFormat.month: 'Mês'},
      eventLoader: _doDia,
      onDaySelected: (sel, foc) => setState(() {
        _selecionado = sel;
        _focado = foc;
        _listaDoMes = false;
      }),
      onPageChanged: (foc) => setState(() => _focado = foc),
      headerStyle: const HeaderStyle(
        formatButtonVisible: false,
        titleCentered: true,
        titleTextStyle: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
      ),
      daysOfWeekStyle: const DaysOfWeekStyle(
        weekendStyle: TextStyle(color: Cores.azul, fontWeight: FontWeight.w600),
      ),
      calendarStyle: CalendarStyle(
        outsideDaysVisible: false,
        todayDecoration: BoxDecoration(color: Cores.dourado.withValues(alpha: 0.35), shape: BoxShape.circle),
        todayTextStyle: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
        selectedDecoration: const BoxDecoration(color: Cores.azul, shape: BoxShape.circle),
      ),
      calendarBuilders: CalendarBuilders<Evento>(
        markerBuilder: (context, day, eventos) {
          if (eventos.isEmpty) return null;
          return Positioned(
            bottom: 4,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final e in eventos.take(4))
                  Container(
                    width: 7,
                    height: 7,
                    margin: const EdgeInsets.symmetric(horizontal: 1),
                    decoration: BoxDecoration(
                      color: catPorId(_cats, e.categoriaId)?.color ?? Colors.grey,
                      shape: BoxShape.circle,
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// Legenda de cores. Tocar num tipo esconde/mostra no calendário.
  Widget _legenda() {
    if (_cats.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final c in _cats)
            FilterChip(
              selected: !_ocultas.contains(c.id),
              showCheckmark: false,
              selectedColor: c.color.withValues(alpha: 0.15),
              avatar: CircleAvatar(backgroundColor: c.color, radius: 7),
              label: Text(c.nome, style: const TextStyle(fontSize: 12)),
              onSelected: (v) => setState(() {
                if (v) {
                  _ocultas.remove(c.id);
                } else {
                  _ocultas.add(c.id);
                }
              }),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------

class EventoCard extends StatelessWidget {
  final Evento evento;
  final Categoria? categoria;
  final bool mostrarData;
  final VoidCallback onTap;
  const EventoCard({
    super.key,
    required this.evento,
    required this.categoria,
    required this.onTap,
    this.mostrarData = false,
  });

  @override
  Widget build(BuildContext context) {
    final cor = categoria?.color ?? Colors.grey;
    final linha2 = [
      if (mostrarData) DateFormat("EEE dd/MM", 'pt_BR').format(evento.data),
      evento.horario,
      if (evento.local != null) evento.local!,
    ].join(' · ');
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      color: Colors.white,
      surfaceTintColor: Colors.white,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(width: 6, color: cor),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(evento.titulo, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  if (categoria != null && categoria!.nome != evento.titulo)
                    Text(categoria!.nome, style: TextStyle(color: cor, fontSize: 12, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(linha2, style: const TextStyle(color: Colors.black54)),
                ]),
              ),
            ),
            const Padding(padding: EdgeInsets.only(right: 8), child: Icon(Icons.chevron_right, color: Colors.black26)),
          ]),
        ),
      ),
    );
  }
}

class EventoDetalhes extends StatelessWidget {
  final Evento evento;
  final Categoria? categoria;
  final VoidCallback onEditar;
  final VoidCallback onApagar;
  const EventoDetalhes({
    super.key,
    required this.evento,
    required this.categoria,
    required this.onEditar,
    required this.onApagar,
  });

  String _linkGoogleAgenda() {
    final f = DateFormat("yyyyMMdd'T'HHmmss");
    String datas;
    final ini = horaDeTexto(evento.horaInicio);
    if (ini == null) {
      final d1 = DateFormat('yyyyMMdd').format(evento.data);
      final d2 = DateFormat('yyyyMMdd').format(evento.data.add(const Duration(days: 1)));
      datas = '$d1/$d2';
    } else {
      final a = DateTime(evento.data.year, evento.data.month, evento.data.day, ini.hour, ini.minute);
      final fimT = horaDeTexto(evento.horaFim);
      final b = fimT == null
          ? a.add(const Duration(hours: 2))
          : DateTime(evento.data.year, evento.data.month, evento.data.day, fimT.hour, fimT.minute);
      datas = '${f.format(a)}/${f.format(b)}';
    }
    final q = {
      'action': 'TEMPLATE',
      'text': evento.titulo,
      'dates': datas,
      'ctz': 'America/Sao_Paulo',
      'details': evento.descricao ?? (categoria?.nome ?? ''),
      'location': evento.local ?? '',
    };
    return Uri.https('calendar.google.com', '/calendar/render', q).toString();
  }

  String _textoCompartilhar() {
    final data = DateFormat("EEEE, dd/MM/yyyy", 'pt_BR').format(evento.data);
    return '📅 *${evento.titulo}*\n$data · ${evento.horario}'
        '${evento.local != null ? '\n📍 ${evento.local}' : ''}'
        '${evento.descricao != null ? '\n\n${evento.descricao}' : ''}';
  }

  @override
  Widget build(BuildContext context) {
    final cor = categoria?.color ?? Colors.grey;
    final data = DateFormat("EEEE, d 'de' MMMM 'de' y", 'pt_BR').format(evento.data);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (categoria != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: cor.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(20)),
              child: Text(categoria!.nome, style: TextStyle(color: cor, fontWeight: FontWeight.w700, fontSize: 12)),
            ),
          const SizedBox(height: 10),
          Text(evento.titulo, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          _linha(Icons.event, data),
          _linha(Icons.access_time, evento.horario),
          if (evento.local != null) _linha(Icons.place_outlined, evento.local!),
          if (evento.descricao != null) ...[
            const SizedBox(height: 8),
            Text(evento.descricao!, style: const TextStyle(fontSize: 15)),
          ],
          const SizedBox(height: 20),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(
              onPressed: () => abrirLink(context, _linkGoogleAgenda()),
              icon: const Icon(Icons.event_available),
              label: const Text('Salvar na minha agenda'),
            ),
            OutlinedButton.icon(
              onPressed: () => abrirLink(context, linkCompartilharWhatsapp(_textoCompartilhar())),
              icon: const Icon(Icons.share),
              label: const Text('Enviar no WhatsApp'),
            ),
          ]),
          ValueListenableBuilder<bool>(
            valueListenable: Auth.isAdmin,
            builder: (context, admin, _) => !admin
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Row(children: [
                      TextButton.icon(onPressed: onEditar, icon: const Icon(Icons.edit), label: const Text('Editar')),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: onApagar,
                        icon: const Icon(Icons.delete_outline, color: Color(0xFFC62828)),
                        label: const Text('Apagar', style: TextStyle(color: Color(0xFFC62828))),
                      ),
                    ]),
                  ),
          ),
        ]),
      ),
    );
  }

  Widget _linha(IconData i, String t) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(children: [
          Icon(i, size: 20, color: Colors.black54),
          const SizedBox(width: 10),
          Expanded(child: Text(t, style: const TextStyle(fontSize: 15))),
        ]),
      );
}
