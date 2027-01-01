/// Situação do navegador para instalar o site na tela inicial.
class PwaInfo {
  final bool ios;
  final bool android;
  final bool movel;
  final bool safari;
  final bool instalado; // já está aberto pelo ícone da tela inicial
  final bool podePrompt; // o navegador oferece a instalação direta (Android/computador)
  const PwaInfo({
    required this.ios,
    required this.android,
    required this.movel,
    required this.safari,
    required this.instalado,
    required this.podePrompt,
  });
}
