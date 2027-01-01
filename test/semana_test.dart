import 'package:flutter_test/flutter_test.dart';
import 'package:nova_jerusalem/models.dart';
import 'package:nova_jerusalem/util/semana.dart';

const cats = [
  Categoria(id: 1, nome: 'Culto', cor: '#000000'),
  Categoria(id: 9, nome: categoriaComemorativas, cor: '#000000'),
];
var _id = 0;
Evento ev(String t, int dia, {int mes = 11, String? h = '19:30', bool local = false, int cat = 1}) => Evento(
    id: ++_id,
    titulo: t,
    categoriaId: cat,
    data: DateTime(2027, mes, dia),
    horaInicio: h,
    ehCulto: local,
    recorrenciaId: local ? 1 : null);

void main() {
  // semana de domingo 07/11 a sábado 13/11/2027 (Congresso no Monte Horebe no sábado)
  final todos = [
    ev('Ensino sexta passada', 5, local: true),
    ev('Santa Ceia', 7, h: '08:15'),
    ev('Domingo', 7, h: '19:00', local: true),
    ev('Ensino', 9, local: true),
    ev('Senhoras', 10, local: true),
    ev('Lar', 11, local: true),
    ev('Ensino', 12, local: true),
    ev('Congresso Unificado', 13, h: null),
    ev('Feriado', 10, h: null, cat: 9),
    ev('Domingo', 14, h: '19:00', local: true),
    ev('Aniversário da Pastora', 15),
    ev('Conferência', 27),
  ];
  List<String> nomes(int dia) =>
      [for (final i in eventosDaSemana(todos, cats, DateTime(2027, 11, dia))) i.evento.titulo];

  test('domingo entra a semana inteira, com o calendário geral e sem feriado', () {
    expect(nomes(7), ['Santa Ceia', 'Domingo', 'Ensino', 'Senhoras', 'Lar', 'Ensino', 'Congresso Unificado', 'Domingo']);
  });
  test('cada dia some quando o dia acaba', () {
    expect(nomes(9).first, 'Ensino');
    expect(nomes(10).first, 'Senhoras');
    expect(nomes(11).first, 'Lar');
    expect(nomes(13), ['Congresso Unificado', 'Domingo']);
  });
  test('domingo seguinte troca a semana sozinho', () {
    expect(nomes(14), ['Domingo', 'Aniversário da Pastora']);
  });
  test('próximos: só gerais, depois desta semana', () {
    final p = eventosDepoisDaSemana(todos, cats, DateTime(2027, 11, 7), 3);
    expect([for (final e in p) e.titulo], ['Aniversário da Pastora', 'Conferência']);
  });
  test('programação diária aparece uma vez só', () {
    final c = [for (var d = 3; d <= 10; d++) ev('Campanha', d, mes: 1, h: '21:00')];
    final r = eventosDaSemana(c, cats, DateTime(2027, 1, 5));
    expect(r.length, 1);
    expect(r.first.evento.data.day, 5);
    expect(r.first.ate!.day, 10);
    // a continuação na outra semana não se repete em Próximos eventos
    final longa = [...c, ev('Campanha', 11, mes: 1, h: '21:00'), ev('Culto Geral', 29, mes: 1)];
    expect([for (final e in eventosDepoisDaSemana(longa, cats, DateTime(2027, 1, 5), 3)) e.titulo], ['Culto Geral']);
  });

  final fixos = [
    for (final h in const [(0, 'Domingo'), (2, 'Ensino'), (3, 'Senhoras'), (5, 'Ensino'), (6, 'Jovens')])
      <String, dynamic>{'dia_semana': h.$1, 'titulo': h.$2, 'hora': '19:30'}
  ];
  test('horário dos cultos: o evento geral entra no lugar do culto de jovens', () {
    final r = horarioDaSemana(todos, fixos, cats, DateTime(2027, 11, 10));
    final sab = r.last;
    expect(sab.data, DateTime(2027, 11, 13));
    expect([for (final e in sab.eventos) e.titulo], ['Congresso Unificado']);
    expect(sab.fixos, isEmpty);
    expect([for (final e in r.first.eventos) e.titulo], ['Santa Ceia', 'Domingo']);
  });
  test('horário dos cultos: sem agenda na semana, mostra o horário fixo', () {
    final r = horarioDaSemana(const [], fixos, cats, DateTime(2027, 11, 10));
    expect([for (final d in r) d.fixos.single['titulo']], ['Domingo', 'Ensino', 'Senhoras', 'Ensino', 'Jovens']);
  });

  test('evento geral novo tira o culto local do mesmo período', () {
    List<String> f(List<Evento> l) => [for (final e in semLocaisSubstituidos(l)) e.titulo];
    // sábado 20/11: culto geral na Sede
    expect(f([ev('Jovens', 20, local: true), ev('Culto Geral', 20, h: '19:00')]), ['Culto Geral']);
    // feriado sem horário não tira; evento de manhã na quarta não tira o culto da noite
    expect(f([ev('Jovens', 20, local: true), ev('Feriado', 20, h: null)]).length, 2);
    expect(f([ev('Senhoras', 17, local: true), ev('Café', 17, h: '08:00')]).length, 2);
    // domingo: Santa Ceia de manhã tira só a EBD
    expect(f([ev('EBD', 21, h: '08:30', local: true), ev('Domingo', 21, h: '19:00', local: true),
        ev('Santa Ceia', 21, h: '08:15')]), ['Domingo', 'Santa Ceia']);
    // campanha diária não tira nenhum culto
    final camp = [for (var d = 14; d <= 20; d++) ev('Campanha', d, h: '21:00')];
    expect(f([...camp, ev('Jovens', 20, local: true)]), contains('Jovens'));
  });
}
