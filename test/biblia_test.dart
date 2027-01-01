import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nova_jerusalem/screens/biblia_screen.dart';

void main() {
  test('todo livro tem arquivo com todos os capítulos e nenhum versículo vazio', () {
    var total = 0;
    final sujeira = RegExp(r'[0-9<>]|  | [,.;:!?]|\w- \w|\w -\w'); // referências soltas e espaços fora do lugar
    for (final l in livros) {
      final j = jsonDecode(File('assets/biblia/${l.id}.json').readAsStringSync()) as Map;
      final caps = j['capitulos'] as List;
      expect(caps.length, l.capitulos, reason: l.nome);
      for (final c in caps) {
        expect(c, isNotEmpty, reason: l.nome);
        for (final v in c as List) {
          expect((v as String).trim(), isNotEmpty, reason: l.nome);
          expect(sujeira.hasMatch(v), isFalse, reason: '${l.nome}: $v');
        }
        total += c.length;
      }
    }
    expect(livros.length, 66);
    expect(total, 31102);
  });
}
