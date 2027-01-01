import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models.dart';
import '../../models_recorrencia.dart';
import '../../services/db.dart';
import '../../services/recorrencia_db.dart';
import '../../theme.dart';
import '../../util/tempo.dart';
import '../../widgets/comum.dart';

/// Programações recorrentes (agenda automática) — somente liderança.
/// Cada regra gera sozinha os cultos futuros na agenda (próximos 120 dias), sem duplicar.
class RecorrenciasAdmin extends StatefulWidget {
  const RecorrenciasAdmin({super.key});
  @override
  State<RecorrenciasAdmin> createState() => _RecorrenciasAdminState();
}

class _RecorrenciasAdminState extends State<RecorrenciasAdmin> {
  List<Recorrencia>? _regras;
  List<Categoria> _cats = [];
  String? _erro;
  bool _gerando = false;

  @override
  void initState() {
    super.initState();
    _carregar(gerarAntes: true);
  }

  Future<void> _carregar({bool gerarAntes = false}) async {
    try {
      // Garante que a agenda está gerada até 120 dias à frente (não duplica nada)
      if (gerarAntes) await RecorrenciaDb.gerar().catchError((_) => 0);
      final r = await RecorrenciaDb.listar();
      final cats = await Db.categorias();
      if (!mounted) return;
      setState(() {
        _regras = r;
        _cats = cats;
        _erro = null;
      });
    } catch (e) {
      if (mounted) setState(() => _erro = '$e');
    }
  }

  Future<void> _gerarAgora() async {
    setState(() => _gerando = true);
    try {
      final n = await RecorrenciaDb.gerar();
      if (mounted) {
        mostrarMsg(context, n == 0 ? 'A agenda já estava em dia. Nenhum culto novo precisou ser criado.' : '$n culto(s) criado(s) na agenda.');
      }
    } catch (e) {
      if (mounted) mostrarMsg(context, 'Erro ao gerar: $e');
    }
    if (mounted) setState(() => _gerando = false);
  }

  Future<void> _abrirForm([Recorrencia? r]) async {
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => RecorrenciaFormScreen(categorias: _cats, recorrencia: r)),
    );
    if (ok == true) _carregar();
  }

  Future<void> _alternancia() async {
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => AlternanciaFormScreen(categorias: _cats)),
    );
    if (ok == true) _carregar();
  }

  Future<void> _ativar(Recorrencia r, bool v) async {
    if (!v &&
        !await confirmar(
            context,
            'Desativar "${r.titulo}"? Os cultos FUTUROS gerados por ela e não editados saem da agenda. '
            'Cultos que já aconteceram e os que você editou individualmente continuam.',
            sim: 'Desativar')) {
      return;
    }
    try {
      await RecorrenciaDb.ativar(r.id!, v);
      _carregar();
      if (mounted) mostrarMsg(context, v ? 'Programação ativada. Cultos futuros gerados.' : 'Programação desativada.');
    } catch (e) {
      if (mounted) mostrarMsg(context, 'Erro: $e');
    }
  }

  Future<void> _excluir(Recorrencia r) async {
    if (!await confirmar(
        context,
        'Excluir a programação "${r.titulo}"? Os cultos FUTUROS gerados por ela e não editados saem da agenda. '
        'O histórico (cultos que já aconteceram) e os cultos editados individualmente são mantidos.',
        sim: 'Excluir')) {
      return;
    }
    try {
      await RecorrenciaDb.excluir(r.id!);
      _carregar();
    } catch (e) {
      if (mounted) mostrarMsg(context, 'Erro: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Programações recorrentes'),
        actions: [
          IconButton(
            tooltip: 'Gerar agenda agora',
            onPressed: _gerando ? null : _gerarAgora,
            icon: _gerando
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.autorenew),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _abrirForm(),
        icon: const Icon(Icons.add),
        label: const Text('Nova programação'),
      ),
      body: _erro != null
          ? ErroView(mensagem: _erro!, onTentar: _carregar)
          : _regras == null
              ? const Carregando()
              : RefreshIndicator(
                  onRefresh: _carregar,
                  child: Centralizado(
                    max: 720,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 100),
                      children: [
                        const _ComoFunciona(),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: _alternancia,
                          icon: const Icon(Icons.swap_horiz),
                          label: const Text('Criar alternância entre dois cultos'),
                          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                        ),
                        const SizedBox(height: 6),
                        FilledButton.icon(
                          onPressed: _gerando ? null : _gerarAgora,
                          icon: const Icon(Icons.autorenew),
                          label: const Text('Gerar agenda agora'),
                          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                        ),
                        const Secao('Programações'),
                        if (_regras!.isEmpty)
                          const Vazio(
                            texto: 'Nenhuma programação recorrente ainda.\nToque em "Nova programação" para começar.',
                            icone: Icons.event_repeat,
                          ),
                        for (final r in _regras!) _cartao(r),
                      ],
                    ),
                  ),
                ),
    );
  }

  Widget _cartao(Recorrencia r) {
    final cat = catPorId(_cats, r.categoriaId);
    final cor = cat?.color ?? Colors.grey;
    final proximas = r.ativo ? r.proximas(hojeIgreja()) : const <DateTime>[];
    final f = DateFormat('EEE dd/MM', 'pt_BR');
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      color: r.ativo ? Colors.white : const Color(0xFFF1F3F5),
      surfaceTintColor: Colors.white,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _abrirForm(r),
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(width: 6, color: r.ativo ? cor : Colors.black26),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(
                      child: Text(r.titulo,
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: r.ativo ? Colors.black87 : Colors.black54)),
                    ),
                    Semantics(
                      label: r.ativo ? 'Programação ativa' : 'Programação desativada',
                      child: Switch(value: r.ativo, onChanged: (v) => _ativar(r, v)),
                    ),
                    PopupMenuButton<String>(
                      tooltip: 'Mais opções',
                      onSelected: (a) => a == 'editar' ? _abrirForm(r) : _excluir(r),
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'editar', child: Text('Editar')),
                        PopupMenuItem(value: 'excluir', child: Text('Excluir', style: TextStyle(color: Color(0xFFC62828)))),
                      ],
                    ),
                  ]),
                  Text(r.descricaoLegivel, style: const TextStyle(color: Colors.black87, fontSize: 14)),
                  if (cat != null || r.local != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        [if (cat != null) cat.nome, if (r.local != null) r.local!].join(' · '),
                        style: const TextStyle(color: Colors.black54, fontSize: 13),
                      ),
                    ),
                  const SizedBox(height: 8),
                  if (!r.ativo)
                    const Text('Desativada — não gera novos cultos.',
                        style: TextStyle(color: Colors.black54, fontSize: 13, fontStyle: FontStyle.italic))
                  else if (proximas.isEmpty)
                    const Text('Sem datas futuras (verifique a data de término).',
                        style: TextStyle(color: Color(0xFFB45309), fontSize: 13))
                  else
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final d in proximas)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: cor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(f.format(d).replaceAll('.', ''),
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                        ),
                    ]),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _ComoFunciona extends StatelessWidget {
  const _ComoFunciona();
  @override
  Widget build(BuildContext context) {
    return Card(
      color: const Color(0xFFEFF4FB),
      surfaceTintColor: Colors.white,
      child: const ExpansionTile(
        shape: Border(),
        leading: Icon(Icons.info_outline, color: Cores.principal),
        title: Text('Como funciona', style: TextStyle(fontWeight: FontWeight.w700, color: Cores.principal)),
        childrenPadding: EdgeInsets.fromLTRB(16, 0, 16, 14),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('• Cada programação gera sozinha os cultos dos próximos 120 dias na agenda. Nunca cria o mesmo culto duas vezes.'),
          SizedBox(height: 4),
          Text('• Você pode editar ou cancelar um culto específico na agenda. Ele passa a ser "personalizado" e a regra não mexe mais nele.'),
          SizedBox(height: 4),
          Text('• Mudar a programação (horário, dia, local) atualiza só os cultos futuros que não foram editados.'),
          SizedBox(height: 4),
          Text('• Desativar ou excluir tira da agenda só os cultos futuros não editados. Cultos que já aconteceram continuam no histórico.'),
          SizedBox(height: 4),
          Text('• Alternância (ex.: Senhoras numa quarta, Senhores na outra): use "Criar alternância entre dois cultos".'),
        ],
      ),
    );
  }
}

// ===========================================================================
// Formulário de uma programação
// ===========================================================================
class RecorrenciaFormScreen extends StatefulWidget {
  final List<Categoria> categorias;
  final Recorrencia? recorrencia;
  const RecorrenciaFormScreen({super.key, required this.categorias, this.recorrencia});
  @override
  State<RecorrenciaFormScreen> createState() => _RecorrenciaFormScreenState();
}

/// semanal1 = toda semana, semanal2 = a cada 2 semanas, mensal
enum _Freq { semanal1, semanal2, mensal }

class _RecorrenciaFormScreenState extends State<RecorrenciaFormScreen> {
  late final TextEditingController _titulo;
  late final TextEditingController _local;
  late final TextEditingController _descricao;
  int? _categoriaId;
  bool _ehCulto = true;
  _Freq _freq = _Freq.semanal1;
  int _diaSemana = 0;
  int _semanaMes = 1;
  String? _inicio = '19:00';
  String? _fim;
  late DateTime _dataInicio;
  DateTime? _dataFim;
  bool _salvando = false;

  bool get _editando => widget.recorrencia != null;

  @override
  void initState() {
    super.initState();
    final r = widget.recorrencia;
    _titulo = TextEditingController(text: r?.titulo ?? '');
    _local = TextEditingController(text: r?.local ?? '');
    _descricao = TextEditingController(text: r?.descricao ?? '');
    _categoriaId = r?.categoriaId ?? (widget.categorias.isNotEmpty ? widget.categorias.first.id : null);
    if (_categoriaId != null && catPorId(widget.categorias, _categoriaId) == null) _categoriaId = null;
    _ehCulto = r?.ehCulto ?? true;
    _freq = r == null
        ? _Freq.semanal1
        : (r.frequencia == 'mensal' ? _Freq.mensal : (r.intervaloSemanas >= 2 ? _Freq.semanal2 : _Freq.semanal1));
    _diaSemana = r?.diaSemana ?? hojeIgreja().weekday % 7;
    _semanaMes = r?.semanaDoMes ?? 1;
    _inicio = r == null ? '19:00' : r.horaInicio;
    _fim = r?.horaFim;
    _dataInicio = r?.dataInicio ?? hojeIgreja();
    _dataFim = r?.dataFim;
  }

  @override
  void dispose() {
    _titulo.dispose();
    _local.dispose();
    _descricao.dispose();
    super.dispose();
  }

  Recorrencia _montar() => Recorrencia(
        id: widget.recorrencia?.id,
        titulo: _titulo.text.trim(),
        categoriaId: _categoriaId,
        ehCulto: _ehCulto,
        horaInicio: _inicio,
        horaFim: _fim,
        local: _local.text,
        descricao: _descricao.text,
        frequencia: _freq == _Freq.mensal ? 'mensal' : 'semanal',
        diaSemana: _diaSemana,
        intervaloSemanas: _freq == _Freq.semanal2 ? 2 : 1,
        semanaDoMes: _freq == _Freq.mensal ? _semanaMes : null,
        dataInicio: _dataInicio,
        dataFim: _dataFim,
        ativo: widget.recorrencia?.ativo ?? true,
      );

  Future<void> _salvar() async {
    if (_titulo.text.trim().length < 2) {
      mostrarMsg(context, 'Informe o nome do culto.');
      return;
    }
    if (_dataFim != null && _dataFim!.isBefore(_dataInicio)) {
      mostrarMsg(context, 'A data de término não pode ser antes da data de início.');
      return;
    }
    if (_editando &&
        !await confirmar(
            context,
            'Salvar as mudanças? Os cultos FUTUROS desta programação que não foram editados individualmente '
            'serão atualizados. Cultos já realizados e os personalizados não mudam.',
            sim: 'Salvar')) {
      return;
    }
    setState(() => _salvando = true);
    try {
      await RecorrenciaDb.salvar(_montar());
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _salvando = false);
      mostrarMsg(context, 'Erro ao salvar: $e');
    }
  }

  Future<String?> _hora(String? atual) async {
    final t = await showTimePicker(
      context: context,
      initialTime: horaDeTexto(atual) ?? const TimeOfDay(hour: 19, minute: 0),
    );
    return t == null ? null : horaTexto(t);
  }

  Future<DateTime?> _data(DateTime inicial) => showDatePicker(
        context: context,
        initialDate: inicial,
        firstDate: DateTime(2020),
        lastDate: DateTime(2040, 12, 31),
      );

  @override
  Widget build(BuildContext context) {
    final previa = _montar().proximas(hojeIgreja());
    final f = DateFormat("EEE, dd/MM/yyyy", 'pt_BR');
    return Scaffold(
      appBar: AppBar(title: Text(_editando ? 'Editar programação' : 'Nova programação')),
      body: Centralizado(
        max: 600,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              controller: _titulo,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Nome do culto *', hintText: 'Ex.: Culto de Ensino'),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 14),
            if (widget.categorias.isNotEmpty)
              DropdownButtonFormField<int>(
                value: _categoriaId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Tipo (cor na agenda)'),
                items: [
                  for (final c in widget.categorias)
                    DropdownMenuItem(
                      value: c.id,
                      child: Row(children: [
                        CircleAvatar(radius: 8, backgroundColor: c.color),
                        const SizedBox(width: 10),
                        Expanded(child: Text(c.nome, overflow: TextOverflow.ellipsis)),
                      ]),
                    ),
                ],
                onChanged: (v) => setState(() => _categoriaId = v),
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _ehCulto,
              onChanged: (v) => setState(() => _ehCulto = v),
              title: const Text('É um culto da programação semanal'),
              subtitle: const Text('Aparece em "Eventos da semana" (e não nas listas de eventos).'),
            ),
            const Secao('Quando acontece'),
            SegmentedButton<_Freq>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: _Freq.semanal1, label: Text('Toda semana')),
                ButtonSegment(value: _Freq.semanal2, label: Text('A cada 2 sem.')),
                ButtonSegment(value: _Freq.mensal, label: Text('Mensal')),
              ],
              selected: {_freq},
              onSelectionChanged: (s) => setState(() => _freq = s.first),
            ),
            const SizedBox(height: 14),
            Row(children: [
              if (_freq == _Freq.mensal) ...[
                Expanded(
                  child: DropdownButtonFormField<int>(
                    value: _semanaMes,
                    decoration: const InputDecoration(labelText: 'Qual'),
                    items: [
                      for (final e in Recorrencia.nomesSemanaMes.entries)
                        DropdownMenuItem(value: e.key, child: Text(e.value)),
                    ],
                    onChanged: (v) => setState(() => _semanaMes = v ?? 1),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                flex: 2,
                child: DropdownButtonFormField<int>(
                  value: _diaSemana,
                  decoration: const InputDecoration(labelText: 'Dia da semana'),
                  items: [for (var i = 0; i < 7; i++) DropdownMenuItem(value: i, child: Text(diasSemana[i]))],
                  onChanged: (v) => setState(() => _diaSemana = v ?? 0),
                ),
              ),
            ]),
            const SizedBox(height: 8),
            Card(
              color: Colors.white,
              surfaceTintColor: Colors.white,
              child: Column(children: [
                ListTile(
                  leading: const Icon(Icons.access_time),
                  title: const Text('Começa'),
                  trailing: Text(_inicio == null ? '—' : horaBonita(_inicio),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  onTap: () async {
                    final h = await _hora(_inicio);
                    if (h != null) setState(() => _inicio = h);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.access_time_filled),
                  title: const Text('Termina (opcional)'),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(_fim == null ? '—' : horaBonita(_fim),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                    if (_fim != null)
                      IconButton(
                          tooltip: 'Tirar horário de término',
                          icon: const Icon(Icons.close),
                          onPressed: () => setState(() => _fim = null)),
                  ]),
                  onTap: () async {
                    final h = await _hora(_fim ?? _inicio);
                    if (h != null) setState(() => _fim = h);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.play_arrow_outlined),
                  title: Text(_freq == _Freq.semanal2 ? 'Primeira data (início da alternância)' : 'A partir de'),
                  trailing: Text(DateFormat('dd/MM/yyyy').format(_dataInicio),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  onTap: () async {
                    final d = await _data(_dataInicio);
                    if (d != null) setState(() => _dataInicio = d);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.stop_outlined),
                  title: const Text('Termina em (opcional)'),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(_dataFim == null ? 'Sem fim' : DateFormat('dd/MM/yyyy').format(_dataFim!),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                    if (_dataFim != null)
                      IconButton(
                          tooltip: 'Sem data de término',
                          icon: const Icon(Icons.close),
                          onPressed: () => setState(() => _dataFim = null)),
                  ]),
                  onTap: () async {
                    final d = await _data(_dataFim ?? _dataInicio);
                    if (d != null) setState(() => _dataFim = d);
                  },
                ),
              ]),
            ),
            const SizedBox(height: 12),
            TextField(controller: _local, decoration: const InputDecoration(labelText: 'Local (opcional)')),
            const SizedBox(height: 12),
            TextField(
              controller: _descricao,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Descrição (opcional)'),
            ),
            const Secao('Prévia das próximas datas'),
            Text(_montar().descricaoLegivel, style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            if (previa.isEmpty)
              const Text('Nenhuma data futura com essas regras.', style: TextStyle(color: Color(0xFFB45309)))
            else
              for (final d in previa)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(children: [
                    const Icon(Icons.event, size: 18, color: Cores.principal),
                    const SizedBox(width: 8),
                    Text(f.format(d)),
                  ]),
                ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _salvando ? null : _salvar,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              icon: _salvando
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.check),
              label: Text(_editando ? 'Salvar mudanças' : 'Criar programação'),
            ),
          ],
        ),
      ),
    );
  }
}

// ===========================================================================
// Atalho: alternância entre dois cultos (ex.: Senhoras / Senhores nas quartas)
// ===========================================================================
class AlternanciaFormScreen extends StatefulWidget {
  final List<Categoria> categorias;
  const AlternanciaFormScreen({super.key, required this.categorias});
  @override
  State<AlternanciaFormScreen> createState() => _AlternanciaFormScreenState();
}

class _AlternanciaFormScreenState extends State<AlternanciaFormScreen> {
  final _tituloA = TextEditingController(text: 'Culto Geral de Senhoras');
  final _tituloB = TextEditingController(text: 'Culto Geral dos Senhores');
  int? _catA;
  int? _catB;
  int _diaSemana = 3; // quarta
  String _hora = '19:30';
  late DateTime _primeira;
  bool _salvando = false;

  @override
  void initState() {
    super.initState();
    // tenta escolher os tipos pelo nome; senão, o primeiro
    int? acha(String parte) {
      for (final c in widget.categorias) {
        if (c.nome.toLowerCase().contains(parte)) return c.id;
      }
      return widget.categorias.isEmpty ? null : widget.categorias.first.id;
    }

    _catA = acha('senhoras');
    _catB = acha('senhores');
    _primeira = _proximoDia(hojeIgreja(), _diaSemana);
  }

  @override
  void dispose() {
    _tituloA.dispose();
    _tituloB.dispose();
    super.dispose();
  }

  static DateTime _proximoDia(DateTime de, int dia) =>
      DateTime(de.year, de.month, de.day + ((dia - de.weekday % 7 + 7) % 7));

  List<Recorrencia> _regras() => [
        Recorrencia(
            titulo: _tituloA.text.trim(),
            categoriaId: _catA,
            diaSemana: _diaSemana,
            intervaloSemanas: 2,
            horaInicio: _hora,
            dataInicio: _primeira),
        Recorrencia(
            titulo: _tituloB.text.trim(),
            categoriaId: _catB,
            diaSemana: _diaSemana,
            intervaloSemanas: 2,
            horaInicio: _hora,
            dataInicio: DateTime(_primeira.year, _primeira.month, _primeira.day + 7)),
      ];

  Future<void> _salvar() async {
    if (_tituloA.text.trim().length < 2 || _tituloB.text.trim().length < 2) {
      mostrarMsg(context, 'Informe o nome dos dois cultos.');
      return;
    }
    setState(() => _salvando = true);
    try {
      await RecorrenciaDb.salvarVarias(_regras());
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _salvando = false);
      mostrarMsg(context, 'Erro ao salvar: $e');
    }
  }

  Widget _tipo(int? valor, ValueChanged<int?> onChanged) => DropdownButtonFormField<int>(
        value: valor,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Tipo (cor)'),
        items: [
          for (final c in widget.categorias)
            DropdownMenuItem(
              value: c.id,
              child: Row(children: [
                CircleAvatar(radius: 8, backgroundColor: c.color),
                const SizedBox(width: 10),
                Expanded(child: Text(c.nome, overflow: TextOverflow.ellipsis)),
              ]),
            ),
        ],
        onChanged: onChanged,
      );

  @override
  Widget build(BuildContext context) {
    final regras = _regras();
    final datas = <(DateTime, String)>[
      for (final r in regras)
        for (final d in r.proximas(hojeIgreja(), n: 3)) (d, r.titulo),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    final f = DateFormat("EEE, dd/MM", 'pt_BR');
    return Scaffold(
      appBar: AppBar(title: const Text('Alternância entre dois cultos')),
      body: Centralizado(
        max: 600,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Cria duas programações que se revezam a cada semana no mesmo dia. '
              'Ex.: Senhoras numa quarta, Senhores na quarta seguinte, e assim por diante.',
              style: TextStyle(color: Colors.black54),
            ),
            const Secao('Semana 1'),
            TextField(controller: _tituloA, decoration: const InputDecoration(labelText: 'Culto da 1ª semana'), onChanged: (_) => setState(() {})),
            const SizedBox(height: 10),
            if (widget.categorias.isNotEmpty) _tipo(_catA, (v) => setState(() => _catA = v)),
            const Secao('Semana 2'),
            TextField(controller: _tituloB, decoration: const InputDecoration(labelText: 'Culto da 2ª semana'), onChanged: (_) => setState(() {})),
            const SizedBox(height: 10),
            if (widget.categorias.isNotEmpty) _tipo(_catB, (v) => setState(() => _catB = v)),
            const Secao('Dia e horário'),
            DropdownButtonFormField<int>(
              value: _diaSemana,
              decoration: const InputDecoration(labelText: 'Dia da semana'),
              items: [for (var i = 0; i < 7; i++) DropdownMenuItem(value: i, child: Text(diasSemana[i]))],
              onChanged: (v) => setState(() {
                _diaSemana = v ?? 3;
                _primeira = _proximoDia(_primeira, _diaSemana);
              }),
            ),
            Card(
              color: Colors.white,
              surfaceTintColor: Colors.white,
              child: Column(children: [
                ListTile(
                  leading: const Icon(Icons.access_time),
                  title: const Text('Horário'),
                  trailing: Text(horaBonita(_hora), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  onTap: () async {
                    final t = await showTimePicker(
                        context: context, initialTime: horaDeTexto(_hora) ?? const TimeOfDay(hour: 19, minute: 30));
                    if (t != null) setState(() => _hora = horaTexto(t));
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.play_arrow_outlined),
                  title: Text('Primeiro "${_tituloA.text.trim().isEmpty ? 'culto 1' : _tituloA.text.trim()}"'),
                  trailing: Text(DateFormat('dd/MM/yyyy').format(_primeira),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  onTap: () async {
                    final d = await showDatePicker(
                        context: context, initialDate: _primeira, firstDate: DateTime(2020), lastDate: DateTime(2040, 12, 31));
                    if (d != null) setState(() => _primeira = _proximoDia(d, _diaSemana));
                  },
                ),
              ]),
            ),
            const Secao('Prévia'),
            for (final x in datas)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(children: [
                  SizedBox(width: 92, child: Text(f.format(x.$1).replaceAll('.', ''))),
                  Expanded(child: Text(x.$2, style: const TextStyle(fontWeight: FontWeight.w600))),
                ]),
              ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _salvando ? null : _salvar,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              icon: const Icon(Icons.check),
              label: const Text('Criar as duas programações'),
            ),
          ],
        ),
      ),
    );
  }
}
