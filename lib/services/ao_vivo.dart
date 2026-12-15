import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Atualização em tempo real: avisa a tela quando uma tabela muda no banco
/// (ex.: a liderança marcou, editou ou apagou um evento).
/// Usa o Supabase Realtime, que respeita as mesmas regras de acesso do banco.
///
/// Uso numa tela:
///   late final AoVivo _aoVivo = AoVivo(['eventos', 'categorias'], _carregar);
///   ... no dispose(): _aoVivo.parar();
class AoVivo {
  final List<String> tabelas;
  final VoidCallback aoMudar;
  RealtimeChannel? _canal;
  Timer? _espera;
  Timer? _reserva;

  AoVivo(this.tabelas, this.aoMudar, {Duration reserva = const Duration(minutes: 3)}) {
    try {
      final c = Supabase.instance.client;
      var canal = c.channel('ao-vivo-${tabelas.join('-')}-${DateTime.now().microsecondsSinceEpoch}');
      for (final t in tabelas) {
        canal = canal.onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: t,
          callback: (_) => _avisar(),
        );
      }
      _canal = canal.subscribe();
    } catch (_) {/* sem tempo real: fica só a atualização de reserva */}
    // Reserva: recarrega de tempos em tempos, caso a conexão em tempo real caia.
    _reserva = Timer.periodic(reserva, (_) => aoMudar());
  }

  // Junta várias mudanças seguidas (ex.: evento repetido em 10 semanas) numa só recarga.
  void _avisar() {
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 700), aoMudar);
  }

  void parar() {
    _espera?.cancel();
    _reserva?.cancel();
    final canal = _canal;
    if (canal != null) {
      try {
        Supabase.instance.client.removeChannel(canal);
      } catch (_) {}
    }
  }
}
