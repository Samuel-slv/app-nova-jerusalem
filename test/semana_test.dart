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
    expect(nomes(7), ['Santa Ceia', 'Domingo', 'Ensino', 'Senhoras', 'Lar', 'Ensino', 'Congresso Unificado']);
  });
  test('cada dia some quando o dia acaba', () {
    expect(nomes(9).first, 'Ensino');
    expect(nomes(10).first, 'Senhoras');
    expect(nomes(11).first, 'Lar');
    expect(nomes(13), ['Congresso Unificado']);
  });
  test('domingo seguinte troca a semana sozinho', () {
    expect(nomes(14), ['Domingo', 'Aniversário da Pastora']);
  });
  test('próximos: só gerais, depois desta semana', () {
    final p = eventosDepoisDaSemana(todos, cats, DateTime(2027, 11, 7), 3);
    expect([for (final e in p) e.titulo], ['Aniversário da Pastora', 'Conferência']);
  });
  test('programação diária aparece uma vez só', () {
    final c = [for (var d = 3; d <= 9; d++) ev('Campanha', d, mes: 1, h: '21:00')];
    final r = eventosDaSemana(c, cats, DateTime(2027, 1, 5));
    expect(r.length, 1);
    expect(r.first.evento.data.day, 5);
    expect(r.first.ate!.day, 9);
  });
}
