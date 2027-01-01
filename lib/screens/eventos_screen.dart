import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../services/ao_vivo.dart';
import '../services/db.dart';
import '../theme.dart';
import '../util/tempo.dart';
import '../widgets/comum.dart';
import '../widgets/eventos_destaque.dart';
import 'agenda_screen.dart';

/// Página pública de eventos (somente leitura).
/// Barra superior com abas: "Cultos desta semana" + um mês por aba (12 meses a partir do atual).
/// Atualiza sozinha quando a liderança muda a agenda (tempo real).
class EventosScreen extends StatefulWidget {
  const EventosScreen({super.key});
  @override
  State<EventosScreen> createState() => _EventosScreenState();
}

class _EventosScreenState extends State<EventosScreen> {
  static const _qtdMeses = 12;
  List<Evento>? _eventos;
  List<Categoria> _cats = [];
  String? _erro;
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
      final hoje = hojeIgreja();
      // desde o início do mês atual ou da semana atual (o que vier antes)
      final inicioMes = DateTime(hoje.year, hoje.month, 1);
      final iniSemana = inicioSemana(hoje);
      final desde = iniSemana.isBefore(inicioMes) ? iniSemana : inicioMes;
      final evs = await Db.eventos(desde: desde);
      final cats = await Db.categorias();
      if (!mounted) return;
      setState(() {
        _eventos = evs;
        _cats = cats;
        _erro = null;
      });
    } catch (e) {
      if (mounted) setState(() => _erro = '$e');
    }
  }

  List<DateTime> get _meses {
    final h = hojeIgreja();
    return [for (var i = 0; i < _qtdMeses; i++) DateTime(h.year, h.month + i, 1)];
  }

  String _nomeMes(DateTime m) {
    final nome = DateFormat('MMMM', 'pt_BR').format(m);
    final cap = nome.isEmpty ? nome : nome[0].toUpperCase() + nome.substring(1);
    return m.year == hojeIgreja().year ? cap : '$cap ${m.year}';
  }

  @override
  Widget build(BuildContext context) {
    final meses = _meses;
    return DefaultTabController(
      length: 1 + meses.length,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Eventos'),
          actions: [
            IconButton(
              tooltip: 'Ver no calendário',
              icon: const Icon(Icons.calendar_month),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AgendaScreen())),
            ),
          ],
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Cores.dourado,
            indicatorWeight: 3,
            labelStyle: const TextStyle(fontWeight: FontWeight.w700),
            tabs: [
              const Tab(icon: Icon(Icons.church_outlined, size: 18), iconMargin: EdgeInsets.zero, text: 'Cultos desta semana'),
              for (final m in meses) Tab(text: _nomeMes(m)),
            ],
          ),
        ),
        body: _erro != null
            ? ErroView(mensagem: _erro!, onTentar: _carregar)
            : _eventos == null
                ? const Carregando()
                : TabBarView(children: [
                    _abaCultos(),
                    for (final m in meses) _abaMes(m),
                  ]),
      ),
    );
  }

  // ------------------------------------------------------------------ Cultos desta semana
  Widget _abaCultos() {
    final agora = agoraIgreja();
    final hoje = hojeIgreja();
    final ini = inicioSemana(hoje);
    final fim = fimSemana(hoje);
    final daSemana =
        _eventos!.where((e) => e.ehCulto && !e.data.isBefore(ini) && !e.data.isAfter(fim)).toList();
    final cultos = daSemana.where((e) => !e.jaPassou(agora)).toList()
      ..sort((a, b) => a.inicio.compareTo(b.inicio));
    // Sem nenhum culto na semana = ainda não publicada; com cultos, mas todos passados = já aconteceram
    final textoVazio = daSemana.isEmpty
        ? 'A programação de cultos desta semana ainda não foi publicada. Consulte também a Agenda do Campo.'
        : 'Os cultos desta semana já aconteceram. '
            'A programação da próxima semana aparece aqui assim que for publicada.';
    final f = DateFormat("d 'de' MMMM", 'pt_BR');

    return RefreshIndicator(
      onRefresh: _carregar,
      child: Centralizado(
        max: 720,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 40),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Cores.azulEscuro, Cores.azul]),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(children: [
                const Icon(Icons.church, color: Cores.dourado, size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Cultos desta semana',
                        style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700)),
                    Text('${f.format(ini)} a ${f.format(fim)}',
                        style: const TextStyle(color: Colors.white70, fontSize: 13)),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 14),
            if (cultos.isEmpty)
              Vazio(texto: textoVazio, icone: Icons.event_available)
            else
              for (final e in cultos) _CartaoEvento(evento: e, cats: _cats, mostrarDiaSemana: true, aposMudar: _carregar),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------------ mês
  Widget _abaMes(DateTime mes) {
    final agora = agoraIgreja();
    // os cultos semanais da congregação ficam na aba "Cultos desta semana" e no Horário dos Cultos
    final doMes = _eventos!
        .where((e) => !e.cultoLocal && e.data.year == mes.year && e.data.month == mes.month)
        .toList()
      ..sort((a, b) => a.inicio.compareTo(b.inicio));
    final futuros = doMes.where((e) => !e.jaPassou(agora)).toList();
    final passados = doMes.where((e) => e.jaPassou(agora)).toList();

    // agrupar por dia
    final dias = <DateTime, List<Evento>>{};
    for (final e in futuros) {
      dias.putIfAbsent(DateTime(e.data.year, e.data.month, e.data.day), () => []).add(e);
    }

    return RefreshIndicator(
      onRefresh: _carregar,
      child: Centralizado(
        max: 720,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 40),
          children: [
            if (futuros.isEmpty)
              Vazio(
                texto: passados.isEmpty
                    ? 'Nenhum evento marcado em ${_nomeMes(mes)}.'
                    : 'Os eventos de ${_nomeMes(mes)} já foram realizados.',
                icone: Icons.event_busy,
              ),
            for (final d in dias.keys) ...[
              _cabecalhoDia(d),
              for (final e in dias[d]!) _CartaoEvento(evento: e, cats: _cats, aposMudar: _carregar),
            ],
            if (passados.isNotEmpty)
              Card(
                margin: const EdgeInsets.only(top: 16),
                color: Colors.white,
                surfaceTintColor: Colors.white,
                child: ExpansionTile(
                  shape: const Border(),
                  leading: const Icon(Icons.history, color: Colors.black54),
                  title: Text('Já realizados (${passados.length})',
                      style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.black87)),
                  childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                  children: [
                    for (final e in passados.reversed)
                      _CartaoEvento(evento: e, cats: _cats, esmaecido: true, mostrarDiaSemana: true, aposMudar: _carregar),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _cabecalhoDia(DateTime d) {
    final hoje = hojeIgreja();
    final dif = d.difference(hoje).inDays;
    final extra = dif == 0 ? ' · hoje' : (dif == 1 ? ' · amanhã' : '');
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
      child: Semantics(
        header: true,
        child: Text(
          DateFormat("EEEE, d 'de' MMMM", 'pt_BR').format(d).toUpperCase() + extra.toUpperCase(),
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, letterSpacing: 0.8, color: Cores.azul),
        ),
      ),
    );
  }
}

/// Cartão de evento para fundo claro: data em destaque, nome, horário, local e descrição.
class _CartaoEvento extends StatelessWidget {
  final Evento evento;
  final List<Categoria> cats;
  final bool esmaecido;
  final bool mostrarDiaSemana;
  final VoidCallback? aposMudar;
  const _CartaoEvento({
    required this.evento,
    required this.cats,
    this.esmaecido = false,
    this.mostrarDiaSemana = false,
    this.aposMudar,
  });

  @override
  Widget build(BuildContext context) {
    final e = evento;
    final cat = catPorId(cats, e.categoriaId);
    final cor = cat?.color ?? Colors.grey;
    final dia = DateFormat('EEE', 'pt_BR').format(e.data).replaceAll('.', '').toUpperCase();
    final mes = DateFormat('MMM', 'pt_BR').format(e.data).replaceAll('.', '').toUpperCase();

    Widget selo(String t, Color c) => Container(
          margin: const EdgeInsets.only(right: 6, top: 4),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
          child: Text(t, style: TextStyle(color: c, fontSize: 11, fontWeight: FontWeight.w700)),
        );

    final cartao = Card(
      margin: const EdgeInsets.only(bottom: 10),
      color: Colors.white,
      surfaceTintColor: Colors.white,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => abrirEvento(context, e, cats, aposMudar: aposMudar),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 58,
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(color: cor, borderRadius: BorderRadius.circular(12)),
              child: Column(children: [
                Text(dia, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                Text('${e.data.day}',
                    style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800, height: 1.1)),
                Text(mes, style: const TextStyle(color: Colors.white, fontSize: 11)),
              ]),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(e.titulo, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, height: 1.2)),
                const SizedBox(height: 4),
                Row(children: [
                  const Icon(Icons.schedule, size: 16, color: Cores.azul),
                  const SizedBox(width: 4),
                  Text(
                    mostrarDiaSemana
                        ? '${DateFormat('EEEE', 'pt_BR').format(e.data)} · ${e.horario}'
                        : e.horario,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Cores.azul),
                  ),
                ]),
                if (e.local != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Icon(Icons.place_outlined, size: 16, color: Colors.black54),
                      const SizedBox(width: 4),
                      Expanded(child: Text(e.local!, style: const TextStyle(fontSize: 13.5, color: Colors.black54))),
                    ]),
                  ),
                if (e.descricao != null) ...[
                  const SizedBox(height: 6),
                  Text(e.descricao!,
                      maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, color: Colors.black87)),
                ],
                Wrap(children: [
                  if (cat != null && cat.nome != e.titulo) selo(cat.nome, cor),
                  if (e.confirmado) selo('✓ CONFIRMADO', const Color(0xFF15803D)),
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
    return esmaecido ? Opacity(opacity: 0.55, child: cartao) : cartao;
  }
}
