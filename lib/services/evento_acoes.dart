import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../theme.dart';
import '../widgets/comum.dart';
import 'db.dart';
import 'recorrencia_db.dart';

/// Apagar um evento da agenda (usado pela Agenda, Eventos e Cultos da semana).
/// Evento que se repete: pergunta se apaga só esta data ou esta e as próximas.
/// Retorna true se algo foi apagado.
Future<bool> apagarEvento(BuildContext context, Evento e) async {
  final dia = DateFormat("EEEE, dd/MM/yyyy", 'pt_BR').format(e.data);

  if (e.recorrenciaId == null) {
    if (!await confirmar(context, 'Apagar "${e.titulo}" de $dia?')) return false;
    try {
      await Db.apagar('eventos', e.id);
      return true;
    } catch (err) {
      if (context.mounted) mostrarMsg(context, 'Não foi possível apagar. ${mensagemAmigavel(err, padrao: 'Tente de novo.')}');
      return false;
    }
  }

  final escolha = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Apagar evento que se repete'),
      content: Text('"${e.titulo}" · $dia\n\nEste evento faz parte de uma programação que se repete.'),
      actionsOverflowDirection: VerticalDirection.down,
      actionsOverflowButtonSpacing: 4,
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(ctx, 'so'),
          child: const Text('Apagar só esta data'),
        ),
        OutlinedButton(
          style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFC62828)),
          onPressed: () => Navigator.pop(ctx, 'proximas'),
          child: const Text('Apagar esta e todas as próximas'),
        ),
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
      ],
    ),
  );
  if (escolha == null) return false;

  try {
    if (escolha == 'so') {
      // só este dia: os outros meses não mudam e esta data não volta a ser criada
      await Db.apagar('eventos', e.id);
    } else {
      final r = await RecorrenciaDb.buscar(e.recorrenciaId!);
      if (r == null) {
        await Db.apagar('eventos', e.id);
      } else {
        await RecorrenciaDb.encerrarAPartirDe(r, e.data);
      }
    }
    if (context.mounted) {
      mostrarMsg(context, escolha == 'so' ? 'Data apagada. As outras continuam.' : 'Esta e as próximas datas foram apagadas.');
    }
    return true;
  } catch (err) {
    if (context.mounted) mostrarMsg(context, 'Não foi possível apagar. ${mensagemAmigavel(err, padrao: 'Tente de novo.')}');
    return false;
  }
}

/// Caixa azul de aviso usada no formulário (mesmo visual do resto do app).
class AvisoAzul extends StatelessWidget {
  final IconData icone;
  final String texto;
  const AvisoAzul({super.key, required this.icone, required this.texto});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFEFF4FB),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Cores.azul.withValues(alpha: 0.25)),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icone, size: 20, color: Cores.azul),
          const SizedBox(width: 10),
          Expanded(child: Text(texto, style: const TextStyle(fontSize: 13.5, color: Cores.azul, height: 1.35))),
        ]),
      );
}
