import 'package:flutter/material.dart';

import '../../models.dart';
import '../../services/db.dart';
import '../../widgets/comum.dart';

/// Tipos de evento da agenda e suas cores (ex.: Culto Geral = azul, Senhoras = rosa).
class CategoriasAdmin extends StatefulWidget {
  const CategoriasAdmin({super.key});
  @override
  State<CategoriasAdmin> createState() => _CategoriasAdminState();
}

const paletaCores = [
  '#1E40AF', '#2563EB', '#0891B2', '#0D9488', '#15803D', '#65A30D',
  '#CA8A04', '#EA580C', '#DC2626', '#B91C1C', '#DB2777', '#C026D3',
  '#7C3AED', '#4338CA', '#78350F', '#64748B', '#111827', '#D4A017',
];

class _CategoriasAdminState extends State<CategoriasAdmin> {
  late Future<List<Categoria>> _futuro = Db.categorias();

  void _recarregar() => setState(() => _futuro = Db.categorias());

  Future<void> _editar([Categoria? c]) async {
    final nome = TextEditingController(text: c?.nome ?? '');
    var cor = c?.cor ?? paletaCores.first;
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(c == null ? 'Novo tipo de evento' : 'Editar tipo'),
          content: SizedBox(
            width: 380,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              TextField(
                controller: nome,
                decoration: const InputDecoration(labelText: 'Nome', hintText: 'Ex.: Culto Geral de Jovens'),
              ),
              const SizedBox(height: 16),
              const Text('Cor no calendário'),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final h in paletaCores)
                  Semantics(
                    button: true,
                    selected: cor == h,
                    label: 'Cor ${paletaCores.indexOf(h) + 1}${cor == h ? ', selecionada' : ''}',
                    child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => setD(() => cor = h),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: corDeHex(h),
                        shape: BoxShape.circle,
                        border: Border.all(color: cor == h ? Colors.black : Colors.transparent, width: 3),
                      ),
                      child: cor == h ? const Icon(Icons.check, color: Colors.white, size: 20) : null,
                    ),
                  ),
                  ),
              ]),
            ]),
          ),
          actions: [
            if (c != null)
              TextButton(
                onPressed: () => Navigator.pop(ctx, '_apagar'),
                child: const Text('Apagar', style: TextStyle(color: Color(0xFFC62828))),
              ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, 'salvar'), child: const Text('Salvar')),
          ],
        ),
      ),
    );
    if (r == null) return;
    try {
      if (r == '_apagar') {
        if (!mounted ||
            !await confirmar(context, 'Apagar "${c!.nome}"? Os eventos desse tipo ficam sem cor (cinza).')) {
          return;
        }
        await Db.apagar('categorias', c!.id);
      } else {
        if (nome.text.trim().isEmpty) return;
        final dados = {'nome': nome.text.trim(), 'cor': cor};
        if (c == null) {
          await Db.inserir('categorias', {...dados, 'ordem': 100});
        } else {
          await Db.atualizar('categorias', c.id, dados);
        }
      }
      _recarregar();
    } catch (e) {
      if (mounted) mostrarMsg(context, mensagemAmigavel(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Tipos de evento e cores')),
      floatingActionButton: FloatingActionButton(onPressed: () => _editar(), child: const Icon(Icons.add)),
      body: FutureBuilder<List<Categoria>>(
        future: _futuro,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Carregando();
          if (snap.hasError) return ErroView(mensagem: '${snap.error}', onTentar: _recarregar);
          final l = snap.data!;
          return Centralizado(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 90),
              children: [
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Cada tipo aparece com sua cor no calendário. Toque para mudar nome ou cor.',
                      style: TextStyle(color: Colors.black54)),
                ),
                for (final c in l)
                  ListTile(
                    leading: CircleAvatar(backgroundColor: c.color, radius: 14),
                    title: Text(c.nome),
                    trailing: const Icon(Icons.edit, size: 18),
                    onTap: () => _editar(c),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
