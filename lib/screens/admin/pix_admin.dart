import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../services/db.dart';
import '../../theme.dart';
import '../../util/pix.dart';
import '../../widgets/comum.dart';
import '../../widgets/instalar_sql.dart';

Future<void> _instalar(BuildContext context) =>
    mostrarInstalacao(context, '006_varios_pix.sql', 'Pronto! Vários PIX instalado.');

/// Ofertas (PIX): um PIX para cada grupo, com nome e horário para abrir e fechar sozinho.
class PixAdmin extends StatefulWidget {
  const PixAdmin({super.key});
  @override
  State<PixAdmin> createState() => _PixAdminState();
}

class _PixAdminState extends State<PixAdmin> {
  List<Pix>? _lista;
  Object? _erro;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final l = await Db.pixTodos();
      if (!mounted) return;
      setState(() {
        _lista = l;
        _erro = null;
      });
    } catch (e) {
      if (mounted) setState(() => _erro = e);
    }
  }

  Future<void> _editar([Pix? p]) async {
    final salvou =
        await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => _FormPix(p)));
    if (salvou != true || !mounted) return;
    await _carregar();
    if (mounted) mostrarMsg(context, 'PIX salvo. Antes de divulgar, escaneie o QR Code em Ofertar e confira o nome.');
  }

  Future<void> _fazer(Future<void> Function() acao) async {
    try {
      await acao();
    } catch (_) {
      if (mounted) mostrarMsg(context, 'Não foi possível concluir. Verifique a internet e tente de novo.');
    }
    await _carregar();
  }

  (String, Color) _situacao(Pix p) {
    if (!p.ativo) return ('Desligado', Colors.black54);
    if (p.aberto) return ('Aberto agora', const Color(0xFF15803D));
    if (p.encerrado(DateTime.now())) return ('Encerrado', Colors.black54);
    return ('Fechado, abre no horário', const Color(0xFF8A6A00));
  }

  @override
  Widget build(BuildContext context) {
    final l = _lista;
    final falta = _erro != null && faltaInstalar(_erro!);
    return Scaffold(
      appBar: AppBar(title: const Text('Ofertas (PIX)')),
      floatingActionButton: l == null || _erro != null
          ? null
          : FloatingActionButton.extended(
              onPressed: _editar, icon: const Icon(Icons.add), label: const Text('Adicionar novo PIX')),
      body: falta
          ? Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Vazio(texto: 'Falta um passo no Supabase para usar vários PIX.', icone: Icons.build_outlined),
                FilledButton(onPressed: () => _instalar(context), child: const Text('Ver como fazer')),
                TextButton(onPressed: _carregar, child: const Text('Já fiz, tentar de novo')),
              ]),
            )
          : _erro != null
              ? ErroView(mensagem: '$_erro', onTentar: _carregar)
              : l == null
                  ? const Carregando()
                  : Centralizado(
                      child: ListView(padding: const EdgeInsets.fromLTRB(12, 14, 12, 96), children: [
                        const Padding(
                          padding: EdgeInsets.fromLTRB(4, 0, 4, 10),
                          child: Text('Crie um PIX para cada grupo. Fora do horário, a chave some do site sozinha.',
                              style: TextStyle(color: Colors.black54)),
                        ),
                        if (l.isEmpty) const Vazio(texto: 'Nenhum PIX cadastrado.', icone: Icons.qr_code_2),
                        for (final p in l) _cartao(p),
                      ]),
                    ),
    );
  }

  Widget _cartao(Pix p) {
    final (situacao, cor) = _situacao(p);
    return Card(
      color: Colors.white,
      surfaceTintColor: Colors.white,
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(p.nome, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
            Icon(Icons.circle, size: 10, color: cor),
            const SizedBox(width: 6),
            Text(situacao, style: TextStyle(color: cor, fontWeight: FontWeight.w600, fontSize: 13)),
            const SizedBox(width: 8),
          ]),
          const SizedBox(height: 4),
          Text('${p.quando[0].toUpperCase()}${p.quando.substring(1)}'),
          Text(p.chave, style: const TextStyle(color: Colors.black54)),
          Text('Titular: ${p.titular}', style: const TextStyle(color: Colors.black54)),
          if (p.alteradoPor != null && p.alteradoEm != null)
            Text('Última mudança: ${p.alteradoPor}, ${DateFormat('dd/MM').format(p.alteradoEm!)} às '
                '${DateFormat('HH:mm').format(p.alteradoEm!)}',
                style: const TextStyle(color: Colors.black45, fontSize: 12)),
          Wrap(children: [
            TextButton.icon(
                onPressed: () => _editar(p), icon: const Icon(Icons.edit_outlined, size: 18), label: const Text('Editar')),
            TextButton.icon(
              onPressed: () => _fazer(() => Db.atualizar('pix_chaves', p.id, {'ativo': !p.ativo})),
              icon: const Icon(Icons.power_settings_new, size: 18),
              label: Text(p.ativo ? 'Desligar' : 'Ligar'),
            ),
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: const Color(0xFFC62828)),
              onPressed: () async {
                if (await confirmar(context, 'Excluir o PIX "${p.nome}"?', sim: 'Excluir')) {
                  await _fazer(() => Db.apagar('pix_chaves', p.id));
                }
              },
              icon: const Icon(Icons.delete_outline, size: 18),
              label: const Text('Excluir'),
            ),
          ]),
        ]),
      ),
    );
  }
}

class _FormPix extends StatefulWidget {
  final Pix? pix;
  const _FormPix(this.pix);
  @override
  State<_FormPix> createState() => _FormPixState();
}

class _FormPixState extends State<_FormPix> {
  static const _sugestoes = ['Geral', 'Família', 'Jovens', 'Crianças', 'Missões', 'EBD', 'Senhoras', 'Senhores'];
  final _form = GlobalKey<FormState>();
  late final Pix? _p = widget.pix;
  late final _nome = TextEditingController(text: _p?.nome);
  late final _chave = TextEditingController(text: _p?.chave);
  late final _titular = TextEditingController(text: _p?.titular);
  late final _banco = TextEditingController(text: _p?.banco);
  late final _cidade = TextEditingController(text: _p?.cidade ?? 'Palmas');
  late final _mensagem = TextEditingController(text: _p?.mensagem);
  late String _tipo = _p?.tipo ?? 'aleatoria';
  late String _modo = _p?.modo ?? 'sempre';
  late DateTime? _data = _p?.data;
  late final Set<int> _dias = {...?_p?.dias};
  late String _inicio = _p?.horaInicio ?? '19:00';
  late String _fim = _p?.horaFim ?? '21:30';
  bool _salvando = false;
  String? _erro;

  @override
  void dispose() {
    for (final c in [_nome, _chave, _titular, _banco, _cidade, _mensagem]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _conferirHorario() {
    if (_modo == 'sempre') return null;
    if (_modo == 'data' && _data == null) return 'Escolha o dia.';
    if (_modo == 'semanal' && _dias.isEmpty) return 'Marque pelo menos um dia da semana.';
    if (_inicio == _fim) return 'O horário de abrir e o de fechar não podem ser iguais.';
    final p = Pix(id: 0, nome: '', modo: _modo, data: _data, horaInicio: _inicio, horaFim: _fim);
    if (p.encerrado(DateTime.now())) return 'Esse dia e horário já passaram.';
    return null;
  }

  Future<void> _salvar() async {
    final campos = _form.currentState!.validate();
    final horario = _conferirHorario();
    setState(() => _erro = horario ?? (campos ? null : 'Confira os campos em vermelho.'));
    if (_erro != null) return;
    String? v(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    final sempre = _modo == 'sempre';
    final dados = <String, dynamic>{
      'nome': v(_nome),
      'tipo': _tipo,
      'chave': normalizarChavePix(_chave.text, _tipo),
      'titular': v(_titular),
      'banco': v(_banco),
      'cidade': v(_cidade),
      'mensagem': v(_mensagem),
      'modo': _modo,
      'data': _modo == 'data' ? DateFormat('yyyy-MM-dd').format(_data!) : null,
      'dias': _modo == 'semanal' ? (_dias.toList()..sort()) : <int>[],
      'hora_inicio': sempre ? null : _inicio,
      'hora_fim': sempre ? null : _fim,
    };
    setState(() => _salvando = true);
    try {
      _p == null ? await Db.inserir('pix_chaves', dados) : await Db.atualizar('pix_chaves', _p.id, dados);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _salvando = false;
          _erro = 'Não foi possível salvar. Verifique a internet e tente de novo.';
        });
      }
    }
  }

  Future<void> _escolherHora(bool inicio) async {
    final h = (inicio ? _inicio : _fim).split(':').map(int.parse).toList();
    final r = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: h[0], minute: h[1]),
      initialEntryMode: TimePickerEntryMode.input,
      helpText: inicio ? 'Abre às' : 'Fecha às',
      builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: w!),
    );
    if (r == null) return;
    final t = '${r.hour.toString().padLeft(2, '0')}:${r.minute.toString().padLeft(2, '0')}';
    setState(() => inicio ? _inicio = t : _fim = t);
  }

  Future<void> _escolherData() async {
    final hoje = DateUtils.dateOnly(DateTime.now());
    final r = await showDatePicker(
      context: context,
      initialDate: _data == null || _data!.isBefore(hoje) ? hoje : _data!,
      firstDate: hoje,
      lastDate: DateTime(hoje.year + 2, 12, 31),
    );
    if (r != null) setState(() => _data = r);
  }

  Widget _campo(TextEditingController c, String rotulo, {String? dica, int max = 80, bool obrigatorio = true, int linhas = 1}) =>
      Padding(
        padding: const EdgeInsets.only(top: 14),
        child: TextFormField(
          controller: c,
          maxLength: max,
          maxLines: linhas,
          decoration: InputDecoration(labelText: rotulo, hintText: dica, border: const OutlineInputBorder(), counterText: ''),
          validator: (v) => obrigatorio && (v ?? '').trim().length < 2 ? 'Preencha este campo' : null,
        ),
      );

  Widget _titulo(String t) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 8),
        child: Text(t, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Cores.azul)),
      );

  @override
  Widget build(BuildContext context) {
    const curtos = ['Dom', 'Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb'];
    return Scaffold(
      appBar: AppBar(title: Text(_p == null ? 'Novo PIX' : 'Editar PIX')),
      body: Centralizado(
        max: 520,
        child: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
            _campo(_nome, 'Nome deste PIX', dica: 'Ex.: Culto da Família', max: 40),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final s in _sugestoes) ActionChip(label: Text(s), onPressed: () => setState(() => _nome.text = s)),
            ]),
            _titulo('Chave'),
            DropdownButtonFormField<String>(
              value: _tipo,
              decoration: const InputDecoration(labelText: 'Tipo da chave', border: OutlineInputBorder()),
              items: const [
                DropdownMenuItem(value: 'aleatoria', child: Text('Aleatória')),
                DropdownMenuItem(value: 'cnpj', child: Text('CNPJ')),
                DropdownMenuItem(value: 'cpf', child: Text('CPF')),
                DropdownMenuItem(value: 'telefone', child: Text('Celular')),
                DropdownMenuItem(value: 'email', child: Text('E-mail')),
              ],
              onChanged: (v) => setState(() => _tipo = v!),
            ),
            if (_tipo == 'cpf' || _tipo == 'telefone' || _tipo == 'email')
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text('Essa chave fica visível para todos no site. A aleatória não mostra dados pessoais.',
                    style: TextStyle(color: Color(0xFF8A6A00), fontSize: 13)),
              ),
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: TextFormField(
                controller: _chave,
                decoration: const InputDecoration(
                    labelText: 'Chave PIX', hintText: 'Copie do app do banco e cole aqui', border: OutlineInputBorder()),
                validator: (v) => erroChavePix(v ?? '', _tipo),
              ),
            ),
            _campo(_titular, 'Nome do titular (igual ao do banco)'),
            _campo(_banco, 'Banco (opcional)', max: 60, obrigatorio: false),
            _campo(_cidade, 'Cidade', max: 40),
            _titulo('Quando fica aberto'),
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 'sempre', label: Text('Sempre')),
                ButtonSegment(value: 'data', label: Text('Só num dia')),
                ButtonSegment(value: 'semanal', label: Text('Toda semana')),
              ],
              selected: {_modo},
              onSelectionChanged: (s) => setState(() => _modo = s.first),
            ),
            if (_modo == 'data')
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: OutlinedButton.icon(
                  onPressed: _escolherData,
                  icon: const Icon(Icons.calendar_today, size: 18),
                  label: Text(_data == null
                      ? 'Escolher o dia'
                      : '${diasSemana[_data!.weekday % 7]}, ${DateFormat('dd/MM/yyyy').format(_data!)}'),
                ),
              ),
            if (_modo == 'semanal')
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Wrap(spacing: 6, runSpacing: 6, children: [
                  for (var i = 0; i < 7; i++)
                    FilterChip(
                      label: Text(curtos[i]),
                      selected: _dias.contains(i),
                      onSelected: (v) => setState(() => v ? _dias.add(i) : _dias.remove(i)),
                    ),
                ]),
              ),
            if (_modo != 'sempre') ...[
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                    child: OutlinedButton(
                        onPressed: () => _escolherHora(true), child: Text('Abre às ${horaCurta(_inicio)}'))),
                const SizedBox(width: 10),
                Expanded(
                    child: OutlinedButton(
                        onPressed: () => _escolherHora(false), child: Text('Fecha às ${horaCurta(_fim)}'))),
              ]),
              if (_fim.compareTo(_inicio) < 0)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text('Fecha no dia seguinte, depois da meia-noite.', style: TextStyle(color: Colors.black54)),
                ),
            ],
            const SizedBox(height: 8),
            _campo(_mensagem, 'Mensagem para quem vai ofertar (opcional)', max: 500, obrigatorio: false, linhas: 3),
            if (_erro != null)
              Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Text(_erro!, style: const TextStyle(color: Color(0xFFC62828)))),
            const SizedBox(height: 18),
            FilledButton(onPressed: _salvando ? null : _salvar, child: Text(_salvando ? 'Salvando...' : 'Salvar')),
          ]),
        ),
      ),
    );
  }
}
