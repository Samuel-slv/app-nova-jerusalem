import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import '../widgets/comum.dart';

/// Um hino. [estrofes] vazio = a letra não está liberada para publicar: a página leva ao Cifra Club.
class Hino {
  final int numero;
  final String titulo;
  final String tema; // chave de [temasDaHarpa]
  final String? autor;
  final List<String> estrofes; // as que começam com "*" são o coro
  const Hino(this.numero, this.titulo, this.tema, this.autor, this.estrofes);

  static Hino fromJson(Map<String, dynamic> j) => Hino(
    j['n'] as int,
    j['t'] as String,
    j['c'] as String,
    j['a'] as String?,
    List<String>.from(j['l'] as List? ?? const []),
  );

  /// Busca do Cifra Club com o nome e o número: lá cada hino aparece como "Chuvas de Graça - 1".
  /// (O endereço direto usa o nome e não segue um padrão para todos os hinos.)
  String get link => Uri.https('www.cifraclub.com.br', '/', {'q': '$titulo $numero Harpa Cristã'}).toString();

  /// Reserva, se o Cifra Club não achar o hino.
  String get linkBusca =>
      Uri.https('www.google.com', '/search', {'q': 'Harpa Cristã $numero "$titulo" letra'}).toString();
}

/// Separação feita por nós, para facilitar a escolha do hino. Não é a classificação oficial da Harpa.
const temasDaHarpa = <String, (String, IconData)>{
  'A': ('Louvor e adoração', Icons.music_note),
  'B': ('Convite à salvação', Icons.door_front_door_outlined),
  'D': ('Alegria da salvação', Icons.sentiment_satisfied_alt),
  'C': ('Cruz e sangue de Jesus', Icons.add),
  'E': ('Espírito Santo', Icons.local_fire_department_outlined),
  'H': ('Fé, consolo e cura', Icons.favorite_border),
  'I': ('Oração e consagração', Icons.back_hand_outlined),
  'K': ('Luta e vitória', Icons.shield_outlined),
  'J': ('Missões e trabalho na obra', Icons.public),
  'F': ('Volta de Jesus', Icons.wb_twilight),
  'G': ('Céu', Icons.cloud_outlined),
  'L': ('Palavra de Deus', Icons.menu_book),
  'M': ('Santa Ceia', Icons.wine_bar_outlined),
  'N': ('Natal, batismo e ocasiões especiais', Icons.event_outlined),
  'O': ('Pátria', Icons.flag_outlined),
};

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

class _HarpaScreenState extends State<HarpaScreen> with SingleTickerProviderStateMixin {
  late final _abas = TabController(length: 2, vsync: this);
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
    _abas.dispose();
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
    Navigator.push(context, MaterialPageRoute(builder: (_) => _HinoScreen(_hinos!, h.numero - 1)));
  }

  void _abrirTema(String nome, List<Hino> hinos) => Navigator.push(
    context,
    MaterialPageRoute(
      builder:
          (c) => Scaffold(
            appBar: AppBar(title: Text(nome)),
            body: Centralizado(
              child: _lista(
                hinos,
                aoTocar: (i) => Navigator.push(c, MaterialPageRoute(builder: (_) => _HinoScreen(hinos, i))),
              ),
            ),
          ),
    ),
  );

  Widget _temas(List<Hino> todos) => ListView(
    padding: const EdgeInsets.only(top: 8, bottom: 24),
    children: [
      for (final t in temasDaHarpa.entries)
        () {
          final l = [
            for (final h in todos)
              if (h.tema == t.key) h,
          ];
          final (nome, icone) = t.value;
          return ListTile(
            leading: CircleAvatar(
              backgroundColor: Cores.principal.withValues(alpha: 0.1),
              child: Icon(icone, color: Cores.principal),
            ),
            title: Text(nome, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text('${l.length} hinos'),
            trailing: const Icon(Icons.chevron_right, size: 20),
            onTap: () => _abrirTema(nome, l),
          );
        }(),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final todos = _hinos;
    final t = _busca.text;
    final n = numeroDoHino(t);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Harpa Cristã'),
        bottom: TabBar(
          controller: _abas,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: Cores.dourado,
          tabs: const [Tab(text: 'Por número'), Tab(text: 'Por tema')],
        ),
      ),
      body:
          _falhou
              ? ErroView(mensagem: 'Confira a internet e tente de novo.', onTentar: _carregar)
              : todos == null
              ? const Carregando()
              : Centralizado(
                child: TabBarView(
                  controller: _abas,
                  children: [
                    Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                          child: TextField(
                            controller: _busca,
                            keyboardType: TextInputType.number,
                            textInputAction: TextInputAction.search,
                            // só números, no máximo 3: letra, símbolo ou script nem entra no campo
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(3),
                            ],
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
                              suffixIcon:
                                  t.isEmpty
                                      ? null
                                      : IconButton(
                                        tooltip: 'Limpar',
                                        onPressed: () => setState(_busca.clear),
                                        icon: const Icon(Icons.close),
                                      ),
                            ),
                          ),
                        ),
                        Expanded(child: _lista(t.isEmpty ? todos : [if (n != null) todos[n - 1]])),
                      ],
                    ),
                    _temas(todos),
                  ],
                ),
              ),
    );
  }

  Widget _lista(List<Hino> l, {void Function(int i)? aoTocar}) => ListView.separated(
    padding: const EdgeInsets.only(bottom: 24),
    itemCount: l.length,
    separatorBuilder: (_, __) => const Divider(height: 1),
    itemBuilder: (_, i) {
      final h = l[i];
      return ListTile(
        leading: SizedBox(
          width: 44,
          child: Text(
            '${h.numero}',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Color(0xFF8A6A00)),
          ),
        ),
        title: Text(h.titulo),
        subtitle: h.estrofes.isEmpty ? null : const Text('Letra completa aqui'),
        trailing: const Icon(Icons.chevron_right, size: 20),
        onTap: () => aoTocar == null ? _abrir(h) : aoTocar(i),
      );
    },
  );
}

class _HinoScreen extends StatefulWidget {
  final List<Hino> hinos;
  final int inicio;
  const _HinoScreen(this.hinos, this.inicio);
  @override
  State<_HinoScreen> createState() => _HinoScreenState();
}

class _HinoScreenState extends State<_HinoScreen> {
  static double _tamanho = 19;
  late int _i = widget.inicio;

  void _ir(int i) => setState(() => _i = i);

  @override
  Widget build(BuildContext context) {
    final h = widget.hinos[_i];
    var estrofe = 0;
    return Scaffold(
      appBar: AppBar(
        title: Text('Hino ${h.numero}'),
        actions: [
          IconButton(
            tooltip: 'Letra menor',
            icon: const Icon(Icons.text_decrease),
            onPressed: () => setState(() => _tamanho = (_tamanho - 2).clamp(13.0, 35.0)),
          ),
          IconButton(
            tooltip: 'Letra maior',
            icon: const Icon(Icons.text_increase),
            onPressed: () => setState(() => _tamanho = (_tamanho + 2).clamp(13.0, 35.0)),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton.icon(
                onPressed: _i == 0 ? null : () => _ir(_i - 1),
                icon: const Icon(Icons.chevron_left),
                label: const Text('Anterior'),
              ),
              TextButton.icon(
                iconAlignment: IconAlignment.end,
                onPressed: _i == widget.hinos.length - 1 ? null : () => _ir(_i + 1),
                icon: const Icon(Icons.chevron_right),
                label: const Text('Próximo'),
              ),
            ],
          ),
        ),
      ),
      body: Centralizado(
        max: 720,
        // a chave faz cada hino começar do topo
        child: ListView(
          key: ValueKey(_i),
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          children: [
            Text(
              h.titulo,
              style: TextStyle(fontSize: _tamanho * 1.35, fontWeight: FontWeight.w700, color: Cores.principal),
            ),
            const SizedBox(height: 18),
            for (final e in h.estrofes)
              if (e.startsWith('*'))
                Container(
                  margin: const EdgeInsets.only(bottom: 18),
                  padding: const EdgeInsets.fromLTRB(14, 8, 0, 8),
                  decoration: const BoxDecoration(border: Border(left: BorderSide(color: Cores.dourado, width: 4))),
                  child: Text(
                    e.substring(1),
                    style: TextStyle(fontSize: _tamanho, height: 1.5, fontWeight: FontWeight.w600),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(bottom: 18),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: _tamanho * 1.5,
                        child: Text(
                          '${++estrofe}',
                          style: TextStyle(
                            fontSize: _tamanho,
                            height: 1.5,
                            color: const Color(0xFF8A6A00),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Expanded(child: Text(e, style: TextStyle(fontSize: _tamanho, height: 1.5))),
                    ],
                  ),
                ),
            if (h.estrofes.isEmpty) ...[
              const Text(
                'A letra deste hino pode ter direitos autorais. Por isso ela ainda não está aqui, mas você pode procurar no Cifra Club: toque no botão e escolha o hino na lista.',
                style: TextStyle(fontSize: 16, height: 1.5),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: () => abrirLink(context, h.link),
                icon: const Icon(Icons.open_in_new, size: 18),
                label: const Text('Ver no Cifra Club'),
              ),
              const SizedBox(height: 4),
              TextButton(
                onPressed: () => abrirLink(context, h.linkBusca),
                child: const Text('Não achou? Procurar no Google'),
              ),
            ],
            if (h.autor != null)
              Text(
                'Autor ou tradutor: ${h.autor} · domínio público',
                style: const TextStyle(color: Colors.black54, fontSize: 13),
              ),
          ],
        ),
      ),
    );
  }
}
