import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../theme.dart';
import '../widgets/comum.dart';

/// Bíblia Almeida (Revista e Corrigida, 1911 — domínio público), via bible-api.com
class Livro {
  final String id;
  final String nome;
  final int capitulos;
  const Livro(this.id, this.nome, this.capitulos);
}

const livros = <Livro>[
  Livro('GEN', 'Gênesis', 50), Livro('EXO', 'Êxodo', 40), Livro('LEV', 'Levítico', 27),
  Livro('NUM', 'Números', 36), Livro('DEU', 'Deuteronômio', 34), Livro('JOS', 'Josué', 24),
  Livro('JDG', 'Juízes', 21), Livro('RUT', 'Rute', 4), Livro('1SA', '1 Samuel', 31),
  Livro('2SA', '2 Samuel', 24), Livro('1KI', '1 Reis', 22), Livro('2KI', '2 Reis', 25),
  Livro('1CH', '1 Crônicas', 29), Livro('2CH', '2 Crônicas', 36), Livro('EZR', 'Esdras', 10),
  Livro('NEH', 'Neemias', 13), Livro('EST', 'Ester', 10), Livro('JOB', 'Jó', 42),
  Livro('PSA', 'Salmos', 150), Livro('PRO', 'Provérbios', 31), Livro('ECC', 'Eclesiastes', 12),
  Livro('SNG', 'Cânticos', 8), Livro('ISA', 'Isaías', 66), Livro('JER', 'Jeremias', 52),
  Livro('LAM', 'Lamentações', 5), Livro('EZK', 'Ezequiel', 48), Livro('DAN', 'Daniel', 12),
  Livro('HOS', 'Oseias', 14), Livro('JOL', 'Joel', 3), Livro('AMO', 'Amós', 9),
  Livro('OBA', 'Obadias', 1), Livro('JON', 'Jonas', 4), Livro('MIC', 'Miqueias', 7),
  Livro('NAM', 'Naum', 3), Livro('HAB', 'Habacuque', 3), Livro('ZEP', 'Sofonias', 3),
  Livro('HAG', 'Ageu', 2), Livro('ZEC', 'Zacarias', 14), Livro('MAL', 'Malaquias', 4),
  // Novo Testamento
  Livro('MAT', 'Mateus', 28), Livro('MRK', 'Marcos', 16), Livro('LUK', 'Lucas', 24),
  Livro('JHN', 'João', 21), Livro('ACT', 'Atos', 28), Livro('ROM', 'Romanos', 16),
  Livro('1CO', '1 Coríntios', 16), Livro('2CO', '2 Coríntios', 13), Livro('GAL', 'Gálatas', 6),
  Livro('EPH', 'Efésios', 6), Livro('PHP', 'Filipenses', 4), Livro('COL', 'Colossenses', 4),
  Livro('1TH', '1 Tessalonicenses', 5), Livro('2TH', '2 Tessalonicenses', 3), Livro('1TI', '1 Timóteo', 6),
  Livro('2TI', '2 Timóteo', 4), Livro('TIT', 'Tito', 3), Livro('PHM', 'Filemom', 1),
  Livro('HEB', 'Hebreus', 13), Livro('JAS', 'Tiago', 5), Livro('1PE', '1 Pedro', 5),
  Livro('2PE', '2 Pedro', 3), Livro('1JN', '1 João', 5), Livro('2JN', '2 João', 1),
  Livro('3JN', '3 João', 1), Livro('JUD', 'Judas', 1), Livro('REV', 'Apocalipse', 22),
];

class BibliaScreen extends StatelessWidget {
  const BibliaScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final at = livros.sublist(0, 39);
    final nt = livros.sublist(39);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Bíblia Sagrada'),
          bottom: const TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Cores.dourado,
            tabs: [Tab(text: 'Antigo Testamento'), Tab(text: 'Novo Testamento')],
          ),
        ),
        body: TabBarView(children: [_ListaLivros(at), _ListaLivros(nt)]),
      ),
    );
  }
}

class _ListaLivros extends StatelessWidget {
  final List<Livro> lista;
  const _ListaLivros(this.lista);

  @override
  Widget build(BuildContext context) {
    return Centralizado(
      child: ListView.separated(
        itemCount: lista.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, i) {
          final l = lista[i];
          return ListTile(
            title: Text(l.nome),
            trailing: Text('${l.capitulos} cap.', style: const TextStyle(color: Colors.black54)),
            onTap: () {
              if (l.capitulos == 1) {
                Navigator.push(context, MaterialPageRoute(builder: (_) => LeituraScreen(livro: l, capitulo: 1)));
              } else {
                Navigator.push(context, MaterialPageRoute(builder: (_) => _Capitulos(livro: l)));
              }
            },
          );
        },
      ),
    );
  }
}

class _Capitulos extends StatelessWidget {
  final Livro livro;
  const _Capitulos({required this.livro});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(livro.nome)),
      body: Centralizado(
        child: GridView.builder(
          padding: const EdgeInsets.all(12),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 64,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
          ),
          itemCount: livro.capitulos,
          itemBuilder: (context, i) => Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => LeituraScreen(livro: livro, capitulo: i + 1)),
              ),
              child: Center(child: Text('${i + 1}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
            ),
          ),
        ),
      ),
    );
  }
}

class LeituraScreen extends StatefulWidget {
  final Livro livro;
  final int capitulo;
  const LeituraScreen({super.key, required this.livro, required this.capitulo});
  @override
  State<LeituraScreen> createState() => _LeituraScreenState();
}

class _LeituraScreenState extends State<LeituraScreen> {
  static final Map<String, List<MapEntry<int, String>>> _cache = {};
  static double _tamanho = 18;

  late int _cap = widget.capitulo;
  List<MapEntry<int, String>>? _versos;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    setState(() {
      _versos = null;
      _erro = null;
    });
    final chave = '${widget.livro.id}/$_cap';
    try {
      if (!_cache.containsKey(chave)) {
        final r = await http.get(Uri.parse('https://bible-api.com/data/arc1911/$chave'));
        if (r.statusCode != 200) throw 'Servidor respondeu ${r.statusCode}. Tente em alguns segundos.';
        final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
        final vs = (j['verses'] as List)
            .map((v) => MapEntry((v['verse'] as num).toInt(), (v['text'] as String).replaceAll('\n', ' ').trim()))
            .toList();
        _cache[chave] = vs;
      }
      if (mounted) setState(() => _versos = _cache[chave]);
    } catch (e) {
      if (mounted) setState(() => _erro = '$e');
    }
  }

  void _ir(int delta) {
    final n = _cap + delta;
    if (n < 1 || n > widget.livro.capitulos) return;
    setState(() => _cap = n);
    _carregar();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.livro.nome} $_cap'),
        actions: [
          IconButton(
            tooltip: 'Letra menor',
            icon: const Icon(Icons.text_decrease),
            onPressed: () => setState(() => _tamanho = (_tamanho - 2).clamp(12.0, 34.0)),
          ),
          IconButton(
            tooltip: 'Letra maior',
            icon: const Icon(Icons.text_increase),
            onPressed: () => setState(() => _tamanho = (_tamanho + 2).clamp(12.0, 34.0)),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(children: [
            TextButton.icon(
              onPressed: _cap > 1 ? () => _ir(-1) : null,
              icon: const Icon(Icons.chevron_left),
              label: const Text('Anterior'),
            ),
            const Spacer(),
            TextButton.icon(
              onPressed: _cap < widget.livro.capitulos ? () => _ir(1) : null,
              icon: const Icon(Icons.chevron_right),
              label: const Text('Próximo'),
            ),
          ]),
        ),
      ),
      body: _erro != null
          ? ErroView(mensagem: _erro!, onTentar: _carregar)
          : _versos == null
              ? const Carregando()
              : Centralizado(
                  max: 720,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                    children: [
                      SelectableText.rich(
                        TextSpan(
                          style: TextStyle(fontSize: _tamanho, height: 1.6, color: Colors.black87),
                          children: [
                            for (final v in _versos!) ...[
                              TextSpan(
                                text: '${v.key} ',
                                style: TextStyle(
                                    fontSize: _tamanho * 0.65, color: const Color(0xFF8A6A00), fontWeight: FontWeight.bold),
                              ),
                              TextSpan(text: '${v.value} '),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      const Text('Almeida Revista e Corrigida (1911) · bible-api.com',
                          textAlign: TextAlign.center, style: TextStyle(color: Colors.black54, fontSize: 12)),
                    ],
                  ),
                ),
    );
  }
}
