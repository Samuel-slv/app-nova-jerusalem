import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models.dart';
import '../../services/ao_vivo.dart';
import '../../services/db.dart';
import '../../services/evento_acoes.dart';
import '../../theme.dart';
import '../../util/semana.dart';
import '../../util/tempo.dart';
import '../../widgets/comum.dart';
import '../evento_form_screen.dart';

/// Eventos da semana — para o pastor publicar/confirmar a programação da semana
/// (ex.: no domingo à noite, depois do culto). Mostra os 7 dias (domingo a sábado),
/// já preenchidos com os cultos da congregação e com a programação do calendário geral.
/// Aparece na tela inicial e em Eventos > "Eventos da semana".
class CultosSemanaAdmin extends StatefulWidget {
  const CultosSemanaAdmin({super.key});
  @override
  State<CultosSemanaAdmin> createState() => _CultosSemanaAdminState();
}

class _CultosSemanaAdminState extends State<CultosSemanaAdmin> {
  late DateTime _semana; // domingo que inicia a semana mostrada
  List<Evento>? _cultos;
  List<Categoria> _cats = [];
  String? _erro;
  bool _confirmando = false;
  AoVivo? _aoVivo;

  @override
  void initState() {
    super.initState();
    final agora = agoraIgreja();
    final esta = inicioSemana(agora);
    // domingo depois do meio-dia: o pastor normalmente está montando a PRÓXIMA semana
    _semana = (agora.weekday == DateTime.sunday && agora.hour >= 12)
        ? DateTime(esta.year, esta.month, esta.day + 7)
        : esta;
    _carregar();
    _aoVivo = AoVivo(['eventos'], _carregar);
  }

  @override
  void dispose() {
    _aoVivo?.parar();
    super.dispose();
  }

  DateTime get _fimSemana => DateTime(_semana.year, _semana.month, _semana.day + 6);

  Future<void> _carregar() async {
    try {
      final evs = await Db.eventos(desde: _semana);
      final cats = await Db.categorias();
      final fim = _fimSemana;
      if (!mounted) return;
      setState(() {
        _cultos = evs.where((e) => !e.data.isAfter(fim) && !ehComemorativa(e, cats)).toList()
          ..sort((a, b) => a.inicio.compareTo(b.inicio));
        _cats = cats;
        _erro = null;
      });
    } catch (e) {
      if (mounted) setState(() => _erro = '$e');
    }
  }

  void _mudarSemana(int delta) {
    setState(() {
      _semana = DateTime(_semana.year, _semana.month, _semana.day + 7 * delta);
      _cultos = null;
    });
    _carregar();
  }

  String get _rotuloSemana {
    final esta = inicioSemana(hojeIgreja());
    final dif = _semana.difference(esta).inDays ~/ 7;
    final f = DateFormat("d 'de' MMM", 'pt_BR');
    final periodo = '${f.format(_semana)} a ${f.format(_fimSemana)}';
    if (dif == 0) return 'Esta semana · $periodo';
    if (dif == 1) return 'Próxima semana · $periodo';
    if (dif == -1) return 'Semana passada · $periodo';
    return periodo;
  }

  Future<void> _novo(DateTime dia) async {
    if (_cats.isEmpty) {
      mostrarMsg(context, 'Cadastre primeiro os tipos de evento (Área da Liderança > Tipos de evento e cores).');
      return;
    }
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => EventoFormScreen(categorias: _cats, dataInicial: dia, cultoInicial: true)),
    );
    if (ok == true) _carregar();
  }

  Future<void> _editar(Evento e) async {
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => EventoFormScreen(categorias: _cats, dataInicial: e.data, evento: e)),
    );
    if (ok == true) _carregar();
  }

  Future<void> _apagar(Evento e) async {
    if (await apagarEvento(context, e)) _carregar();
  }

  Future<void> _confirmarSemana() async {
    final pendentes = (_cultos ?? []).where((e) => !e.confirmado).toList();
    if (pendentes.isEmpty) {
      mostrarMsg(context, (_cultos ?? []).isEmpty
          ? 'Não há eventos nesta semana.'
          : 'Todos os eventos desta semana já estão confirmados.');
      return;
    }
    if (!await confirmar(context, 'Confirmar ${pendentes.length} evento(s) da semana? Eles aparecem com o selo "Confirmado" no site.',
        sim: 'Confirmar')) {
      return;
    }
    setState(() => _confirmando = true);
    try {
      for (final e in pendentes) {
        await Db.atualizar('eventos', e.id, {'confirmado': true});
      }
      if (mounted) mostrarMsg(context, 'Programação da semana confirmada!');
    } catch (err) {
      if (mounted) mostrarMsg(context, 'Erro ao confirmar: $err');
    }
    if (mounted) setState(() => _confirmando = false);
    _carregar();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Eventos da semana')),
      body: _erro != null
          ? ErroView(mensagem: _erro!, onTentar: _carregar)
          : RefreshIndicator(
              onRefresh: _carregar,
              child: Centralizado(
                max: 720,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 40),
                  children: [
                    // seletor de semana
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [Cores.azulEscuro, Cores.azul]),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(children: [
                        IconButton(
                          tooltip: 'Semana anterior',
                          onPressed: () => _mudarSemana(-1),
                          icon: const Icon(Icons.chevron_left, color: Colors.white),
                        ),
                        Expanded(
                          child: Text(_rotuloSemana,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
                        ),
                        IconButton(
                          tooltip: 'Próxima semana',
                          onPressed: () => _mudarSemana(1),
                          icon: const Icon(Icons.chevron_right, color: Colors.white),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'A semana já vem pronta: cultos da congregação + calendário geral. Toque no lápis para ajustar só '
                      'aquele dia (ex.: a casa do culto no lar, ou se quarta é de senhoras ou de senhores) ou em '
                      '"Adicionar" para incluir algo. No site, cada dia some à meia-noite (continua salvo na agenda).',
                      style: TextStyle(color: Colors.black54, fontSize: 13),
                    ),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      onPressed: _confirmando || _cultos == null ? null : _confirmarSemana,
                      icon: _confirmando
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.verified_outlined),
                      label: const Text('Confirmar programação da semana'),
                    ),
                    const SizedBox(height: 6),
                    if (_cultos == null)
                      const Carregando()
                    else
                      for (var i = 0; i < 7; i++)
                        ..._dia(DateTime(_semana.year, _semana.month, _semana.day + i)),
                  ],
                ),
              ),
            ),
    );
  }

  List<Widget> _dia(DateTime dia) {
    final cultos = _cultos!.where((e) => e.data.year == dia.year && e.data.month == dia.month && e.data.day == dia.day).toList();
    final ehHoje = dia == hojeIgreja();
    final passou = dia.isBefore(hojeIgreja());
    return [
      Container(
        margin: const EdgeInsets.only(top: 14, bottom: 6),
        padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
        decoration: BoxDecoration(
          color: ehHoje ? const Color(0xFFF7EBD0) : const Color(0xFFE9EEF6),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(children: [
          Expanded(
            child: Text(
              DateFormat("EEEE, d 'de' MMMM", 'pt_BR').format(dia) + (ehHoje ? ' · hoje' : ''),
              style: TextStyle(fontWeight: FontWeight.w700, color: passou ? Colors.black54 : Cores.azul),
            ),
          ),
          TextButton.icon(
            style: TextButton.styleFrom(minimumSize: const Size(48, 44)),
            onPressed: () => _novo(dia),
            icon: const Icon(Icons.add),
            label: const Text('Adicionar'),
          ),
        ]),
      ),
      if (cultos.isEmpty)
        const Padding(
          padding: EdgeInsets.only(left: 12, bottom: 4),
          child: Text('Nada marcado neste dia', style: TextStyle(color: Colors.black54)),
        ),
      for (final e in cultos) _cartao(e),
    ];
  }

  Widget _cartao(Evento e) {
    final cor = catPorId(_cats, e.categoriaId)?.color ?? Colors.grey;
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      color: Colors.white,
      surfaceTintColor: Colors.white,
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(width: 6, color: cor),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(e.titulo, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                Text([e.horario, if (e.local != null) e.local!].join(' · '),
                    style: const TextStyle(color: Colors.black54)),
                Wrap(spacing: 6, children: [
                  if (e.confirmado)
                    const Text('✓ Confirmado',
                        style: TextStyle(color: Color(0xFF15803D), fontWeight: FontWeight.w700, fontSize: 12)),
                  if ((e.descricao ?? '').contains('Calendário geral'))
                    const Text('Calendário geral', style: TextStyle(color: Color(0xFF946A00), fontSize: 12)),
                  if (e.recorrenciaId != null)
                    Text(e.personalizado ? 'Recorrente (editado)' : 'Recorrente',
                        style: const TextStyle(color: Cores.azul, fontSize: 12)),
                ]),
              ]),
            ),
          ),
          IconButton(tooltip: 'Editar', icon: const Icon(Icons.edit_outlined), onPressed: () => _editar(e)),
          IconButton(
            tooltip: 'Apagar',
            icon: const Icon(Icons.delete_outline, color: Color(0xFFC62828)),
            onPressed: () => _apagar(e),
          ),
        ]),
      ),
    );
  }
}
