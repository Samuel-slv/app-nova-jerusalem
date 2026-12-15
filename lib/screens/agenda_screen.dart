import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../services/ao_vivo.dart';
import '../services/auth.dart';
import '../services/db.dart';
import '../theme.dart';
import '../widgets/comum.dart';
import '../widgets/evento_widgets.dart';
import 'admin/categorias_admin.dart';
import 'evento_form_screen.dart';

export '../widgets/evento_widgets.dart' show EventoCard, EventoDetalhes;

/// Agenda do Campo — calendário do mês com os eventos escritos dentro dos dias
/// (cor = tipo de culto) e visão da semana.
///
/// [gerenciar] = true só quando aberta pela Área da Liderança: mostra "Novo evento",
/// "Tipos e cores", editar e apagar. A parte pública é somente leitura.
/// Atualiza sozinha quando a liderança muda algo (tempo real).
class AgendaScreen extends StatefulWidget {
  final bool gerenciar;
  const AgendaScreen({super.key, this.gerenciar = false});
  @override
  State<AgendaScreen> createState() => _AgendaScreenState();
}

enum _Modo { mes, semana }

bool mesmoDia(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
DateTime soData(DateTime d) => DateTime(d.year, d.month, d.day);

class _AgendaScreenState extends State<AgendaScreen> {
  List<Categoria> _cats = [];
  final Map<String, List<Evento>> _porDia = {};
  final Set<int> _ocultas = {};
  DateTime _selecionado = soData(DateTime.now());
  DateTime _mes = DateTime(DateTime.now().year, DateTime.now().month);
  _Modo _modo = _Modo.mes;
  bool _carregando = true;
  String? _erro;
  AoVivo? _aoVivo;

  bool get _podeGerenciar => widget.gerenciar && Auth.isAdmin.value;

  @override
  void initState() {
    super.initState();
    _carregar();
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

  // ------------------------------------------------------------------ navegação
  void _anterior() => setState(() {
        if (_modo == _Modo.mes) {
          _mes = DateTime(_mes.year, _mes.month - 1);
        } else {
          _selecionado = _selecionado.subtract(const Duration(days: 7));
          _mes = DateTime(_selecionado.year, _selecionado.month);
        }
      });

  void _proximo() => setState(() {
        if (_modo == _Modo.mes) {
          _mes = DateTime(_mes.year, _mes.month + 1);
        } else {
          _selecionado = _selecionado.add(const Duration(days: 7));
          _mes = DateTime(_selecionado.year, _selecionado.month);
        }
      });

  void _hoje() => setState(() {
        _selecionado = soData(DateTime.now());
        _mes = DateTime(_selecionado.year, _selecionado.month);
      });

  void _escolherDia(DateTime d) => setState(() {
        _selecionado = d;
        if (d.month != _mes.month || d.year != _mes.year) _mes = DateTime(d.year, d.month);
      });

  // ------------------------------------------------------------------ ações da liderança
  Future<void> _novo([DateTime? dia]) async {
    if (_cats.isEmpty) {
      mostrarMsg(context, 'Cadastre primeiro os tipos de evento (botão "Tipos e cores").');
      return;
    }
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => EventoFormScreen(categorias: _cats, dataInicial: dia ?? _selecionado)),
    );
    if (ok == true) _carregar(silencioso: true);
  }

  Future<void> _editar(Evento e) async {
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => EventoFormScreen(categorias: _cats, dataInicial: e.data, evento: e)),
    );
    if (ok == true) _carregar(silencioso: true);
  }

  Future<void> _apagar(Evento e) async {
    if (!await confirmar(context, 'Apagar "${e.titulo}" do dia ${DateFormat('dd/MM/yyyy').format(e.data)}?')) return;
    try {
      await Db.apagar('eventos', e.id);
      _carregar(silencioso: true);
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
        gerenciar: widget.gerenciar,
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

  // ------------------------------------------------------------------ tela
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.gerenciar ? 'Agenda e eventos' : 'Agenda do Campo')),
      body: _carregando
          ? const Carregando()
          : _erro != null
              ? ErroView(mensagem: _erro!, onTentar: _carregar)
              : RefreshIndicator(
                  onRefresh: _carregar,
                  child: LayoutBuilder(
                    builder: (context, c) => Centralizado(
                      max: 1100,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(10, 12, 10, 40),
                        children: [
                          _painel(c.maxWidth),
                          const SizedBox(height: 12),
                          _legenda(),
                          if (_modo == _Modo.mes) ..._listaDoDia(),
                        ],
                      ),
                    ),
                  ),
                ),
    );
  }

  /// Cartão principal (como na referência): faixa de título + controles + calendário
  Widget _painel(double largura) {
    final larguraUtil = largura > 1100 ? 1080.0 : largura - 20;
    final largo = larguraUtil >= 680; // computador/tablet: eventos escritos dentro dos dias
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 12, offset: const Offset(0, 3))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Faixa de título
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          decoration: const BoxDecoration(
            gradient: LinearGradient(colors: [Cores.azulEscuro, Cores.azul]),
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 8,
            spacing: 8,
            children: [
              const Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.calendar_month, color: Colors.white),
                SizedBox(width: 8),
                Text('Agenda do Campo',
                    style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700)),
              ]),
              if (_podeGerenciar)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white70),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: () async {
                      await Navigator.push(context, MaterialPageRoute(builder: (_) => const CategoriasAdmin()));
                      _carregar(silencioso: true);
                    },
                    icon: const Icon(Icons.palette_outlined, size: 18),
                    label: const Text('Tipos e cores'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Cores.dourado,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: () => _novo(),
                    icon: const Icon(Icons.add),
                    label: const Text('Novo evento', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ]),
            ],
          ),
        ),
        // Controles: ◀ ▶ Hoje | título | Mês/Semana
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
          child: Row(children: [
            _botaoNav(Icons.chevron_left, 'Anterior', _anterior),
            const SizedBox(width: 4),
            _botaoNav(Icons.chevron_right, 'Próximo', _proximo),
            const SizedBox(width: 6),
            TextButton(onPressed: _hoje, child: const Text('Hoje')),
            Expanded(
              child: Text(
                _tituloPeriodo(),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Cores.azul),
              ),
            ),
            SegmentedButton<_Modo>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                selectedBackgroundColor: Cores.azul,
                selectedForegroundColor: Colors.white,
              ),
              segments: const [
                ButtonSegment(value: _Modo.mes, label: Text('Mês')),
                ButtonSegment(value: _Modo.semana, label: Text('Semana')),
              ],
              selected: {_modo},
              onSelectionChanged: (s) => setState(() => _modo = s.first),
            ),
          ]),
        ),
        if (_modo == _Modo.mes) _gradeMes(largo) else _semana(),
        const SizedBox(height: 8),
      ]),
    );
  }

  Widget _botaoNav(IconData i, String dica, VoidCallback onTap) => Tooltip(
        message: dica,
        child: Material(
          color: Cores.azul,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onTap,
            child: Padding(padding: const EdgeInsets.all(6), child: Icon(i, color: Colors.white, size: 22)),
          ),
        ),
      );

  String _tituloPeriodo() {
    if (_modo == _Modo.mes) return DateFormat("MMMM 'de' y", 'pt_BR').format(_mes);
    final ini = _selecionado.subtract(Duration(days: _selecionado.weekday % 7));
    final fim = ini.add(const Duration(days: 6));
    final f = DateFormat("d 'de' MMM", 'pt_BR');
    return '${f.format(ini)} – ${f.format(fim)}';
  }

  // ------------------------------------------------------------------ mês
  Widget _gradeMes(bool largo) {
    final primeiro = DateTime(_mes.year, _mes.month, 1);
    final inicio = primeiro.subtract(Duration(days: primeiro.weekday % 7)); // começa no domingo
    final hoje = soData(DateTime.now());
    const nomes = ['dom.', 'seg.', 'ter.', 'qua.', 'qui.', 'sex.', 'sáb.'];
    final borda = BorderSide(color: Colors.black.withValues(alpha: 0.10));

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(children: [
        Row(children: [
          for (final n in nomes)
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(border: Border(top: borda, bottom: borda)),
                child: Text(n,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Cores.azul)),
              ),
            ),
        ]),
        for (var semana = 0; semana < 6; semana++)
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var d = 0; d < 7; d++)
              Expanded(
                child: _celula(
                  DateTime(inicio.year, inicio.month, inicio.day + semana * 7 + d),
                  hoje,
                  largo,
                  borda,
                ),
              ),
          ]),
      ]),
    );
  }

  Widget _celula(DateTime dia, DateTime hoje, bool largo, BorderSide borda) {
    final eventos = _doDia(dia);
    final doMes = dia.month == _mes.month;
    final ehHoje = mesmoDia(dia, hoje);
    final sel = mesmoDia(dia, _selecionado);
    final altura = largo ? 104.0 : 62.0;
    final maxChips = largo ? 3 : 3;
    final mostrar = eventos.take(maxChips).toList();
    final resto = eventos.length - mostrar.length;
    final rotulo = DateFormat("EEEE, d 'de' MMMM", 'pt_BR').format(dia);

    return Semantics(
      button: true,
      selected: sel,
      label: '$rotulo, ${eventos.isEmpty ? 'sem eventos' : '${eventos.length} evento(s)'}',
      child: InkWell(
        onTap: () => _escolherDia(dia),
        child: Container(
          height: altura,
          decoration: BoxDecoration(
            color: ehHoje ? const Color(0xFFF7EBD0) : (doMes ? Colors.white : const Color(0xFFF6F7F9)),
            border: Border(right: borda, bottom: borda, left: dia.weekday == DateTime.sunday ? borda : BorderSide.none),
          ),
          foregroundDecoration:
              sel ? BoxDecoration(border: Border.all(color: Cores.azul, width: 2)) : null,
          padding: const EdgeInsets.fromLTRB(3, 3, 3, 2),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('${dia.day}',
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: largo ? 14 : 12,
                  fontWeight: ehHoje ? FontWeight.w800 : FontWeight.w500,
                  color: doMes ? Colors.black87 : Colors.black38,
                )),
            const SizedBox(height: 2),
            if (largo) ...[
              for (final e in mostrar) _chip(e),
              if (resto > 0)
                Text('+$resto mais',
                    style: const TextStyle(fontSize: 11, color: Cores.azul, fontWeight: FontWeight.w600)),
            ] else
              Wrap(spacing: 2, runSpacing: 2, children: [
                for (final e in mostrar)
                  Container(
                    width: 12,
                    height: 6,
                    decoration: BoxDecoration(
                      color: catPorId(_cats, e.categoriaId)?.color ?? Colors.grey,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                if (resto > 0) Text('+$resto', style: const TextStyle(fontSize: 9, color: Cores.azul)),
              ]),
          ]),
        ),
      ),
    );
  }

  /// Evento escrito dentro do dia: "19h - Culto Geral", na cor do tipo
  Widget _chip(Evento e) {
    final cor = catPorId(_cats, e.categoriaId)?.color ?? Colors.grey;
    final hora = e.horaInicio == null ? '' : '${horaBonita(e.horaInicio)} - ';
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: cor,
        borderRadius: BorderRadius.circular(4),
        child: InkWell(
          borderRadius: BorderRadius.circular(4),
          onTap: () {
            _escolherDia(e.data);
            _detalhes(e);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
            child: Text('$hora${e.titulo}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------------ semana
  Widget _semana() {
    final ini = _selecionado.subtract(Duration(days: _selecionado.weekday % 7));
    final hoje = soData(DateTime.now());
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (var i = 0; i < 7; i++) ..._diaDaSemana(DateTime(ini.year, ini.month, ini.day + i), hoje),
    ]);
  }


  List<Widget> _diaDaSemana(DateTime dia, DateTime hoje) {
        final evs = _doDia(dia);
        final ehHoje = mesmoDia(dia, hoje);
        return [
          Container(
            margin: const EdgeInsets.fromLTRB(8, 8, 8, 4),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: ehHoje ? const Color(0xFFF7EBD0) : const Color(0xFFF1F4F9),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(children: [
              Expanded(
                child: Text(
                  DateFormat("EEEE, d 'de' MMMM", 'pt_BR').format(dia) + (ehHoje ? ' · hoje' : ''),
                  style: const TextStyle(fontWeight: FontWeight.w700, color: Cores.azul),
                ),
              ),
              if (_podeGerenciar)
                IconButton(
                  tooltip: 'Novo evento neste dia',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.add_circle_outline, color: Cores.azul),
                  onPressed: () => _novo(dia),
                ),
            ]),
          ),
          if (evs.isEmpty)
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 2, 8, 6),
              child: Text('Sem eventos', style: TextStyle(color: Colors.black54)),
            ),
          for (final e in evs)
            EventoCard(evento: e, categoria: catPorId(_cats, e.categoriaId), onTap: () => _detalhes(e)),
        ];
  }

  // ------------------------------------------------------------------ legenda + lista do dia
  Widget _legenda() {
    if (_cats.isEmpty) return const SizedBox.shrink();
    return Wrap(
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
            tooltip: 'Mostrar ou esconder ${c.nome}',
            onSelected: (v) => setState(() {
              if (v) {
                _ocultas.remove(c.id);
              } else {
                _ocultas.add(c.id);
              }
            }),
          ),
      ],
    );
  }

  List<Widget> _listaDoDia() {
    final evs = _doDia(_selecionado);
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 4, 6),
        child: Row(children: [
          Expanded(
            child: Text(
              DateFormat("EEEE, d 'de' MMMM", 'pt_BR').format(_selecionado).toUpperCase(),
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1.1, color: Cores.azul),
            ),
          ),
          if (_podeGerenciar)
            TextButton.icon(
              onPressed: () => _novo(_selecionado),
              icon: const Icon(Icons.add),
              label: const Text('Evento neste dia'),
            ),
        ]),
      ),
      if (evs.isEmpty) const Vazio(texto: 'Nenhum evento marcado neste dia.', icone: Icons.event_busy),
      for (final e in evs)
        EventoCard(evento: e, categoria: catPorId(_cats, e.categoriaId), onTap: () => _detalhes(e)),
    ];
  }
}
