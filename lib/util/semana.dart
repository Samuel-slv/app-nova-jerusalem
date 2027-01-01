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

/// Eventos da semana de [hoje] (domingo a sábado): cultos da congregação + calendário geral.
///  • cada dia some à meia-noite, quando o dia acaba;
///  • no domingo entra sozinha a semana nova.
List<ItemSemana> eventosDaSemana(List<Evento> todos, List<Categoria> cats, DateTime hoje) {
  final fim = fimSemana(hoje);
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
  final fim = fimSemana(hoje);
  final vistos = <String>{};
  final evs = todos.where((e) => e.data.isAfter(fim) && !e.cultoLocal && !ehComemorativa(e, cats)).toList()
    ..sort((a, b) => a.inicio.compareTo(b.inicio));
  return evs.where((e) => vistos.add(e.titulo)).take(limite).toList();
}
