import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import '../widgets/comum.dart';

/// Bíblia Livre (Textus Receptus), licença CC BY 3.0 BR. O texto fica no próprio site, um arquivo por livro:
/// assets/biblia/MAT.json = {"titulos": {"3": "Salmo de Davi..."}, "capitulos": [["versículo 1", ...], ...]}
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
  static double _tamanho = 18;

  late int _cap = widget.capitulo;
  Map<String, dynamic>? _livro;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    setState(() => _erro = null);
    try {
      final j = jsonDecode(await rootBundle.loadString('assets/biblia/${widget.livro.id}.json'));
      if (mounted) setState(() => _livro = j as Map<String, dynamic>);
    } catch (_) {
      if (mounted) setState(() => _erro = 'Não foi possível abrir o texto. Confira a internet e tente de novo.');
    }
  }

  void _ir(int delta) {
    final n = _cap + delta;
    if (n < 1 || n > widget.livro.capitulos) return;
    setState(() => _cap = n);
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
          : _livro == null
              ? const Carregando()
              : _texto(),
    );
  }

  /// Um versículo por linha, com o número numa coluna à esquerda
  Widget _texto() {
    final versos = List<String>.from((_livro!['capitulos'] as List)[_cap - 1] as List);
    final titulo = (_livro!['titulos'] as Map)['$_cap'] as String?;
    return Centralizado(
      max: 720,
      child: SelectionArea(
        child: ListView.builder(
          key: ValueKey(_cap), // capítulo novo começa do alto
          padding: const EdgeInsets.fromLTRB(12, 20, 20, 24),
          itemCount: versos.length + 2,
          itemBuilder: (context, i) {
            if (i == 0) {
              return Padding(
                padding: const EdgeInsets.only(left: 8, bottom: 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${widget.livro.nome} $_cap',
                      style: TextStyle(fontSize: _tamanho * 1.4, fontWeight: FontWeight.w700, color: Cores.principal)),
                  if (titulo != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(titulo,
                          style: TextStyle(fontSize: _tamanho * 0.85, fontStyle: FontStyle.italic, color: Colors.black54)),
                    ),
                ]),
              );
            }
            if (i == versos.length + 1) {
              return const Padding(
                padding: EdgeInsets.only(top: 20),
                child: Text('Bíblia Livre (Textus Receptus) · © 2018 Diego Santos, Mario Sérgio e Marco Teles · CC BY 3.0 BR',
                    textAlign: TextAlign.center, style: TextStyle(color: Colors.black54, fontSize: 12)),
              );
            }
            return Padding(
              padding: EdgeInsets.only(bottom: _tamanho * 0.55),
              child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                SizedBox(
                  width: _tamanho * 1.7,
                  child: Text('$i',
                      textAlign: TextAlign.right,
                      style: TextStyle(
                          fontSize: _tamanho * 0.7, color: const Color(0xFF8A6A00), fontWeight: FontWeight.bold)),
                ),
                SizedBox(width: _tamanho * 0.6),
                Expanded(
                  child: Text(versos[i - 1],
                      style: TextStyle(fontSize: _tamanho, height: 1.5, color: Colors.black87)),
                ),
              ]),
            );
          },
        ),
      ),
    );
  }
}
