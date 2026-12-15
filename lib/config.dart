// =====================================================================
//  CONFIGURAÇÃO DO APP  — este é o único arquivo que você precisa editar
// =====================================================================

class Config {
  // 1) Cole aqui os dados do seu projeto Supabase
  //    (Supabase > Project Settings > API / Data API)
  static const supabaseUrl = 'COLE_AQUI_A_PROJECT_URL';
  static const supabaseAnonKey = 'COLE_AQUI_A_CHAVE_ANON_OU_PUBLISHABLE';

  // 2) Nomes que aparecem no app
  static const nomeCampo = 'AD3 CIADSETA';
  static const nomeCongregacao = 'Congregação Nova Jerusalém';
  static const nomeCurto = 'Nova Jerusalém';

  // Link do APK para Android (preenchido sozinho pela publicação automática)
  static const linkApk = String.fromEnvironment('LINK_APK');

  // Data da versão da Política de Privacidade e dos Termos (mude quando alterar o texto)
  static const versaoPolitica = '15/12/2026';

  static bool get configurado => supabaseUrl.startsWith('https://');
}
