import '../models.dart';
import 'tempo.dart';

/// Um item da lista "Eventos da semana". [ate] é preenchido quando a mesma programação
/// acontece em vários dias seguidos (ex.: Campanha de Oração): aparece uma vez só, "até sábado".
class ItemSemana {
  final Evento evento;
  final DateTime? ate;
  const ItemSemana(this.evento, [this.ate]);
}

const categoriaComemorativas = 'Datas comemorativas';

/// Datas comemorativas (feriados etc.) ficam na agenda, mas não são programação da igreja.
bool ehComemorativa(Evento e, List<Categoria> cats) =>
    cats.any((c) => c.id == e.categoriaId && c.nome == categoriaComemorativas);

/// Último dia da lista "Eventos da semana": o domingo seguinte, para o pastor anunciar no domingo à
/// noite a semana inteira, já com a EBD e o culto do outro domingo.
DateTime fimListaSemana(DateTime hoje) {
  final i = inicioSemana(hoje);
  return DateTime(i.year, i.month, i.day + 7);
}

/// Eventos da semana de [hoje] (de domingo até o outro domingo): cultos da congregação + calendário geral.
///  • cada dia some à meia-noite, quando o dia acaba;
///  • no domingo entra sozinha a semana nova.
List<ItemSemana> eventosDaSemana(List<Evento> todos, List<Categoria> cats, DateTime hoje) {
  final fim = fimListaSemana(hoje);
  final evs = todos
      .where((e) => !e.data.isBefore(hoje) && !e.data.isAfter(fim) && !ehComemorativa(e, cats))
      .toList()
    ..sort((a, b) => a.inicio.compareTo(b.inicio));
  final itens = <ItemSemana>[];
  final usados = <int>{};
  for (final e in evs) {
    if (usados.contains(e.id)) continue;
    // dias seguidos da mesma programação geral, no mesmo horário e local
    var ultimo = e;
    usados.add(e.id);
    if (!e.cultoLocal) {
      for (final p in evs) {
        final amanha = DateTime(ultimo.data.year, ultimo.data.month, ultimo.data.day + 1);
        if (p.data == amanha && p.titulo == e.titulo && p.horaInicio == e.horaInicio && p.local == e.local) {
          ultimo = p;
          usados.add(p.id);
        }
      }
    }
    itens.add(ItemSemana(e, ultimo.id == e.id ? null : ultimo.data));
  }
  return itens;
}

/// Próximos eventos gerais depois desta semana (sem os cultos semanais da congregação e sem as
/// datas comemorativas); só a próxima data de cada programação.
List<Evento> eventosDepoisDaSemana(List<Evento> todos, List<Categoria> cats, DateTime hoje, int limite) {
  final fim = fimListaSemana(hoje);
  final vistos = <String>{};
  // continuação de programação diária que já está na lista da semana (ex.: Campanha de Oração)
  bool continua(Evento e) {
    final vespera = DateTime(e.data.year, e.data.month, e.data.day - 1);
    return todos.any((o) => o.data == vespera && o.titulo == e.titulo && o.horaInicio == e.horaInicio);
  }

  final evs = todos.where((e) => e.data.isAfter(fim) && !e.cultoLocal && !ehComemorativa(e, cats) && !continua(e)).toList()
    ..sort((a, b) => a.inicio.compareTo(b.inicio));
  return evs.where((e) => vistos.add(e.titulo)).take(limite).toList();
}

/// Um dia do Horário dos Cultos na semana atual: ou os cultos da agenda ([eventos]),
/// ou, se a agenda ainda não tem aquele dia, os horários fixos ([fixos]).
class DiaHorario {
  final DateTime data;
  final List<Evento> eventos;
  final List<Map<String, dynamic>> fixos;
  const DiaHorario(this.data, this.eventos, this.fixos);
}

/// Horário dos Cultos desta semana, seguindo a agenda: quando há programação do calendário geral no
/// lugar do culto da congregação (ex.: sábado de culto geral na Sede), aparece a geral e o culto
/// local sai. O calendário geral é o principal.
List<DiaHorario> horarioDaSemana(
    List<Evento> todos, List<Map<String, dynamic>> fixos, List<Categoria> cats, DateTime hoje) {
  final ini = inicioSemana(hoje);
  final fim = fimSemana(hoje);
  final evs = todos.where((e) => !e.data.isBefore(ini) && !e.data.isAfter(fim) && !ehComemorativa(e, cats)).toList()
    ..sort((a, b) => a.inicio.compareTo(b.inicio));
  final temAgenda = evs.any((e) => e.cultoLocal);
  final dias = <DiaHorario>[];
  for (var i = 0; i < 7; i++) {
    final d = DateTime(ini.year, ini.month, ini.day + i);
    // campanhas de vários dias (ex.: Campanha de Oração) não são "horário de culto": ficam em Eventos da semana
    final doDia = evs
        .where((e) => e.data == d && (e.cultoLocal || evs.where((o) => o.titulo == e.titulo).length < 4))
        .toList();
    final doDiaFixos = fixos.where((h) => (h['dia_semana'] as num).toInt() == i).toList();
    // dia que já passou e não está na agenda (ex.: agenda criada no meio da semana): horário fixo
    final usaFixos = doDia.isEmpty && (!temAgenda || d.isBefore(hoje));
    if (doDia.isEmpty && (!usaFixos || doDiaFixos.isEmpty)) continue;
    dias.add(DiaHorario(d, doDia, usaFixos ? doDiaFixos : const []));
  }
  return dias;
}

/// O calendário geral é o principal: tira da lista o culto semanal da congregação quando há
/// programação geral no mesmo período, inclusive a que a liderança marcar depois pelo painel.
///  • sábado: qualquer programação geral no dia;
///  • terça a sexta: programação geral à noite ou com horário a confirmar;
///  • domingo à noite: programação geral com horário à noite;
///  • domingo de manhã (EBD): Santa Ceia e Quaternal.
/// Não contam: datas sem horário comuns (feriados) e campanhas de vários dias (4 ou mais na mesma
/// semana). Culto ajustado à mão pela liderança (personalizado) sempre fica.
List<Evento> semLocaisSubstituidos(List<Evento> evs) {
  bool noite(Evento e) => (horaDeTexto(e.horaInicio)?.hour ?? 0) >= 17;
  final gerais = <String, List<Evento>>{};
  for (final e in evs) {
    if (e.cultoLocal || e.recorrenciaId != null) continue;
    if (e.horaInicio == null && !e.horarioAConfirmar) continue;
    gerais.putIfAbsent(chaveDia(e.data), () => []).add(e);
  }
  bool campanha(Evento g) {
    var n = 0;
    for (var i = -6; i <= 6; i++) {
      final d = DateTime(g.data.year, g.data.month, g.data.day + i);
      if ((gerais[chaveDia(d)] ?? const []).any((o) => o.titulo == g.titulo)) n++;
    }
    return n >= 4;
  }

  bool substitui(Evento g, Evento l) {
    if (campanha(g)) return false;
    final dia = l.data.weekday;
    if (dia == DateTime.saturday) return true;
    if (!noite(l)) {
      final t = g.titulo.toLowerCase();
      return dia == DateTime.sunday && !noite(g) && (t.contains('santa ceia') || t.contains('quaternal'));
    }
    return noite(g) || (g.horarioAConfirmar && dia != DateTime.sunday);
  }

  return evs
      .where((l) =>
          !l.cultoLocal || l.personalizado || !(gerais[chaveDia(l.data)] ?? const []).any((g) => substitui(g, l)))
      .toList();
}
