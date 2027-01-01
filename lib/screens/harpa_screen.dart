import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import '../widgets/comum.dart';

/// Um hino. [estrofes] vazio = a letra ainda tem direitos autorais: abre no harpacrista.org.
class Hino {
  final int numero;
  final String titulo;
  final String? autor;
  final List<String> estrofes; // as que começam com "*" são o coro
  const Hino(this.numero, this.titulo, this.autor, this.estrofes);

  static Hino fromJson(Map<String, dynamic> j) =>
      Hino(j['n'] as int, j['t'] as String, j['a'] as String?, List<String>.from(j['l'] as List? ?? const []));

  String get link => 'https://www.harpacrista.org/$numero';
}

const totalHinos = 640;

/// "15" -> 15. Só aceita número de 1 a 640; qualquer outra coisa devolve null.
int? numeroDoHino(String s) {
  if (!RegExp(r'^[0-9]{1,3}$').hasMatch(s)) return null;
  final n = int.parse(s);
  return n >= 1 && n <= totalHinos ? n : null;
}

class HarpaScreen extends StatefulWidget {
  const HarpaScreen({super.key});
  @override
  State<HarpaScreen> createState() => _HarpaScreenState();
}

class _HarpaScreenState extends State<HarpaScreen> {
  final _busca = TextEditingController();
  List<Hino>? _hinos;
  bool _falhou = false;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _busca.dispose();
    super.dispose();
  }

  Future<void> _carregar() async {
    setState(() => _falhou = false);
    try {
      final j = jsonDecode(await rootBundle.loadString('assets/harpa.json')) as List;
      if (mounted) setState(() => _hinos = [for (final h in j) Hino.fromJson(h as Map<String, dynamic>)]);
    } catch (_) {
      if (mounted) setState(() => _falhou = true);
    }
  }

  void _abrir(Hino h) {
    FocusScope.of(context).unfocus();
    h.estrofes.isEmpty
        ? abrirLink(context, h.link)
        : Navigator.push(context, MaterialPageRoute(builder: (_) => _HinoScreen(h)));
  }

  @override
  Widget build(BuildContext context) {
    final todos = _hinos;
    final t = _busca.text;
    final n = numeroDoHino(t);
    return Scaffold(
      appBar: AppBar(title: const Text('Harpa Cristã')),
      body: _falhou
          ? ErroView(mensagem: 'Confira a internet e tente de novo.', onTentar: _carregar)
          : todos == null
              ? const Carregando()
              : Centralizado(
                  child: Column(children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      child: TextField(
                        controller: _busca,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.search,
                        // só números, no máximo 3: letra, símbolo ou script nem entra no campo
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
                        onChanged: (_) => setState(() {}),
                        onSubmitted: (_) => n == null ? null : _abrir(todos[n - 1]),
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                        decoration: InputDecoration(
                          labelText: 'Número do hino',
                          hintText: '1 a $totalHinos',
                          filled: true,
                          fillColor: Colors.white,
                          border: const OutlineInputBorder(),
                          prefixIcon: const Icon(Icons.search),
                          errorText: t.isNotEmpty && n == null ? 'A Harpa vai do hino 1 ao $totalHinos.' : null,
                          suffixIcon: t.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: 'Limpar',
                                  onPressed: () => setState(_busca.clear),
                                  icon: const Icon(Icons.close)),
                        ),
                      ),
                    ),
                    Expanded(child: _lista(t.isEmpty ? todos : [if (n != null) todos[n - 1]])),
                  ]),
                ),
    );
  }

  Widget _lista(List<Hino> l) => ListView.separated(
        padding: const EdgeInsets.only(bottom: 24),
        itemCount: l.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (_, i) {
          final h = l[i];
          return ListTile(
            leading: SizedBox(
              width: 44,
              child: Text('${h.numero}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Color(0xFF8A6A00))),
            ),
            title: Text(h.titulo),
            subtitle: h.estrofes.isEmpty ? const Text('Abre no harpacrista.org') : null,
            trailing: Icon(h.estrofes.isEmpty ? Icons.open_in_new : Icons.chevron_right, size: 20),
            onTap: () => _abrir(h),
          );
        },
      );
}

class _HinoScreen extends StatefulWidget {
  final Hino hino;
  const _HinoScreen(this.hino);
  @override
  State<_HinoScreen> createState() => _HinoScreenState();
}

class _HinoScreenState extends State<_HinoScreen> {
  static double _tamanho = 19;

  @override
  Widget build(BuildContext context) {
    final h = widget.hino;
    var estrofe = 0;
    return Scaffold(
      appBar: AppBar(
        title: Text('Hino ${h.numero}'),
        actions: [
          IconButton(
              tooltip: 'Letra menor',
              icon: const Icon(Icons.text_decrease),
              onPressed: () => setState(() => _tamanho = (_tamanho - 2).clamp(13.0, 35.0))),
          IconButton(
              tooltip: 'Letra maior',
              icon: const Icon(Icons.text_increase),
              onPressed: () => setState(() => _tamanho = (_tamanho + 2).clamp(13.0, 35.0))),
        ],
      ),
      body: Centralizado(
        max: 720,
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 20, 20, 32), children: [
          Text(h.titulo,
              style: TextStyle(fontSize: _tamanho * 1.35, fontWeight: FontWeight.w700, color: Cores.azul)),
          const SizedBox(height: 18),
          for (final e in h.estrofes)
            if (e.startsWith('*'))
              Container(
                margin: const EdgeInsets.only(bottom: 18),
                padding: const EdgeInsets.fromLTRB(14, 8, 0, 8),
                decoration: const BoxDecoration(border: Border(left: BorderSide(color: Cores.dourado, width: 4))),
                child: Text(e.substring(1),
                    style: TextStyle(fontSize: _tamanho, height: 1.5, fontWeight: FontWeight.w600)),
              )
            else
              Padding(
                padding: const EdgeInsets.only(bottom: 18),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(
                    width: _tamanho * 1.5,
                    child: Text('${++estrofe}',
                        style: TextStyle(
                            fontSize: _tamanho, height: 1.5, color: const Color(0xFF8A6A00), fontWeight: FontWeight.w700)),
                  ),
                  Expanded(child: Text(e, style: TextStyle(fontSize: _tamanho, height: 1.5))),
                ]),
              ),
          if (h.autor != null)
            Text('Autor ou tradutor: ${h.autor} · domínio público',
                style: const TextStyle(color: Colors.black54, fontSize: 13)),
        ]),
      ),
    );
  }
}
