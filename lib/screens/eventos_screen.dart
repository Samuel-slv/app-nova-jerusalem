import 'package:flutter/material.dart';

import '../services/auth.dart';
import '../services/db.dart';
import '../widgets/comum.dart';
import '../widgets/eventos_destaque.dart';
import 'agenda_screen.dart';
import 'evento_form_screen.dart';

/// Tela "Eventos": esta semana + próximos eventos, com descrição.
/// Atualiza sozinha quando a liderança muda a agenda.
class EventosScreen extends StatefulWidget {
  const EventosScreen({super.key});
  @override
  State<EventosScreen> createState() => _EventosScreenState();
}

class _EventosScreenState extends State<EventosScreen> {
  Key _chave = UniqueKey();

  Future<void> _novo() async {
    final cats = await Db.categorias();
    if (!mounted) return;
    if (cats.isEmpty) {
      mostrarMsg(context, 'Cadastre primeiro os tipos de evento (Área da liderança > Tipos e cores).');
      return;
    }
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => EventoFormScreen(categorias: cats, dataInicial: DateTime.now())),
    );
    if (ok == true) setState(() => _chave = UniqueKey());
  }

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
      floatingActionButton: ValueListenableBuilder<bool>(
        valueListenable: Auth.isAdmin,
        builder: (context, admin, _) => admin
            ? FloatingActionButton.extended(
                onPressed: _novo, icon: const Icon(Icons.add), label: const Text('Marcar evento'))
            : const SizedBox.shrink(),
      ),
      body: RefreshIndicator(
        onRefresh: () async => setState(() => _chave = UniqueKey()),
        child: Centralizado(
          max: 720,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 100),
            children: [EventosDestaque(key: _chave)],
          ),
        ),
      ),
    );
  }
}
