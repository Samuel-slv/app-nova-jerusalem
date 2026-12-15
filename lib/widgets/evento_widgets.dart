import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../services/auth.dart';
import 'comum.dart';

class EventoCard extends StatelessWidget {
  final Evento evento;
  final Categoria? categoria;
  final bool mostrarData;
  final VoidCallback onTap;
  const EventoCard({
    super.key,
    required this.evento,
    required this.categoria,
    required this.onTap,
    this.mostrarData = false,
  });

  @override
  Widget build(BuildContext context) {
    final cor = categoria?.color ?? Colors.grey;
    final linha2 = [
      if (mostrarData) DateFormat("EEE dd/MM", 'pt_BR').format(evento.data),
      evento.horario,
      if (evento.local != null) evento.local!,
    ].join(' · ');
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      color: Colors.white,
      surfaceTintColor: Colors.white,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(width: 6, color: cor),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(evento.titulo, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  if (categoria != null && categoria!.nome != evento.titulo)
                    Text(categoria!.nome, style: TextStyle(color: cor, fontSize: 12, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(linha2, style: const TextStyle(color: Colors.black54)),
                ]),
              ),
            ),
            const Padding(padding: EdgeInsets.only(right: 8), child: Icon(Icons.chevron_right, color: Colors.black26)),
          ]),
        ),
      ),
    );
  }
}

class EventoDetalhes extends StatelessWidget {
  final Evento evento;
  final Categoria? categoria;
  final VoidCallback onEditar;
  final VoidCallback onApagar;

  /// true só quando aberto pela Área da Liderança: mostra Editar / Apagar
  final bool gerenciar;
  const EventoDetalhes({
    super.key,
    required this.evento,
    required this.categoria,
    required this.onEditar,
    required this.onApagar,
    this.gerenciar = false,
  });

  String _linkGoogleAgenda() {
    final f = DateFormat("yyyyMMdd'T'HHmmss");
    String datas;
    final ini = horaDeTexto(evento.horaInicio);
    if (ini == null) {
      final d1 = DateFormat('yyyyMMdd').format(evento.data);
      final d2 = DateFormat('yyyyMMdd').format(evento.data.add(const Duration(days: 1)));
      datas = '$d1/$d2';
    } else {
      final a = DateTime(evento.data.year, evento.data.month, evento.data.day, ini.hour, ini.minute);
      final fimT = horaDeTexto(evento.horaFim);
      final b = fimT == null
          ? a.add(const Duration(hours: 2))
          : DateTime(evento.data.year, evento.data.month, evento.data.day, fimT.hour, fimT.minute);
      datas = '${f.format(a)}/${f.format(b)}';
    }
    final q = {
      'action': 'TEMPLATE',
      'text': evento.titulo,
      'dates': datas,
      'ctz': 'America/Sao_Paulo',
      'details': evento.descricao ?? (categoria?.nome ?? ''),
      'location': evento.local ?? '',
    };
    return Uri.https('calendar.google.com', '/calendar/render', q).toString();
  }

  String _textoCompartilhar() {
    final data = DateFormat("EEEE, dd/MM/yyyy", 'pt_BR').format(evento.data);
    return '📅 *${evento.titulo}*\n$data · ${evento.horario}'
        '${evento.local != null ? '\n📍 ${evento.local}' : ''}'
        '${evento.descricao != null ? '\n\n${evento.descricao}' : ''}';
  }

  @override
  Widget build(BuildContext context) {
    final cor = categoria?.color ?? Colors.grey;
    final data = DateFormat("EEEE, d 'de' MMMM 'de' y", 'pt_BR').format(evento.data);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (categoria != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: cor.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(20)),
              child: Text(categoria!.nome, style: TextStyle(color: cor, fontWeight: FontWeight.w700, fontSize: 12)),
            ),
          const SizedBox(height: 10),
          Text(evento.titulo, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          _linha(Icons.event, data),
          _linha(Icons.access_time, evento.horario),
          if (evento.local != null) _linha(Icons.place_outlined, evento.local!),
          if (evento.descricao != null) ...[
            const SizedBox(height: 8),
            Text(evento.descricao!, style: const TextStyle(fontSize: 15)),
          ],
          const SizedBox(height: 20),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(
              onPressed: () => abrirLink(context, _linkGoogleAgenda()),
              icon: const Icon(Icons.event_available),
              label: const Text('Salvar na minha agenda'),
            ),
            OutlinedButton.icon(
              onPressed: () => abrirLink(context, linkCompartilharWhatsapp(_textoCompartilhar())),
              icon: const Icon(Icons.share),
              label: const Text('Enviar no WhatsApp'),
            ),
          ]),
          if (gerenciar && Auth.isAdmin.value)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Row(children: [
                TextButton.icon(onPressed: onEditar, icon: const Icon(Icons.edit), label: const Text('Editar')),
                const Spacer(),
                TextButton.icon(
                  onPressed: onApagar,
                  icon: const Icon(Icons.delete_outline, color: Color(0xFFC62828)),
                  label: const Text('Apagar', style: TextStyle(color: Color(0xFFC62828))),
                ),
              ]),
            ),
        ]),
      ),
    );
  }

  Widget _linha(IconData i, String t) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(children: [
          Icon(i, size: 20, color: Colors.black54),
          const SizedBox(width: 10),
          Expanded(child: Text(t, style: const TextStyle(fontSize: 15))),
        ]),
      );
}
