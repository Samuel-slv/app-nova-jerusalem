import 'package:flutter_test/flutter_test.dart';
import 'package:nova_jerusalem/util/pix.dart';

void main() {
  test('chaves certas passam e erradas são barradas', () {
    const certas = {
      'aleatoria': '123E4567-e89b-12d3-a456-426655440000',
      'cnpj': '11.222.333/0001-81',
      'cpf': '529.982.247-25',
      'telefone': '(63) 99999-1234',
      'email': 'Igreja@exemplo.org',
    };
    certas.forEach((t, c) => expect(erroChavePix(c, t), isNull, reason: t));
    expect(erroChavePix('12.ABC.345/01DE-35', 'cnpj'), isNull); // CNPJ novo, com letras
    const erradas = {
      'aleatoria': '123e4567-e89b-12d3-a456-42665544000',
      'cnpj': '11.222.333/0001-82',
      'cpf': '529.982.247-26',
      'telefone': '3222-1234',
      'email': 'igreja@',
    };
    erradas.forEach((t, c) => expect(erroChavePix(c, t), isNotNull, reason: t));
    expect(erroChavePix('111.111.111-11', 'cpf'), isNotNull);
  });

  test('copia e cola no formato do Banco Central, com o código final certo', () {
    expect(
      gerarPixCopiaECola(
          chave: '123e4567-e12b-12d1-a456-426655440000', tipo: 'aleatoria', nome: 'Fulano de Tal', cidade: 'BRASILIA'),
      '00020126580014br.gov.bcb.pix0136123e4567-e12b-12d1-a456-4266554400005204000053039865802BR'
      '5913FULANO DE TAL6008BRASILIA62070503***6304F012',
    );
  });

  test('horário escrito e encerramento', () {
    final d = Pix(id: 1, nome: 'x', modo: 'data', data: DateTime(2027, 1, 3), horaInicio: '19:00', horaFim: '21:30');
    expect(d.quando, 'domingo, 03/01/2027, das 19h às 21h30');
    const s = Pix(id: 1, nome: 'x', modo: 'semanal', dias: [0, 3], horaInicio: '19:00', horaFim: '21:30');
    expect(s.quando, 'todo domingo, toda quarta, das 19h às 21h30');
    expect(d.encerrado(DateTime(2027, 1, 3, 21, 29)), isFalse);
    expect(d.encerrado(DateTime(2027, 1, 3, 21, 30)), isTrue);
    final v = Pix(id: 1, nome: 'x', modo: 'data', data: DateTime(2027, 1, 8), horaInicio: '22:00', horaFim: '02:00');
    expect(v.encerrado(DateTime(2027, 1, 9, 1, 59)), isFalse);
    expect(v.encerrado(DateTime(2027, 1, 9, 2)), isTrue);
  });
}
