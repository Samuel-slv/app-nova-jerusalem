import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../services/ao_vivo.dart';
import '../services/auth.dart';
import '../services/db.dart';
import '../services/evento_acoes.dart';
import '../services/recorrencia_db.dart';
import '../theme.dart';
import '../util/tempo.dart';
import '../widgets/comum.dart';
import '../widgets/evento_widgets.dart';
import 'admin/categorias_admin.dart';
import 'evento_form_screen.dart';

export '../widgets/evento_widgets.dart' show EventoCard, EventoDetalhes;

/// Agenda da congregação, do campo ou as duas juntas — calendário do mês com os eventos escritos dentro dos dias
/// (cor = tipo de culto) e visão da semana.
///
/// [gerenciar] = true só quando aberta pela Área da Liderança: mostra "Novo evento",
/// "Tipos e cores", editar e apagar. A parte pública é somente leitura.
/// Atualiza sozinha quando a liderança muda algo (tempo real).
class AgendaScreen extends StatefulWidget {
  final bool gerenciar;

  /// Só os eventos da nossa congregação, só os do campo, ou todos (painel)
  final AgendaDe de;
  const AgendaScreen({super.key, this.gerenciar = false, this.de = AgendaDe.todos});
  @override
  State<AgendaScreen> createState() => _AgendaScreenState();
}

enum AgendaDe {
  todos('Agenda e eventos'),
  congregacao('Agenda da Congregação'),
  campo('Agenda do Campo');

  final String titulo;
  const AgendaDe(this.titulo);
  bool mostra(Evento e) => this == todos || e.daCongregacao == (this == congregacao);
}

enum _Modo { mes, semana }

bool mesmoDia(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
DateTime soData(DateTime d) => DateTime(d.year, d.month, d.day);

class _AgendaScreenState extends State<AgendaScreen> {
  List<Categoria> _cats = [];
  final Map<String, List<Evento>> _porDia = {};
  final Set<int> _ocultas = {};
  DateTime _selecionado = hojeIgreja();
  DateTime _mes = DateTime(hojeIgreja().year, hojeIgreja().month);
  _Modo _modo = _Modo.mes; // computador: começa no mês
  _Modo _modoMobile = _Modo.semana; // celular: começa na faixa da semana
  /// Celular: false = lista a semana (ou o mês) inteira; true = só o dia tocado
  bool _soODia = false;
  List<Evento> _todos = [];
  bool _carregando = true;
  String? _erro;
  AoVivo? _aoVivo;

  bool get _podeGerenciar => widget.gerenciar && Auth.isAdmin.value;

  @override
  void initState() {
    super.initState();
    if (_podeGerenciar) {
      // Liderança: completa a agenda com as programações recorrentes (sem duplicar) antes de mostrar
      RecorrenciaDb.gerar().catchError((_) => 0).whenComplete(() => _carregar(silencioso: true));
    }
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
      var cats = await Db.categorias();
      final evs = (await Db.eventos(desde: DateTime.now().subtract(const Duration(days: 400))))
          .where(widget.de.mostra)
          .toList();
      if (widget.de != AgendaDe.todos) {
        final usadas = {for (final e in evs) e.categoriaId}; // legenda só com as cores desta agenda
        cats = cats.where((c) => usadas.contains(c.id)).toList();
      }
      _porDia.clear();
      for (final e in evs) {
        _porDia.putIfAbsent(chaveDia(e.data), () => []).add(e);
      }
      _todos = evs;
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
        _soODia = false;
        _selecionado = hojeIgreja();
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
    if (await apagarEvento(context, e)) _carregar(silencioso: true);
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
    // Celular (< 680 px): experiência própria. Computador/tablet: grade do mês da referência.
    final celular = MediaQuery.sizeOf(context).width < 680;
    return Scaffold(
      appBar: AppBar(title: Text(widget.de.titulo)),
      floatingActionButton: celular && _podeGerenciar && !_carregando
          ? FloatingActionButton.extended(
              onPressed: () => _novo(),
              icon: const Icon(Icons.add),
              label: const Text('Novo evento'),
            )
          : null,
      body: _carregando
          ? const Carregando()
          : _erro != null
              ? ErroView(mensagem: _erro!, onTentar: _carregar)
              : celular
                  ? RefreshIndicator(onRefresh: _carregar, child: _mobile())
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
            gradient: LinearGradient(colors: [Cores.principalEscuro, Cores.principal]),
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 8,
            spacing: 8,
            children: [
              Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.calendar_month, color: Colors.white),
                const SizedBox(width: 8),
                Text(widget.de.titulo,
                    style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700)),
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
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Cores.principal),
              ),
            ),
            SegmentedButton<_Modo>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                selectedBackgroundColor: Cores.principal,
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
          color: Cores.principal,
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
    final hoje = hojeIgreja();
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
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Cores.principal)),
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
              sel ? BoxDecoration(border: Border.all(color: Cores.principal, width: 2)) : null,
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
                    style: const TextStyle(fontSize: 11, color: Cores.principal, fontWeight: FontWeight.w600)),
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
                if (resto > 0) Text('+$resto', style: const TextStyle(fontSize: 9, color: Cores.principal)),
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
    final hoje = hojeIgreja();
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
                  style: const TextStyle(fontWeight: FontWeight.w700, color: Cores.principal),
                ),
              ),
              if (_podeGerenciar)
                IconButton(
                  tooltip: 'Novo evento neste dia',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.add_circle_outline, color: Cores.principal),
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
            EventoCard(
              evento: e,
              categoria: catPorId(_cats, e.categoriaId),
              jaPassou: e.jaPassou(agoraIgreja()),
              onTap: () => _detalhes(e),
            ),
        ];
  }

  // ================================================================== CELULAR (mobile-first)
  /// Tela do celular: resumo (hoje + próximos) → navegação semana/mês → filtros → cartões do dia.
  Widget _mobile() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
      children: [
        if (_podeGerenciar) _barraGerenciarMobile(),
        _resumoMobile(),
        const SizedBox(height: 14),
        _navegacaoMobile(),
        const SizedBox(height: 8),
        if (_modoMobile == _Modo.semana) _faixaSemana() else _miniMes(),
        const SizedBox(height: 10),
        _filtrosLinha(),
        ..._listaMobile(),
      ],
    );
  }

  Widget _barraGerenciarMobile() => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => const CategoriasAdmin()));
                _carregar(silencioso: true);
              },
              icon: const Icon(Icons.palette_outlined),
              label: const Text('Tipos e cores'),
            ),
          ),
        ]),
      );

  /// "Hoje" e "Próximos": responde rápido o que acontece hoje e o que vem a seguir.
  Widget _resumoMobile() {
    final agora = agoraIgreja();
    final hoje = hojeIgreja();
    final deHoje = _doDia(hoje);
    final proximos = _todos
        .where((e) => _visivel(e) && !e.jaPassou(agora) && !mesmoDia(e.data, hoje))
        .take(4)
        .toList();

    Widget linha(Evento e, {bool mostrarDia = false}) {
      final cor = catPorId(_cats, e.categoriaId)?.color ?? Colors.grey;
      final passou = e.jaPassou(agora);
      final quando = mostrarDia
          ? '${DateFormat("EEE, d/MM", 'pt_BR').format(e.data).replaceAll('.', '')} · ${e.horario}'
          : e.horario;
      return InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => _detalhes(e),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
            child: Row(children: [
              Container(width: 5, height: 36, decoration: BoxDecoration(color: cor, borderRadius: BorderRadius.circular(3))),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(e.titulo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: passou ? Colors.black45 : Colors.black87,
                        decoration: passou ? TextDecoration.lineThrough : null,
                      )),
                  Text(passou ? '$quando · já aconteceu' : quando,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, color: Colors.black54)),
                ]),
              ),
              const Icon(Icons.chevron_right, color: Colors.black26),
            ]),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 10, offset: const Offset(0, 2))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _tituloResumo(Icons.today, 'Hoje · ${DateFormat("EEEE, d 'de' MMMM", 'pt_BR').format(hoje)}'),
        if (deHoje.isEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 4, 4, 8),
            child: Text('Nenhuma programação hoje.', style: TextStyle(color: Colors.black54)),
          )
        else
          for (final e in deHoje) linha(e),
        const Divider(height: 18),
        _tituloResumo(Icons.upcoming_outlined, 'Próximos'),
        if (proximos.isEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 4, 4, 8),
            child: Text('Nenhum outro evento marcado por enquanto.', style: TextStyle(color: Colors.black54)),
          )
        else
          for (final e in proximos) linha(e, mostrarDia: true),
      ]),
    );
  }

  Widget _tituloResumo(IconData i, String t) => Semantics(
        header: true,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(children: [
            Icon(i, size: 18, color: Cores.principal),
            const SizedBox(width: 6),
            Expanded(
              child: Text(t,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800, color: Cores.principal, fontSize: 14)),
            ),
          ]),
        ),
      );

  /// Celular: tocar num dia mostra só ele; tocar de novo volta para a semana (ou o mês) inteira
  void _tocarDia(DateTime d) {
    final soltar = _soODia && mesmoDia(d, _selecionado);
    _escolherDia(d);
    setState(() => _soODia = !soltar);
  }

  void _moverMobile(int dir) => setState(() {
        _soODia = false;
        if (_modoMobile == _Modo.semana) {
          _selecionado = DateTime(_selecionado.year, _selecionado.month, _selecionado.day + 7 * dir);
          _mes = DateTime(_selecionado.year, _selecionado.month);
        } else {
          _mes = DateTime(_mes.year, _mes.month + dir);
          // mantém o dia escolhido dentro do mês exibido
          final ultimo = DateTime(_mes.year, _mes.month + 1, 0).day;
          _selecionado = DateTime(_mes.year, _mes.month, _selecionado.day > ultimo ? ultimo : _selecionado.day);
        }
      });

  /// ◀  título  ▶   [Hoje] [Semana/Mês]
  Widget _navegacaoMobile() {
    final titulo = _modoMobile == _Modo.semana
        ? () {
            final ini = inicioSemana(_selecionado);
            final fim = fimSemana(_selecionado);
            final f = DateFormat("d MMM", 'pt_BR');
            return '${f.format(ini)} – ${f.format(fim)}'.replaceAll('.', '');
          }()
        : DateFormat("MMMM 'de' y", 'pt_BR').format(_mes);
    return Row(children: [
      IconButton(
        tooltip: _modoMobile == _Modo.semana ? 'Semana anterior' : 'Mês anterior',
        iconSize: 28,
        onPressed: () => _moverMobile(-1),
        icon: const Icon(Icons.chevron_left, color: Cores.principal),
      ),
      Expanded(
        child: Text(
          titulo,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Cores.principal),
        ),
      ),
      IconButton(
        tooltip: _modoMobile == _Modo.semana ? 'Próxima semana' : 'Próximo mês',
        iconSize: 28,
        onPressed: () => _moverMobile(1),
        icon: const Icon(Icons.chevron_right, color: Cores.principal),
      ),
      TextButton(
        style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
        onPressed: _hoje,
        child: const Text('Hoje'),
      ),
      IconButton(
        tooltip: _modoMobile == _Modo.semana ? 'Ver o mês' : 'Ver a semana',
        onPressed: () => setState(() {
          _soODia = false;
          _modoMobile = _modoMobile == _Modo.semana ? _Modo.mes : _Modo.semana;
          _mes = DateTime(_selecionado.year, _selecionado.month);
        }),
        icon: Icon(_modoMobile == _Modo.semana ? Icons.calendar_month : Icons.view_week_outlined, color: Cores.principal),
      ),
    ]);
  }

  /// Pontinhos coloridos dos tipos de evento de um dia (máx. 3)
  Widget _pontos(List<Evento> evs, {Color? sobre}) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final e in evs.take(3))
            Container(
              width: 6,
              height: 6,
              margin: const EdgeInsets.symmetric(horizontal: 1.5),
              decoration: BoxDecoration(
                color: catPorId(_cats, e.categoriaId)?.color ?? Colors.grey,
                shape: BoxShape.circle,
                border: sobre != null ? Border.all(color: Colors.white, width: 1) : null,
              ),
            ),
        ],
      );

  /// Faixa da semana: 7 dias (dom–sáb). Arrastar para o lado troca de semana.
  Widget _faixaSemana() {
    final ini = inicioSemana(_selecionado);
    final hoje = hojeIgreja();
    const nomes = ['DOM', 'SEG', 'TER', 'QUA', 'QUI', 'SEX', 'SÁB'];
    return GestureDetector(
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v < -200) _moverMobile(1);
        if (v > 200) _moverMobile(-1);
      },
      child: Row(children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: () {
              final dia = DateTime(ini.year, ini.month, ini.day + i);
              final evs = _doDia(dia);
              final sel = _soODia && mesmoDia(dia, _selecionado);
              final ehHoje = mesmoDia(dia, hoje);
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Semantics(
                  button: true,
                  selected: sel,
                  label: '${DateFormat("EEEE, d 'de' MMMM", 'pt_BR').format(dia)}, '
                      '${evs.isEmpty ? 'sem eventos' : '${evs.length} evento(s)'}',
                  child: Material(
                    color: sel ? Cores.principal : Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => _tocarDia(dia),
                      child: Container(
                        height: 72,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: ehHoje && !sel ? Cores.dourado : Colors.black12,
                            width: ehHoje && !sel ? 2 : 1,
                          ),
                        ),
                        child: ExcludeSemantics(
                          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                            Text(nomes[i],
                                style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: sel ? Colors.white70 : Colors.black54)),
                            const SizedBox(height: 2),
                            Text('${dia.day}',
                                style: TextStyle(
                                    fontSize: 19,
                                    fontWeight: FontWeight.w800,
                                    color: sel ? Colors.white : Colors.black87)),
                            const SizedBox(height: 4),
                            SizedBox(height: 8, child: _pontos(evs, sobre: sel ? Colors.white : null)),
                          ]),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }(),
          ),
      ]),
    );
  }

  /// Mês compacto: só números e pontinhos (sem textos espremidos).
  Widget _miniMes() {
    final primeiro = DateTime(_mes.year, _mes.month, 1);
    final inicio = DateTime(primeiro.year, primeiro.month, primeiro.day - (primeiro.weekday % 7));
    final hoje = hojeIgreja();
    const nomes = ['D', 'S', 'T', 'Q', 'Q', 'S', 'S'];
    final ultimoDia = DateTime(_mes.year, _mes.month + 1, 0);
    final semanas = ((ultimoDia.difference(inicio).inDays) ~/ 7) + 1;
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 8, 6, 6),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
      child: Column(children: [
        Row(children: [
          for (final n in nomes)
            Expanded(
              child: Text(n,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: Cores.principal)),
            ),
        ]),
        const SizedBox(height: 4),
        for (var w = 0; w < semanas; w++)
          Row(children: [
            for (var d = 0; d < 7; d++)
              Expanded(
                child: () {
                  final dia = DateTime(inicio.year, inicio.month, inicio.day + w * 7 + d);
                  final doMes = dia.month == _mes.month;
                  final evs = doMes ? _doDia(dia) : const <Evento>[];
                  final sel = _soODia && mesmoDia(dia, _selecionado);
                  final ehHoje = mesmoDia(dia, hoje);
                  return Semantics(
                    button: doMes,
                    selected: sel,
                    label: doMes
                        ? '${DateFormat("d 'de' MMMM", 'pt_BR').format(dia)}, '
                            '${evs.isEmpty ? 'sem eventos' : '${evs.length} evento(s)'}'
                        : null,
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: doMes ? () => _tocarDia(dia) : null,
                      child: SizedBox(
                        height: 48,
                        child: ExcludeSemantics(
                          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                            Container(
                              width: 30,
                              height: 30,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: sel ? Cores.principal : null,
                                shape: BoxShape.circle,
                                border: ehHoje && !sel ? Border.all(color: Cores.dourado, width: 2) : null,
                              ),
                              child: Text(doMes ? '${dia.day}' : '',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: sel || ehHoje ? FontWeight.w800 : FontWeight.w500,
                                    color: sel ? Colors.white : Colors.black87,
                                  )),
                            ),
                            const SizedBox(height: 2),
                            SizedBox(height: 6, child: _pontos(evs)),
                          ]),
                        ),
                      ),
                    ),
                  );
                }(),
              ),
          ]),
      ]),
    );
  }

  /// Filtros por tipo numa só linha rolável (não quebra em várias linhas no celular).
  Widget _filtrosLinha() {
    if (_cats.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final c in _cats)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: FilterChip(
                selected: !_ocultas.contains(c.id),
                showCheckmark: false,
                selectedColor: c.color.withValues(alpha: 0.15),
                avatar: CircleAvatar(backgroundColor: c.color, radius: 7),
                label: Text(c.nome, style: const TextStyle(fontSize: 13)),
                tooltip: 'Mostrar ou esconder ${c.nome}',
                onSelected: (v) => setState(() {
                  if (v) {
                    _ocultas.remove(c.id);
                  } else {
                    _ocultas.add(c.id);
                  }
                }),
              ),
            ),
        ],
      ),
    );
  }

  /// Lista embaixo do calendário: a semana (ou o mês) inteira, dia por dia; ou só o dia tocado.
  List<Widget> _listaMobile() {
    final semana = _modoMobile == _Modo.semana;
    if (_soODia) {
      final evs = _doDia(_selecionado);
      return [
        ..._blocoDia(_selecionado, evs),
        if (evs.isEmpty) const Vazio(texto: 'Nenhum evento marcado neste dia.', icone: Icons.event_busy),
        Center(
          child: TextButton.icon(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => setState(() => _soODia = false),
            icon: const Icon(Icons.list),
            label: Text(semana ? 'Ver a semana toda' : 'Ver o mês todo'),
          ),
        ),
      ];
    }
    final ini = semana ? inicioSemana(_selecionado) : DateTime(_mes.year, _mes.month);
    final fim = semana ? fimSemana(_selecionado) : DateTime(_mes.year, _mes.month + 1, 0);
    final dias = <DateTime>[
      for (var d = ini; !d.isAfter(fim); d = DateTime(d.year, d.month, d.day + 1))
        if (_doDia(d).isNotEmpty) d
    ];
    if (dias.isEmpty) {
      return [
        const SizedBox(height: 12),
        Vazio(texto: 'Nenhum evento marcado ${semana ? 'nesta semana' : 'neste mês'}.', icone: Icons.event_busy),
      ];
    }
    // na semana ou no mês atual, os dias que já acabaram ficam recolhidos no fim
    final hoje = hojeIgreja();
    final atual = !hoje.isBefore(ini) && !hoje.isAfter(fim);
    final passados = atual ? dias.where((d) => d.isBefore(hoje)).toList() : const <DateTime>[];
    return [
      for (final d in dias)
        if (!passados.contains(d)) ..._blocoDia(d, _doDia(d)),
      if (passados.isNotEmpty)
        ExpansionTile(
          key: PageStorageKey('passados-${chaveDia(ini)}-$semana'),
          shape: const Border(),
          tilePadding: const EdgeInsets.symmetric(horizontal: 4),
          leading: const Icon(Icons.history, color: Colors.black54),
          title: const Text('Dias que já passaram',
              style: TextStyle(fontWeight: FontWeight.w600, color: Colors.black87, fontSize: 15)),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          children: [for (final d in passados) ..._blocoDia(d, _doDia(d))],
        ),
    ];
  }

  /// Um dia da lista: data e os cartões dos eventos
  List<Widget> _blocoDia(DateTime dia, List<Evento> evs) {
    final agora = agoraIgreja();
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
        child: Row(children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                DateFormat("EEEE, d 'de' MMMM", 'pt_BR').format(dia),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Cores.principal),
              ),
            ),
          ),
          if (_podeGerenciar)
            IconButton(
              tooltip: 'Novo evento neste dia',
              onPressed: () => _novo(dia),
              icon: const Icon(Icons.add_circle_outline, color: Cores.principal),
            ),
        ]),
      ),
      for (final e in evs)
        EventoCard(
          evento: e,
          categoria: catPorId(_cats, e.categoriaId),
          jaPassou: e.jaPassou(agora),
          onTap: () => _detalhes(e),
        ),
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
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1.1, color: Cores.principal),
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
        EventoCard(
              evento: e,
              categoria: catPorId(_cats, e.categoriaId),
              jaPassou: e.jaPassou(agoraIgreja()),
              onTap: () => _detalhes(e),
            ),
    ];
  }
}
