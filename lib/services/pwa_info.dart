/// Situação do navegador para instalar o site como aplicativo.
class PwaInfo {
  final bool ios;
  final bool android;
  final bool movel;
  final bool safari;
  final bool instalado; // já está aberto como aplicativo
  final bool podePrompt; // o navegador oferece a instalação direta (Android/computador)
  const PwaInfo({
    required this.ios,
    required this.android,
    required this.movel,
    required this.safari,
    required this.instalado,
    required this.podePrompt,
  });

  /// "Instalar aplicativo" no celular, "Instalar site" no computador
  String get rotulo => movel ? 'Instalar aplicativo' : 'Instalar site';
}
