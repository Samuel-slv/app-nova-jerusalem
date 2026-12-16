import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../services/db.dart';
import '../theme.dart';
import '../widgets/comum.dart';

/// Marcar / editar um evento na Agenda do Campo (somente liderança).
class EventoFormScreen extends StatefulWidget {
  final List<Categoria> categorias;
  final DateTime dataInicial;
  final Evento? evento;

  /// Já abrir marcado como "culto da programação semanal" (ex.: tela Cultos da semana)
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
  String _repetir = 'nao'; // nao | semanal | mensal
  int _vezes = 4;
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
    if (d != null) setState(() => _data = d);
  }

  Future<String?> _escolherHora(String? atual) async {
    final t = await showTimePicker(
      context: context,
      initialTime: horaDeTexto(atual) ?? const TimeOfDay(hour: 19, minute: 0),
    );
    return t == null ? null : horaTexto(t);
  }

  DateTime _dataRepetida(int i) {
    if (_repetir == 'semanal') return DateTime(_data.year, _data.month, _data.day + 7 * i);
    if (_repetir == 'mensal') return DateTime(_data.year, _data.month + i, _data.day);
    return _data;
  }

  Future<void> _salvar() async {
    if (_categoriaId == null) {
      mostrarMsg(context, 'Escolha o tipo do evento.');
      return;
    }
    setState(() => _salvando = true);
    final cat = catPorId(widget.categorias, _categoriaId);
    final titulo = _titulo.text.trim().isEmpty ? (cat?.nome ?? 'Evento') : _titulo.text.trim();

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
      if (_editando) {
        await Db.atualizar('eventos', widget.evento!.id, {
          ...dados(_data),
          // edição individual de um culto gerado por recorrência: a regra não sobrescreve mais este dia
          if (_veioDeRecorrencia) 'personalizado': true,
        });
      } else {
        final n = _repetir == 'nao' ? 1 : _vezes;
        await Db.inserirVarios('eventos', [for (var i = 0; i < n; i++) dados(_dataRepetida(i))]);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _salvando = false);
      mostrarMsg(context, 'Erro ao salvar: $e');
    }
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
                gradient: const LinearGradient(colors: [Cores.azulEscuro, Cores.azul]),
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
                const Text('Agenda do Campo · AD3 CIADSETA',
                    style: TextStyle(color: Colors.white70, fontSize: 13)),
                const SizedBox(height: 12),
                Container(
                  height: 4,
                  width: 120,
                  decoration: BoxDecoration(color: Cores.dourado, borderRadius: BorderRadius.circular(2)),
                ),
              ]),
            ),
            if (_veioDeRecorrencia)
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF4FB),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Cores.azul.withValues(alpha: 0.25)),
                ),
                child: const Row(children: [
                  Icon(Icons.autorenew, size: 18, color: Cores.azul),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text('Este culto veio de uma programação recorrente; a edição vale só para este dia.',
                        style: TextStyle(fontSize: 13, color: Cores.azul)),
                  ),
                ]),
              ),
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
              subtitle: const Text('Aparece em "Cultos desta semana" na página de eventos.'),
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
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _descricao,
              maxLines: 4,
              decoration: const InputDecoration(labelText: 'Observações (opcional)', hintText: 'Preletor, tema, traje...'),
            ),
            if (!_editando) ...[
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                value: _repetir,
                decoration: const InputDecoration(labelText: 'Repetir'),
                items: const [
                  DropdownMenuItem(value: 'nao', child: Text('Não repetir')),
                  DropdownMenuItem(value: 'semanal', child: Text('Toda semana')),
                  DropdownMenuItem(value: 'mensal', child: Text('Todo mês (mesmo dia)')),
                ],
                onChanged: (v) => setState(() => _repetir = v ?? 'nao'),
              ),
              if (_repetir != 'nao') ...[
                const SizedBox(height: 14),
                DropdownButtonFormField<int>(
                  value: _vezes,
                  decoration: const InputDecoration(labelText: 'Quantas vezes no total'),
                  items: [
                    for (final n in [2, 3, 4, 5, 6, 8, 10, 12, 16, 20, 26, 52])
                      DropdownMenuItem(value: n, child: Text('$n vezes')),
                  ],
                  onChanged: (v) => setState(() => _vezes = v ?? 4),
                ),
              ],
            ],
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
