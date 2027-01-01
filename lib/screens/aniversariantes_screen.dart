import 'package:flutter/material.dart';

import '../services/auth.dart';
import '../services/db.dart';
import '../theme.dart';
import '../util/imagem.dart';
import '../widgets/comum.dart';
import '../widgets/instalar_sql.dart';
import 'fotos_screen.dart' show CheckAutorizacao;

const _meses = [
  'Janeiro', 'Fevereiro', 'Março', 'Abril', 'Maio', 'Junho', //
  'Julho', 'Agosto', 'Setembro', 'Outubro', 'Novembro', 'Dezembro',
];
int _diasDoMes(int mes) => mes == 2 ? 29 : (const [4, 6, 9, 11].contains(mes) ? 30 : 31);

/// Aniversariantes mês a mês: nome, dia e foto (se tiver). O ano nunca é pedido.
class AniversariantesScreen extends StatefulWidget {
  final bool gerenciar;
  const AniversariantesScreen({super.key, this.gerenciar = false});
  @override
  State<AniversariantesScreen> createState() => _AniversariantesScreenState();
}

class _AniversariantesScreenState extends State<AniversariantesScreen> {
  List<Map<String, dynamic>>? _lista;
  Object? _erro;
  int _mes = DateTime.now().month;
  bool get _pode => widget.gerenciar && Auth.pode('aniversarios');

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final l = await Db.lista('aniversariantes');
      l.sort((a, b) => a['dia'] != b['dia']
          ? (a['dia'] as int).compareTo(b['dia'] as int)
          : (a['nome'] as String).compareTo(b['nome'] as String));
      if (!mounted) return;
      setState(() {
        _lista = l;
        _erro = null;
      });
    } catch (e) {
      if (mounted) setState(() => _erro = e);
    }
  }

  Future<void> _editar([Map<String, dynamic>? p]) async {
    final mes = await showDialog<int>(context: context, builder: (_) => _FormAniversario(p, _mes));
    if (mes == null || !mounted) return;
    setState(() => _mes = mes);
    await _carregar();
  }

  Future<void> _apagar(Map<String, dynamic> p) async {
    if (!await confirmar(context, 'Apagar ${p['nome']} dos aniversariantes?')) return;
    try {
      await Db.apagar('aniversariantes', p['id'] as int);
      if (p['caminho'] != null) await Db.apagarArquivo(p['caminho'] as String);
    } catch (_) {
      if (mounted) mostrarMsg(context, 'Não foi possível apagar. Tente de novo.');
    }
    await _carregar();
  }

  @override
  Widget build(BuildContext context) {
    final l = _lista;
    final falta = _erro != null && faltaInstalar(_erro!);
    return Scaffold(
      appBar: AppBar(title: const Text('Aniversariantes')),
      floatingActionButton: _pode && l != null
          ? FloatingActionButton.extended(
              onPressed: _editar, icon: const Icon(Icons.add), label: const Text('Adicionar pessoa'))
          : null,
      body: falta && widget.gerenciar
          ? FaltaInstalar('007_fotos_aniversariantes.sql', 'Pronto! Fotos e aniversariantes instalado.', _carregar)
          : falta
              ? const Vazio(texto: 'Nenhum aniversariante cadastrado ainda.', icone: Icons.cake_outlined)
              : _erro != null
                  ? ErroView(mensagem: '$_erro', onTentar: _carregar)
                  : l == null
                      ? const Carregando()
                      : _agenda(l),
    );
  }

  Widget _agenda(List<Map<String, dynamic>> l) {
    final doMes = l.where((p) => p['mes'] == _mes).toList();
    final hoje = DateTime.now();
    return Centralizado(
      child: ListView(padding: const EdgeInsets.fromLTRB(12, 14, 12, 96), children: [
        GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 1.7,
          children: [
            for (var m = 1; m <= 12; m++)
              _BotaoMes(
                  nome: _meses[m - 1],
                  quantos: l.where((p) => p['mes'] == m).length,
                  marcado: m == _mes,
                  onTap: () => setState(() => _mes = m)),
          ],
        ),
        const SizedBox(height: 18),
        Text(_meses[_mes - 1],
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Cores.principal)),
        const SizedBox(height: 8),
        if (doMes.isEmpty)
          const Vazio(texto: 'Nenhum aniversariante neste mês.', icone: Icons.cake_outlined),
        for (final p in doMes) _pessoa(p, hoje.month == _mes && hoje.day == p['dia']),
      ]),
    );
  }

  Widget _pessoa(Map<String, dynamic> p, bool hoje) {
    final nome = p['nome'] as String;
    final inicial = Text(nome.trim().substring(0, 1).toUpperCase(),
        style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w600));
    return Card(
      color: hoje ? const Color(0xFFFFF3D6) : Colors.white,
      surfaceTintColor: Colors.white,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(children: [
          Container(
            width: 56,
            height: 56,
            alignment: Alignment.center,
            clipBehavior: Clip.antiAlias,
            decoration: const BoxDecoration(color: Cores.principal, shape: BoxShape.circle),
            child: p['caminho'] == null
                ? inicial
                : Image.network(Db.linkArquivo(p['caminho'] as String),
                    width: 56, height: 56, fit: BoxFit.cover, errorBuilder: (_, __, ___) => inicial),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(nome, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              Text(hoje ? 'Hoje! Parabéns! 🎉' : 'Dia ${p['dia']}',
                  style: TextStyle(color: hoje ? const Color(0xFF8A6A00) : Colors.black54)),
            ]),
          ),
          if (_pode) ...[
            IconButton(tooltip: 'Editar $nome', onPressed: () => _editar(p), icon: const Icon(Icons.edit_outlined)),
            IconButton(
                tooltip: 'Apagar $nome',
                color: const Color(0xFFC62828),
                onPressed: () => _apagar(p),
                icon: const Icon(Icons.delete_outline)),
          ],
        ]),
      ),
    );
  }
}

class _BotaoMes extends StatelessWidget {
  final String nome;
  final int quantos;
  final bool marcado;
  final VoidCallback onTap;
  const _BotaoMes({required this.nome, required this.quantos, required this.marcado, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: marcado,
        label: '$nome, $quantos',
        excludeSemantics: true,
        child: Material(
          color: marcado ? Cores.principal : Colors.white,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onTap,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(nome.substring(0, 3),
                  style: TextStyle(fontWeight: FontWeight.w700, color: marcado ? Colors.white : Cores.principal)),
              Text(quantos == 0 ? '–' : '$quantos',
                  style: TextStyle(fontSize: 12, color: marcado ? Colors.white70 : Colors.black54)),
            ]),
          ),
        ),
      );
}

class _FormAniversario extends StatefulWidget {
  final Map<String, dynamic>? pessoa;
  final int mes;
  const _FormAniversario(this.pessoa, this.mes);
  @override
  State<_FormAniversario> createState() => _FormAniversarioState();
}

class _FormAniversarioState extends State<_FormAniversario> {
  late final _nome = TextEditingController(text: widget.pessoa?['nome'] as String?);
  late int _mes = widget.pessoa?['mes'] as int? ?? widget.mes;
  late int _dia = widget.pessoa?['dia'] as int? ?? 1;
  late String? _caminho = widget.pessoa?['caminho'] as String?;
  late bool _autorizado = widget.pessoa != null;
  Imagem? _nova;
  bool _salvando = false;
  String? _erro;

  @override
  void dispose() {
    _nome.dispose();
    super.dispose();
  }

  Future<void> _escolherFoto() async {
    final (l, recusadas) = await escolherImagens(lado: 500);
    if (!mounted) return;
    setState(() {
      if (l.isNotEmpty) _nova = l.first;
      _erro = recusadas > 0 ? 'Essa imagem não serve. Use JPG, PNG ou WEBP.' : null;
    });
  }

  Future<void> _salvar() async {
    if (_nome.text.trim().length < 2) return setState(() => _erro = 'Digite o nome.');
    setState(() => _salvando = true);
    final antigo = widget.pessoa?['caminho'] as String?;
    String? enviado;
    try {
      if (_nova != null) enviado = await Db.enviarImagem('aniversarios', _nova!);
      final novo = enviado ?? _caminho;
      final dados = {'nome': _nome.text.trim(), 'dia': _dia, 'mes': _mes, 'caminho': novo, 'autorizado': true};
      widget.pessoa == null
          ? await Db.inserir('aniversariantes', dados)
          : await Db.atualizar('aniversariantes', widget.pessoa!['id'] as int, dados);
      enviado = null;
      if (antigo != null && antigo != novo) {
        try {
          await Db.apagarArquivo(antigo);
        } catch (_) {}
      }
      if (mounted) Navigator.pop(context, _mes);
    } catch (_) {
      if (enviado != null) {
        try {
          await Db.apagarArquivo(enviado);
        } catch (_) {}
      }
      if (mounted) {
        setState(() {
          _salvando = false;
          _erro = 'Não foi possível salvar. Verifique a internet e tente de novo.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final temFoto = _nova != null || _caminho != null;
    return AlertDialog(
      title: Text(widget.pessoa == null ? 'Novo aniversariante' : 'Editar aniversariante'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(height: 6),
            TextField(
                controller: _nome,
                maxLength: 80,
                decoration: const InputDecoration(labelText: 'Nome', border: OutlineInputBorder(), counterText: '')),
            const SizedBox(height: 14),
            Row(children: [
              SizedBox(
                width: 96,
                child: DropdownButtonFormField<int>(
                  key: ValueKey(_mes),
                  value: _dia,
                  decoration: const InputDecoration(labelText: 'Dia', border: OutlineInputBorder()),
                  items: [for (var d = 1; d <= _diasDoMes(_mes); d++) DropdownMenuItem(value: d, child: Text('$d'))],
                  onChanged: (v) => _dia = v!,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonFormField<int>(
                  value: _mes,
                  decoration: const InputDecoration(labelText: 'Mês', border: OutlineInputBorder()),
                  items: [for (var m = 1; m <= 12; m++) DropdownMenuItem(value: m, child: Text(_meses[m - 1]))],
                  onChanged: (v) => setState(() {
                    _mes = v!;
                    _dia = _dia.clamp(1, _diasDoMes(_mes));
                  }),
                ),
              ),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              if (temFoto)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: ClipOval(
                    child: _nova != null
                        ? Image.memory(_nova!.bytes, width: 56, height: 56, fit: BoxFit.cover)
                        : Image.network(Db.linkArquivo(_caminho!), width: 56, height: 56, fit: BoxFit.cover),
                  ),
                ),
              Expanded(
                child: OutlinedButton.icon(
                    onPressed: _escolherFoto,
                    icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                    label: Text(temFoto ? 'Trocar foto' : 'Foto (opcional)')),
              ),
              if (temFoto)
                IconButton(
                    tooltip: 'Tirar a foto',
                    onPressed: () => setState(() {
                          _nova = null;
                          _caminho = null;
                        }),
                    icon: const Icon(Icons.close)),
            ]),
            CheckAutorizacao('A pessoa autorizou aparecer no site. Se for criança, os pais autorizaram.', _autorizado,
                (v) => setState(() => _autorizado = v)),
            if (_erro != null) Text(_erro!, style: const TextStyle(color: Color(0xFFC62828))),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: _salvando ? null : () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(
            onPressed: _autorizado && !_salvando ? _salvar : null, child: Text(_salvando ? 'Salvando...' : 'Salvar')),
      ],
    );
  }
}
