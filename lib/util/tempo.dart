/// Datas e horários sempre no fuso da igreja (Brasília, UTC−3, sem horário de verão desde 2019),
/// independente do relógio/fuso do aparelho de quem acessa.
/// Para mudar o fuso, altere [Config.fusoHorasUtc] em lib/config.dart.
library;

import '../config.dart';

/// "Agora" no relógio da igreja (data e hora de parede, sem fuso).
DateTime agoraIgreja() {
  final u = DateTime.now().toUtc().add(const Duration(hours: Config.fusoHorasUtc));
  return DateTime(u.year, u.month, u.day, u.hour, u.minute, u.second);
}

/// Hoje (meia-noite) no relógio da igreja.
DateTime hojeIgreja() {
  final a = agoraIgreja();
  return DateTime(a.year, a.month, a.day);
}

/// Domingo que começa a semana de [d] (semana de domingo a sábado).
DateTime inicioSemana(DateTime d) {
  final x = DateTime(d.year, d.month, d.day);
  return DateTime(x.year, x.month, x.day - (x.weekday % 7));
}

/// Sábado que termina a semana de [d].
DateTime fimSemana(DateTime d) {
  final i = inicioSemana(d);
  return DateTime(i.year, i.month, i.day + 6);
}
