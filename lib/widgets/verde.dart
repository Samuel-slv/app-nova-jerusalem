import 'package:flutter/material.dart';

/// Cores da fachada da Nova Jerusalém (só na tela de login)
class Verde {
  static const fachada = Color(0xFF2F7D2B);
  static const escuro = Color(0xFF1F5E1E);
  static const maisEscuro = Color(0xFF17491A);
}

/// Faixas verdes, umas mais escuras, separadas por listas brancas (como a parede da igreja)
void faixasVerdes(Canvas canvas, Rect r, double alturaFaixa, double lista) {
  const tons = [Verde.fachada, Verde.escuro, Verde.fachada, Verde.fachada, Verde.maisEscuro];
  canvas.save();
  canvas.clipRect(r);
  var i = 0;
  for (var y = r.top; y < r.bottom; y += alturaFaixa, i++) {
    canvas.drawRect(Rect.fromLTWH(r.left, y, r.width, alturaFaixa + 1), Paint()..color = tons[i % tons.length]);
    if (i > 0) canvas.drawRect(Rect.fromLTWH(r.left, y, r.width, lista), Paint()..color = Colors.white);
  }
  canvas.restore();
}

/// Faixa verde com as listas brancas no pé (tela de login no celular)
class ListasVerdes extends CustomPainter {
  const ListasVerdes();
  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawRect(Offset.zero & s, Paint()..color = Verde.fachada);
    faixasVerdes(canvas, Rect.fromLTRB(0, s.height - 39, s.width, s.height), 13, 2);
    canvas.drawRect(Rect.fromLTWH(0, s.height - 39, s.width, 2), Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(ListasVerdes _) => false;
}
