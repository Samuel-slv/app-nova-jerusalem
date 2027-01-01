import 'package:flutter/material.dart';

/// Cores do app. Troque aqui para mudar o app inteiro.
class Cores {
  /// Verde da fachada da Nova Jerusalém (para voltar ao azul: 0xFF0B2A5B e 0xFF061A3A)
  static const principal = Color(0xFF1F5E1E);
  static const principalEscuro = Color(0xFF0C2E10);
  static const dourado = Color(0xFFC9A227);

  /// Para letras em cima do verde escuro
  static const douradoClaro = Color(0xFFF0C95A);
  static const fundo = Color(0xFFF4F8F3);
}

class AppTheme {
  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: Cores.principal,
      primary: Cores.principal,
      secondary: Cores.dourado,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: Cores.fundo,
      appBarTheme: const AppBarTheme(
        backgroundColor: Cores.principal,
        foregroundColor: Colors.white,
        centerTitle: true,
        elevation: 0,
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: Cores.dourado,
        foregroundColor: Colors.black,
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        filled: true,
        fillColor: Colors.white,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: Cores.principal,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }
}
