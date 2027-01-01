import 'dart:async';

import 'package:flutter/material.dart';

import '../services/auth.dart';
import '../services/db.dart';
import '../theme.dart';
import '../util/imagem.dart';
import '../widgets/comum.dart';
import '../widgets/instalar_sql.dart';

class Foto {
  final int id;
  final int? ministerioId;
  final String caminho;
  final String? legenda;
  const Foto(this.id, this.ministerioId, this.caminho, this.legenda);
  String get link => Db.linkArquivo(caminho);
}

/// Fotos, da mais nova para a mais antiga
Future<List<Foto>> carregarFotos() async => [
      for (final m in (await Db.lista('fotos')).reversed)
        Foto((m['id'] as num).toInt(), (m['ministerio_id'] as num?)?.toInt(), m['caminho'] as String,
            m['legenda'] as String?),
    ];

/// Galeria pública. Aberta pela Área da Liderança ([gerenciar]), também envia e apaga.
class FotosScreen extends StatefulWidget {
  final bool gerenciar;
  const FotosScreen({super.key, this.gerenciar = false});
  @override
  State<FotosScreen> createState() => _FotosScreenState();
}

class _FotosScreenState extends State<FotosScreen> {
  List<Foto>? _fotos;
  List<(int, String)> _grupos = const [];
  Object? _erro;
  int? _grupo; // null = todas
  String? _enviando;
  bool get _pode => widget.gerenciar && Auth.pode('fotos');

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final (f, g) = await (carregarFotos(), Db.lista('ministerios')).wait;
      if (!mounted) return;
      setState(() {
        _fotos = f;
        _grupos = [for (final m in g) ((m['id'] as num).toInt(), m['nome'] as String)];
        _erro = null;
      });
    } on ParallelWaitError<dynamic, dynamic> catch (e) {
      final erros = e.errors as (AsyncError?, AsyncError?);
      if (mounted) setState(() => _erro = (erros.$1 ?? erros.$2)!.error);
    }
  }

  Future<void> _adicionar() async {
    final r = await showDialog<(int?, String?)>(
        context: context, builder: (_) => _NovaFoto(grupos: _grupos, grupo: _grupo));
    if (r == null) return;
    final (imagens, recusadas) = await escolherImagens(varias: true);
    var enviadas = 0;
    try {
      for (final img in imagens) {
        if (!mounted) return;
        setState(() => _enviando = 'Enviando foto ${enviadas + 1} de ${imagens.length}...');
        final caminho = await Db.enviarImagem('fotos', img);
        try {
          await Db.inserir(
              'fotos', {'ministerio_id': r.$1, 'legenda': r.$2, 'caminho': caminho, 'autorizado': true});
        } catch (_) {
          await Db.apagarArquivo(caminho); // não deixa arquivo solto
          rethrow;
        }
        enviadas++;
      }
      if (mounted && imagens.length + recusadas > 0) {
        mostrarMsg(
            context,
            '$enviadas ${enviadas == 1 ? 'foto publicada' : 'fotos publicadas'}.'
            '${recusadas == 0 ? '' : ' $recusadas ${recusadas == 1 ? 'não serviu' : 'não serviram'} (use JPG, PNG ou WEBP de até 2 MB).'}');
      }
    } catch (_) {
      if (mounted) {
        mostrarMsg(context, 'Parou depois de $enviadas de ${imagens.length}. Verifique a internet e tente de novo.');
      }
    }
    if (mounted) setState(() => _enviando = null);
    await _carregar();
  }

  Future<void> _apagar(Foto f) async {
    if (!await confirmar(context, 'Apagar esta foto do site?')) return;
    try {
      await Db.apagar('fotos', f.id);
      await Db.apagarArquivo(f.caminho);
    } catch (_) {
      if (mounted) mostrarMsg(context, 'Não foi possível apagar. Tente de novo.');
    }
    await _carregar();
  }

  @override
  Widget build(BuildContext context) {
    final todas = _fotos;
    final falta = _erro != null && faltaInstalar(_erro!);
    return Scaffold(
      appBar: AppBar(title: const Text('Fotos')),
      floatingActionButton: _pode && todas != null && _enviando == null
          ? FloatingActionButton.extended(
              onPressed: _adicionar, icon: const Icon(Icons.add_a_photo), label: const Text('Adicionar fotos'))
          : null,
      body: falta && widget.gerenciar
          ? FaltaInstalar('007_fotos_aniversariantes.sql', 'Pronto! Fotos e aniversariantes instalado.', _carregar)
          : falta
              ? const Vazio(texto: 'Nenhuma foto ainda.', icone: Icons.photo_library_outlined)
              : _erro != null
                  ? ErroView(mensagem: '$_erro', onTentar: _carregar)
                  : todas == null
                      ? const Carregando()
                      : _galeria(todas),
    );
  }

  Widget _galeria(List<Foto> todas) {
    final comFoto = {for (final f in todas) f.ministerioId};
    final filtros = [for (final g in _grupos) if (comFoto.contains(g.$1)) g];
    final fotos = _grupo == null ? todas : todas.where((f) => f.ministerioId == _grupo).toList();
    return Centralizado(
      max: 900,
      child: CustomScrollView(slivers: [
        if (_enviando != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                const SizedBox(width: 12),
                Expanded(child: Text(_enviando!)),
              ]),
            ),
          ),
        if (filtros.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                for (final (int?, String) g in [(null, 'Todas'), ...filtros])
                  ChoiceChip(
                      label: Text(g.$2), selected: _grupo == g.$1, onSelected: (_) => setState(() => _grupo = g.$1)),
              ]),
            ),
          ),
        if (fotos.isEmpty)
          const SliverToBoxAdapter(child: Vazio(texto: 'Nenhuma foto ainda.', icone: Icons.photo_library_outlined)),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
          sliver: SliverGrid.builder(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 220, mainAxisSpacing: 8, crossAxisSpacing: 8),
            itemCount: fotos.length,
            itemBuilder: (context, i) => Stack(fit: StackFit.expand, children: [
              _Miniatura(fotos, i),
              if (_pode)
                Positioned(
                  right: 4,
                  top: 4,
                  child: IconButton.filled(
                    tooltip: 'Apagar foto',
                    style: IconButton.styleFrom(backgroundColor: const Color(0xFFC62828)),
                    onPressed: () => _apagar(fotos[i]),
                    icon: const Icon(Icons.delete_outline, size: 20, color: Colors.white),
                  ),
                ),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _Miniatura extends StatelessWidget {
  final List<Foto> fotos;
  final int i;
  const _Miniatura(this.fotos, this.i);

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Abrir foto: ${fotos[i].legenda ?? 'sem legenda'}',
        excludeSemantics: true,
        child: InkWell(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _VerFoto(fotos, i))),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.network(
              fotos[i].link,
              fit: BoxFit.cover,
              loadingBuilder: (_, w, p) => p == null ? w : Container(color: const Color(0xFFE4E8EF)),
              errorBuilder: (_, __, ___) => Container(
                  color: const Color(0xFFE4E8EF), child: const Icon(Icons.broken_image_outlined, color: Colors.black38)),
            ),
          ),
        ),
      );
}

/// Fotos de um grupo, lado a lado (usada em Ministérios e grupos)
class FaixaDeFotos extends StatelessWidget {
  final List<Foto> fotos;
  const FaixaDeFotos(this.fotos, {super.key});

  @override
  Widget build(BuildContext context) => fotos.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 10),
          child: SizedBox(
            height: 110,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: fotos.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) => SizedBox(width: 110, child: _Miniatura(fotos, i)),
            ),
          ),
        );
}

/// Foto grande; arraste ou use as setas para ver as outras
class _VerFoto extends StatefulWidget {
  final List<Foto> fotos;
  final int inicio;
  const _VerFoto(this.fotos, this.inicio);
  @override
  State<_VerFoto> createState() => _VerFotoState();
}

class _VerFotoState extends State<_VerFoto> {
  late int _i = widget.inicio;
  late final _pagina = PageController(initialPage: widget.inicio);

  @override
  void dispose() {
    _pagina.dispose();
    super.dispose();
  }

  void _ir(int p) => _pagina.animateToPage(p, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);

  @override
  Widget build(BuildContext context) {
    final legenda = widget.fotos[_i].legenda;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, title: Text('${_i + 1} de ${widget.fotos.length}')),
      body: Column(children: [
        Expanded(
          child: PageView.builder(
            controller: _pagina,
            itemCount: widget.fotos.length,
            onPageChanged: (i) => setState(() => _i = i),
            itemBuilder: (_, i) => InteractiveViewer(
              child: Image.network(widget.fotos[i].link,
                  fit: BoxFit.contain,
                  semanticLabel: widget.fotos[i].legenda ?? 'Foto da igreja',
                  errorBuilder: (_, __, ___) =>
                      const Icon(Icons.broken_image_outlined, color: Colors.white38, size: 48)),
            ),
          ),
        ),
        if (legenda != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Text(legenda, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)),
          ),
        SafeArea(
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            IconButton(
                tooltip: 'Foto anterior',
                color: Colors.white,
                disabledColor: Colors.white24,
                onPressed: _i == 0 ? null : () => _ir(_i - 1),
                icon: const Icon(Icons.chevron_left, size: 32)),
            IconButton(
                tooltip: 'Próxima foto',
                color: Colors.white,
                disabledColor: Colors.white24,
                onPressed: _i == widget.fotos.length - 1 ? null : () => _ir(_i + 1),
                icon: const Icon(Icons.chevron_right, size: 32)),
          ]),
        ),
      ]),
    );
  }
}

class _NovaFoto extends StatefulWidget {
  final List<(int, String)> grupos;
  final int? grupo;
  const _NovaFoto({required this.grupos, this.grupo});
  @override
  State<_NovaFoto> createState() => _NovaFotoState();
}

class _NovaFotoState extends State<_NovaFoto> {
  late int? _grupo = widget.grupo;
  final _legenda = TextEditingController();
  bool _autorizado = false;

  @override
  void dispose() {
    _legenda.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Adicionar fotos'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const SizedBox(height: 6),
              DropdownButtonFormField<int?>(
                value: _grupo,
                decoration: const InputDecoration(labelText: 'De qual grupo?', border: OutlineInputBorder()),
                items: [
                  const DropdownMenuItem(value: null, child: Text('Igreja (geral)')),
                  for (final g in widget.grupos) DropdownMenuItem(value: g.$1, child: Text(g.$2)),
                ],
                onChanged: (v) => setState(() => _grupo = v),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _legenda,
                maxLength: 120,
                decoration: const InputDecoration(
                    labelText: 'Legenda (opcional)', hintText: 'Ex.: Culto da Família', border: OutlineInputBorder()),
              ),
              CheckAutorizacao(
                  'As pessoas das fotos autorizaram. Nas fotos com crianças, os pais autorizaram.', _autorizado,
                  (v) => setState(() => _autorizado = v)),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          FilledButton(
            onPressed: _autorizado
                ? () => Navigator.pop(context, (_grupo, _legenda.text.trim().isEmpty ? null : _legenda.text.trim()))
                : null,
            child: const Text('Escolher fotos'),
          ),
        ],
      );
}

/// Sem marcar, não publica
class CheckAutorizacao extends StatelessWidget {
  final String texto;
  final bool valor;
  final ValueChanged<bool> aoMudar;
  const CheckAutorizacao(this.texto, this.valor, this.aoMudar, {super.key});

  @override
  Widget build(BuildContext context) => CheckboxListTile(
        value: valor,
        onChanged: (v) => aoMudar(v ?? false),
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        activeColor: Cores.principal,
        title: Text(texto, style: const TextStyle(fontSize: 14)),
      );
}
