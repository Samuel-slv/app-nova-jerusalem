import 'package:flutter/material.dart';

import '../widgets/comum.dart';
import '../widgets/eventos_destaque.dart';
import 'agenda_screen.dart';

/// Tela pública "Eventos": esta semana + próximos eventos, com descrição.
/// Somente leitura — a liderança cadastra pela Área da Liderança > Agenda e eventos.
/// Atualiza sozinha quando a agenda muda (tempo real).
class EventosScreen extends StatelessWidget {
  const EventosScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Eventos'),
        actions: [
          IconButton(
            tooltip: 'Ver no calendário',
            icon: const Icon(Icons.calendar_month),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AgendaScreen())),
          ),
        ],
      ),
      body: Centralizado(
        max: 720,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 40),
          children: const [EventosDestaque()],
        ),
      ),
    );
  }
}
