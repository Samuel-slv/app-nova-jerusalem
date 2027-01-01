import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../models_recorrencia.dart';
import '../services/db.dart';
import '../services/evento_acoes.dart';
import '../services/recorrencia_db.dart';
import '../theme.dart';
import '../widgets/comum.dart';
import 'admin/recorrencias_admin.dart';

/// Marcar / editar um evento na Agenda do Campo (somente liderança).
class EventoFormScreen extends StatefulWidget {
  final List<Categoria> categorias;
  final DateTime dataInicial;
  final Evento? evento;

  /// Já abrir marcado como "culto da programação semanal" (ex.: tela Eventos da semana)
  final bool cultoInicial;
  const EventoFormScreen({
    super.key,
    required this.categorias,
    required this.dataInicial,
    this.evento,
    this.cultoInicial = false,
  });

  @override
  State<EventoFormScreen> createState() => _EventoFormScreenState();
}

class _EventoFormScreenState extends State<EventoFormScreen> {
  late final TextEditingController _titulo;
  late final TextEditingController _local;
  late final TextEditingController _descricao;
  int? _categoriaId;
  late DateTime _data;
  String? _inicio;
  String? _fim;
  bool _diaTodo = false;
  bool _ehCulto = false;
  String _repetir = 'nao'; // nao | semanal | quinzenal | mensal
  int _semanaMes = 1; // mensal: 1..4 = 1ª..4ª semana, -1 = última
  int _meses = 3; // por quanto tempo repetir; 0 = sem data para acabar
  bool _salvando = false;

  bool get _editando => widget.evento != null;

  @override
  void initState() {
    super.initState();
    final e = widget.evento;
    _titulo = TextEditingController(text: e?.titulo ?? '');
    _local = TextEditingController(text: e?.local ?? '');
    _descricao = TextEditingController(text: e?.descricao ?? '');
    _categoriaId = e?.categoriaId ?? (widget.categorias.isNotEmpty ? widget.categorias.first.id : null);
    final d = widget.dataInicial;
    _data = DateTime(d.year, d.month, d.day);
    _inicio = e == null ? '19:00' : e.horaInicio;
    _fim = e?.horaFim;
    _diaTodo = e != null && e.horaInicio == null;
    _ehCulto = e?.ehCulto ?? widget.cultoInicial;
    _semanaMes = _semanaDaData(_data);
  }

  /// Em qual semana do mês cai a data (1ª..4ª; a 5ª vira "última")
  static int _semanaDaData(DateTime d) {
    final n = ((d.day - 1) ~/ 7) + 1;
    return n >= 5 ? -1 : n;
  }

  bool get _veioDeRecorrencia => widget.evento?.recorrenciaId != null;

  @override
  void dispose() {
    _titulo.dispose();
    _local.dispose();
    _descricao.dispose();
    super.dispose();
  }

  Future<void> _escolherData() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _data,
      firstDate: DateTime(2020),
      lastDate: DateTime(2040, 12, 31),
    );
    if (d != null) {
      setState(() {
        _data = d;
        _semanaMes = _semanaDaData(d);
      });
    }
  }

  Future<String?> _escolherHora(String? atual) async {
    final t = await showTimePicker(
      context: context,
      initialTime: horaDeTexto(atual) ?? const TimeOfDay(hour: 19, minute: 0),
    );
    return t == null ? null : horaTexto(t);
  }

  String _tituloFinal() {
    final cat = catPorId(widget.categorias, _categoriaId);
    return _titulo.text.trim().isEmpty ? (cat?.nome ?? 'Evento') : _titulo.text.trim();
  }

  /// A repetição escolhida vira uma programação recorrente (a mesma da agenda automática):
  /// cada data pode ser editada/apagada sozinha e a regra pode ser mudada para todas.
  Recorrencia _regra() => Recorrencia(
        titulo: _tituloFinal(),
        categoriaId: _categoriaId,
        ehCulto: _ehCulto,
        horaInicio: _diaTodo ? null : _inicio,
        horaFim: _diaTodo ? null : _fim,
        local: _local.text,
        descricao: _descricao.text,
        frequencia: _repetir == 'mensal' ? 'mensal' : 'semanal',
        diaSemana: _data.weekday % 7,
        intervaloSemanas: _repetir == 'quinzenal' ? 2 : 1,
        semanaDoMes: _repetir == 'mensal' ? _semanaMes : null,
        dataInicio: _data,
        dataFim: _meses == 0 ? null : DateTime(_data.year, _data.month + _meses, _data.day - 1),
      );

  /// Editando uma data que se repete: aplicar só nela ou em todas as próximas?
  Future<String?> _perguntarAlcance() => showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Salvar alteração'),
          content: const Text('Este evento se repete. Onde a alteração deve valer?'),
          actionsOverflowDirection: VerticalDirection.down,
          actionsOverflowButtonSpacing: 4,
          actions: [
            FilledButton(onPressed: () => Navigator.pop(ctx, 'so'), child: const Text('Só nesta data')),
            OutlinedButton(
                onPressed: () => Navigator.pop(ctx, 'todas'), child: const Text('Nesta e em todas as próximas')),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          ],
        ),
      );

  Future<void> _mudarRepeticao() async {
    final r = await RecorrenciaDb.buscar(widget.evento!.recorrenciaId!);
    if (!mounted) return;
    if (r == null) {
      mostrarMsg(context, 'A programação deste evento não existe mais.');
      return;
    }
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => RecorrenciaFormScreen(categorias: widget.categorias, recorrencia: r)),
    );
    if (ok == true && mounted) Navigator.pop(context, true);
  }

  Future<void> _salvar() async {
    if (_categoriaId == null) {
      mostrarMsg(context, 'Escolha o tipo do evento.');
      return;
    }
    String alcance = 'so';
    if (_editando && _veioDeRecorrencia) {
      final a = await _perguntarAlcance();
      if (a == null) return;
      alcance = a;
    }
    setState(() => _salvando = true);
    final titulo = _tituloFinal();

    Map<String, dynamic> dados(DateTime d) => {
          'titulo': titulo,
          'categoria_id': _categoriaId,
          'data': dataIso(d),
          'hora_inicio': _diaTodo ? null : _inicio,
          'hora_fim': _diaTodo ? null : _fim,
          'local': vazioNull(_local.text),
          'descricao': vazioNull(_descricao.text),
          'eh_culto': _ehCulto,
        };

    try {
      if (_editando && alcance == 'todas') {
        // muda a regra: o banco atualiza as próximas datas que não foram editadas uma a uma
        final d = dados(_data)..remove('data');
        await RecorrenciaDb.atualizarDados(widget.evento!.recorrenciaId!, d);
        // e esta data também (se a data mudou, só esta muda de dia)
        await Db.atualizar('eventos', widget.evento!.id, dados(_data));
      } else if (_editando) {
        await Db.atualizar('eventos', widget.evento!.id, {
          ...dados(_data),
          // edição individual de uma data que se repete: a regra não sobrescreve mais este dia
          if (_veioDeRecorrencia) 'personalizado': true,
        });
      } else if (_repetir == 'nao') {
        await Db.inserir('eventos', dados(_data));
      } else {
        final regra = _regra();
        await RecorrenciaDb.salvar(regra); // o banco cria as datas na hora, sem duplicar
        if (mounted) {
          mostrarMsg(context, '${regra.descricaoLegivel}: datas marcadas no calendário.');
        }
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _salvando = false);
      mostrarMsg(context, 'Erro ao salvar: $e');
    }
  }

  List<Widget> _secaoRepetir() {
    final dia = Recorrencia.nomesDias[_data.weekday % 7];
    final masc = _data.weekday % 7 == 0 || _data.weekday % 7 == 6; // domingo / sábado
    String semanaTxt(int n) => n == -1 ? (masc ? 'Último' : 'Última') : '$n${masc ? 'º' : 'ª'}';
    final f = DateFormat("EEE, dd/MM/yy", 'pt_BR');

    final widgets = <Widget>[
      const SizedBox(height: 14),
      DropdownButtonFormField<String>(
        value: _repetir,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Repetir'),
        items: [
          const DropdownMenuItem(value: 'nao', child: Text('Não repetir')),
          DropdownMenuItem(value: 'semanal', child: Text('Toda semana (${masc ? 'todo' : 'toda'} $dia)')),
          DropdownMenuItem(value: 'quinzenal', child: Text('A cada 2 semanas ($dia sim, $dia não)')),
          DropdownMenuItem(value: 'mensal', child: Text('Todo mês, em uma semana escolhida ($dia)')),
        ],
        onChanged: (v) => setState(() => _repetir = v ?? 'nao'),
      ),
    ];
    if (_repetir == 'nao') return widgets;

    if (_repetir == 'mensal') {
      widgets.addAll([
        const SizedBox(height: 14),
        Text('Em qual $dia do mês?', style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final n in const [1, 2, 3, 4, -1])
            ChoiceChip(
              label: Text('${semanaTxt(n)} $dia'),
              selected: _semanaMes == n,
              onSelected: (_) => setState(() => _semanaMes = n),
              materialTapTargetSize: MaterialTapTargetSize.padded,
            ),
        ]),
      ]);
    }

    widgets.addAll([
      const SizedBox(height: 14),
      DropdownButtonFormField<int>(
        value: _meses,
        decoration: const InputDecoration(labelText: 'Por quanto tempo?'),
        items: const [
          DropdownMenuItem(value: 3, child: Text('Próximos 3 meses')),
          DropdownMenuItem(value: 6, child: Text('Próximos 6 meses')),
          DropdownMenuItem(value: 12, child: Text('Próximos 12 meses')),
          DropdownMenuItem(value: 0, child: Text('Sem data para acabar')),
        ],
        onChanged: (v) => setState(() => _meses = v ?? 3),
      ),
    ]);

    final regra = _regra();
    final datas = regra.proximas(_data, n: _meses == 0 ? 4 : 60);
    widgets.addAll([
      const SizedBox(height: 14),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Cores.dourado.withValues(alpha: 0.6)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(regra.descricaoLegivel, style: const TextStyle(fontWeight: FontWeight.w700, color: Cores.principalEscuro)),
          const SizedBox(height: 6),
          Text(
            datas.isEmpty
                ? 'Nenhuma data nesse período. Confira a data inicial e a semana escolhida.'
                : _meses == 0
                    ? 'Próximas datas: ${datas.map(f.format).join(' · ')}…'
                    : '${datas.length} ${datas.length == 1 ? 'data' : 'datas'}: '
                        '${datas.take(6).map(f.format).join(' · ')}${datas.length > 6 ? '…' : ''}',
            style: const TextStyle(fontSize: 13.5),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      const AvisoAzul(
        icone: Icons.info_outline,
        texto: 'Se precisar, fique à vontade para editar ou excluir uma data: '
            'a mudança vale só para ela e não afeta os outros meses. '
            'Para trocar a configuração de todas as datas (dia, semana, horário, período), '
            'edite qualquer uma delas e escolha "todas as próximas", ou vá em '
            'Painel → Programações recorrentes.',
      ),
    ]);
    return widgets;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_editando ? 'Editar evento' : 'Marcar evento')),
      body: Centralizado(
        max: 600,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Cabeçalho no estilo do "Novo Agendamento" (referência)
            Container(
              margin: const EdgeInsets.only(bottom: 18),
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Cores.principalEscuro, Cores.principal]),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.15), shape: BoxShape.circle),
                  child: Icon(_editando ? Icons.edit_calendar : Icons.event_available, color: Colors.white, size: 28),
                ),
                const SizedBox(height: 8),
                Text(_editando ? 'Editar evento' : 'Novo evento',
                    style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                const Text('Agenda · AD3 CIADSETA',
                    style: TextStyle(color: Colors.white70, fontSize: 13)),
                const SizedBox(height: 12),
                Container(
                  height: 4,
                  width: 120,
                  decoration: BoxDecoration(color: Cores.dourado, borderRadius: BorderRadius.circular(2)),
                ),
              ]),
            ),
            if (_veioDeRecorrencia) ...[
              const AvisoAzul(
                icone: Icons.autorenew,
                texto: 'Este evento se repete. Ao salvar, você escolhe se a alteração vale só nesta data '
                    'ou em todas as próximas.',
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _mudarRepeticao,
                  icon: const Icon(Icons.event_repeat),
                  label: const Text('Mudar a repetição (dia, semana, período)'),
                ),
              ),
              const SizedBox(height: 8),
            ],
            DropdownButtonFormField<int>(
              value: _categoriaId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Tipo (define a cor no calendário)'),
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
            const SizedBox(height: 14),
            TextField(
              controller: _titulo,
              decoration: const InputDecoration(
                labelText: 'Título (opcional)',
                hintText: 'Se ficar vazio, usa o nome do tipo',
              ),
            ),
            const SizedBox(height: 6),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _ehCulto,
              onChanged: (v) => setState(() => _ehCulto = v),
              title: const Text('É culto da programação semanal'),
              subtitle: const Text('Aparece em "Eventos da semana" na página de eventos.'),
            ),
            const SizedBox(height: 14),
            Card(
              color: Colors.white,
              surfaceTintColor: Colors.white,
              child: Column(children: [
                ListTile(
                  leading: const Icon(Icons.event),
                  title: const Text('Data'),
                  trailing: Text(DateFormat("EEE, dd/MM/yyyy", 'pt_BR').format(_data),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  onTap: _escolherData,
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.wb_sunny_outlined),
                  title: const Text('Dia todo (sem horário)'),
                  value: _diaTodo,
                  onChanged: (v) => setState(() => _diaTodo = v),
                ),
                if (!_diaTodo) ...[
                  ListTile(
                    leading: const Icon(Icons.access_time),
                    title: const Text('Começa'),
                    trailing: Text(horaBonita(_inicio),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                    onTap: () async {
                      final h = await _escolherHora(_inicio);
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
                        IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => _fim = null)),
                    ]),
                    onTap: () async {
                      final h = await _escolherHora(_fim ?? _inicio);
                      if (h != null) setState(() => _fim = h);
                    },
                  ),
                ],
              ]),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _local,
              decoration: const InputDecoration(
                labelText: 'Local',
                hintText: 'Ex.: Templo Sede, Congregação Nova Jerusalém',
                helperText: 'Com "Nova Jerusalém" aparece na Agenda da Congregação. Outro local, na do Campo.',
                helperMaxLines: 2,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _descricao,
              maxLines: 4,
              decoration: const InputDecoration(labelText: 'Observações (opcional)', hintText: 'Preletor, tema, traje...'),
            ),
            if (!_editando) ..._secaoRepetir(),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _salvando ? null : _salvar,
              icon: _salvando
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.check),
              label: Text(_editando ? 'Salvar alterações' : 'Marcar no calendário'),
            ),
          ],
        ),
      ),
    );
  }
}
