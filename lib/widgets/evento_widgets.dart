import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../services/auth.dart';
import '../theme.dart';
import 'comum.dart';

/// Cartão de evento (mobile-first): bloco de horário em destaque, nome do culto forte,
/// tipo/local com hierarquia menor e selos "Culto" e "Confirmado". Área de toque ≥ 64 px.
class EventoCard extends StatelessWidget {
  final Evento evento;
  final Categoria? categoria;
  final bool mostrarData;
  final VoidCallback onTap;

  /// true = já aconteceu (aparece esmaecido, com "já aconteceu")
  final bool jaPassou;
  const EventoCard({
    super.key,
    required this.evento,
    required this.categoria,
    required this.onTap,
    this.mostrarData = false,
    this.jaPassou = false,
  });

  @override
  Widget build(BuildContext context) {
    final cor = categoria?.color ?? Colors.grey;
    final semHora = evento.horaInicio == null;
    final hora = semHora ? (evento.horarioAConfirmar ? 'Hora' : 'Dia') : horaBonita(evento.horaInicio);
    final sub = semHora ? (evento.horarioAConfirmar ? 'a confirmar' : 'todo') : (evento.horaFim != null ? 'até ${horaBonita(evento.horaFim)}' : '');
    final dataTxt = mostrarData ? DateFormat("EEE, dd/MM", 'pt_BR').format(evento.data).replaceAll('.', '') : null;
    final secundaria = [
      if (categoria != null && categoria!.nome != evento.titulo) categoria!.nome,
      if (evento.local != null) evento.local!,
    ].join(' · ');

    Widget selo(String t, Color c, IconData i) => Container(
          margin: const EdgeInsets.only(right: 6, top: 6),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(i, size: 13, color: c),
            const SizedBox(width: 4),
            Text(t, style: TextStyle(color: c, fontSize: 11.5, fontWeight: FontWeight.w700)),
          ]),
        );

    return Opacity(
      opacity: jaPassou ? 0.6 : 1,
      child: Card(
        margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
        color: Colors.white,
        surfaceTintColor: Colors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                // Bloco do horário (e data) em destaque, na cor do tipo
                Container(
                  width: 74,
                  color: cor,
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    if (dataTxt != null)
                      Text(dataTxt,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)),
                    Text(hora,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
                    if (sub.isNotEmpty)
                      Text(sub, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 11)),
                  ]),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(evento.titulo,
                              style: TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w800,
                                height: 1.2,
                                decoration: jaPassou ? TextDecoration.lineThrough : null,
                              )),
                          if (secundaria.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(secundaria,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.black54, fontSize: 13.5)),
                          ],
                          if (evento.ehCulto || evento.confirmado || jaPassou)
                            Wrap(children: [
                              if (evento.ehCulto) selo('Culto', Cores.principal, Icons.church_outlined),
                              if (evento.confirmado)
                                selo('Confirmado', const Color(0xFF15803D), Icons.verified_outlined),
                              if (jaPassou) selo('Já aconteceu', Colors.black54, Icons.history),
                            ]),
                        ]),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.only(right: 8),
                  child: Icon(Icons.chevron_right, color: Colors.black26),
                ),
              ]),
            ),
          ),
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
              decoration: BoxDecoration(color: cor, borderRadius: BorderRadius.circular(20)),
              child: Text(categoria!.nome, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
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
