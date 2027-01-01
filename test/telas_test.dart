import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nova_jerusalem/config.dart';
import 'package:nova_jerusalem/screens/harpa_screen.dart';
import 'package:nova_jerusalem/screens/localizacao_screen.dart';
import 'package:nova_jerusalem/util/imagem.dart';

void main() {
  test('busca da Harpa só aceita número de 1 a 640', () {
    expect(numeroDoHino('1'), 1);
    expect(numeroDoHino('015'), 15);
    expect(numeroDoHino('640'), 640);
    for (final s in ['', '0', '641', '999', '-1', '1.5', 'abc', '1a', ' 15', '٣', '<script>alert(1)</script>', "1' OR '1'='1"]) {
      expect(numeroDoHino(s), isNull, reason: s);
    }
  });

  test('rota usa o ponto exato quando o link do mapa tem coordenadas', () {
    final (g, w) = linksDeRota('Rua 1, Palmas', 'https://www.google.com/maps/search/?api=1&query=-10.31944%2C-48.32419');
    expect(g, endsWith('destination=-10.31944%2C-48.32419'));
    expect(w, contains('ll=-10.31944%2C-48.32419'));
    expect(Config.linkMapa(Config.enderecoPadrao, ''), endsWith('query=-10.31944%2C-48.32419'));
    expect(Config.linkMapa('Rua Nova, 2', ''), endsWith('query=Rua%20Nova%2C%202')); // mudou de endereço: não fica no ponto antigo
    final (g2, w2) = linksDeRota('Rua 1, Palmas', 'https://maps.app.goo.gl/abc');
    expect(g2, endsWith('destination=Rua%201%2C%20Palmas'));
    expect(w2, contains('q=Rua%201'));
  });

  test('só imagem de verdade passa, pelo conteúdo e não pelo nome', () {
    expect(tipoDaImagem(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0])), 'jpg');
    expect(tipoDaImagem(Uint8List.fromList('<svg onload=alert(1)>'.codeUnits)), isNull);
    expect(tipoDaImagem(Uint8List(0)), isNull);
  });

  test('a Harpa tem os 640 hinos em ordem; letra só com autor em domínio público', () {
    final h = [
      for (final j in jsonDecode(File('assets/harpa.json').readAsStringSync()) as List)
        Hino.fromJson(j as Map<String, dynamic>)
    ];
    expect([for (final x in h) x.numero], [for (var i = 1; i <= totalHinos; i++) i]);
    const livres = {'Henry Maxwell Wright', 'Frida Vingren', 'Gunnar Vingren', 'João Gomes da Rocha', 'Kalley'};
    for (final x in h) {
      expect(x.titulo, isNotEmpty);
      if (x.estrofes.isNotEmpty) expect(livres, contains(x.autor), reason: '${x.numero}');
    }
    expect(h.where((x) => x.estrofes.isNotEmpty).length, 62);
  });
}
