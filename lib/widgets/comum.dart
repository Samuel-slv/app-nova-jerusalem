import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme.dart';

class Carregando extends StatelessWidget {
  const Carregando({super.key});
  @override
  Widget build(BuildContext context) => const Center(
        child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()),
      );
}

class ErroView extends StatelessWidget {
  final String mensagem;
  final VoidCallback onTentar;
  const ErroView({super.key, required this.mensagem, required this.onTentar});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.wifi_off, size: 48, color: Colors.black38),
          const SizedBox(height: 12),
          const Text('Não foi possível carregar.',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Text(mensagem,
              textAlign: TextAlign.center,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.black54, fontSize: 12)),
          const SizedBox(height: 16),
          FilledButton.icon(onPressed: onTentar, icon: const Icon(Icons.refresh), label: const Text('Tentar de novo')),
        ]),
      ),
    );
  }
}

class Vazio extends StatelessWidget {
  final String texto;
  final IconData icone;
  const Vazio({super.key, required this.texto, this.icone = Icons.inbox_outlined});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(32),
        child: Column(children: [
          Icon(icone, size: 44, color: Colors.black26),
          const SizedBox(height: 8),
          Text(texto, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
        ]),
      );
}

/// Título de seção
class Secao extends StatelessWidget {
  final String texto;
  const Secao(this.texto, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
        child: Text(texto.toUpperCase(),
            style: const TextStyle(
                fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1.1, color: Cores.principal)),
      );
}

/// Limita a largura no computador para não esticar demais.
class Centralizado extends StatelessWidget {
  final Widget child;
  final double max;
  const Centralizado({super.key, required this.child, this.max = 640});
  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(constraints: BoxConstraints(maxWidth: max), child: child),
      );
}

void mostrarMsg(BuildContext context, String texto) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(texto)));
}

Future<bool> confirmar(BuildContext context, String pergunta, {String sim = 'Apagar'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      content: Text(pergunta),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(sim)),
      ],
    ),
  );
  return r == true;
}

Future<void> abrirLink(BuildContext context, String url) async {
  var u = url.trim();
  if (u.isEmpty) return;
  if (!u.contains(':')) u = 'https://$u';
  final ok = await launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) mostrarMsg(context, 'Não foi possível abrir o link.');
}

String linkWhatsapp(String numero, {String? texto}) {
  var n = numero.replaceAll(RegExp(r'[^0-9]'), '');
  if (n.length <= 11) n = '55$n';
  final t = texto == null ? '' : '?text=${Uri.encodeComponent(texto)}';
  return 'https://wa.me/$n$t';
}

String linkCompartilharWhatsapp(String texto) => 'https://wa.me/?text=${Uri.encodeComponent(texto)}';

// ---------------------------------------------------------------------------
// Formulário genérico em janela (usado por Horários e Ministérios)
// ---------------------------------------------------------------------------
enum TipoCampo { texto, multilinha, hora, diaSemana }

class Campo {
  final String chave;
  final String rotulo;
  final TipoCampo tipo;
  final bool obrigatorio;
  final String? dica;
  const Campo(this.chave, this.rotulo,
      {this.tipo = TipoCampo.texto, this.obrigatorio = false, this.dica});
}

const diasSemana = [
  'Domingo',
  'Segunda-feira',
  'Terça-feira',
  'Quarta-feira',
  'Quinta-feira',
  'Sexta-feira',
  'Sábado',
];

/// Retorna os valores preenchidos, `{'_apagar': true}` se clicou em apagar, ou null.
Future<Map<String, dynamic>?> formularioDialog(
  BuildContext context, {
  required String titulo,
  required List<Campo> campos,
  Map<String, dynamic>? valores,
  bool podeApagar = false,
}) {
  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (_) => _FormDialog(titulo: titulo, campos: campos, valores: valores ?? {}, podeApagar: podeApagar),
  );
}

class _FormDialog extends StatefulWidget {
  final String titulo;
  final List<Campo> campos;
  final Map<String, dynamic> valores;
  final bool podeApagar;
  const _FormDialog(
      {required this.titulo, required this.campos, required this.valores, required this.podeApagar});
  @override
  State<_FormDialog> createState() => _FormDialogState();
}

class _FormDialogState extends State<_FormDialog> {
  final _form = GlobalKey<FormState>();
  final Map<String, TextEditingController> _ctrl = {};
  final Map<String, dynamic> _outros = {};

  @override
  void initState() {
    super.initState();
    for (final c in widget.campos) {
      final v = widget.valores[c.chave];
      if (c.tipo == TipoCampo.texto || c.tipo == TipoCampo.multilinha) {
        _ctrl[c.chave] = TextEditingController(text: v?.toString() ?? '');
      } else if (c.tipo == TipoCampo.hora) {
        _outros[c.chave] = v ?? '19:00';
      } else {
        _outros[c.chave] = v ?? 0;
      }
    }
  }

  @override
  void dispose() {
    for (final c in _ctrl.values) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _campo(Campo c) {
    switch (c.tipo) {
      case TipoCampo.texto:
      case TipoCampo.multilinha:
        return TextFormField(
          controller: _ctrl[c.chave],
          maxLines: c.tipo == TipoCampo.multilinha ? 4 : 1,
          decoration: InputDecoration(labelText: c.rotulo, hintText: c.dica),
          validator: (v) => c.obrigatorio && (v ?? '').trim().isEmpty ? 'Preencha este campo' : null,
        );
      case TipoCampo.hora:
        final h = _outros[c.chave] as String;
        return ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.access_time),
          title: Text(c.rotulo),
          trailing: Text(horaBonitaLocal(h), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
          onTap: () async {
            final p = h.split(':');
            final t = await showTimePicker(
              context: context,
              initialTime: TimeOfDay(hour: int.tryParse(p[0]) ?? 19, minute: int.tryParse(p.length > 1 ? p[1] : '0') ?? 0),
            );
            if (t != null) {
              setState(() => _outros[c.chave] =
                  '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
            }
          },
        );
      case TipoCampo.diaSemana:
        return DropdownButtonFormField<int>(
          value: _outros[c.chave] as int,
          decoration: InputDecoration(labelText: c.rotulo),
          items: [for (var i = 0; i < 7; i++) DropdownMenuItem(value: i, child: Text(diasSemana[i]))],
          onChanged: (v) => setState(() => _outros[c.chave] = v ?? 0),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.titulo),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final c in widget.campos) ...[_campo(c), const SizedBox(height: 12)],
            ]),
          ),
        ),
      ),
      actions: [
        if (widget.podeApagar)
          TextButton(
            onPressed: () => Navigator.pop(context, {'_apagar': true}),
            child: const Text('Apagar', style: TextStyle(color: Color(0xFFC62828))),
          ),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            final r = <String, dynamic>{};
            _ctrl.forEach((k, v) {
              final t = v.text.trim();
              r[k] = t.isEmpty ? null : t;
            });
            r.addAll(_outros);
            Navigator.pop(context, r);
          },
          child: const Text('Salvar'),
        ),
      ],
    );
  }
}

String horaBonitaLocal(String s) {
  final p = s.split(':');
  if (p.length < 2) return s;
  final h = int.tryParse(p[0]) ?? 0;
  return p[1] == '00' ? '${h}h' : '${h}h${p[1]}';
}
