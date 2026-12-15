// =====================================================================
//  CONFIGURAÇÃO DO APP  — este é o único arquivo que você precisa editar
// =====================================================================

class Config {
  // 1) Cole aqui os dados do seu projeto Supabase
  //    (Supabase > Project Settings > API / Data API)
  static const supabaseUrl = 'https://nljoactpuhkaknzoeoqj.supabase.co';
  static const supabaseAnonKey =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Im5sam9hY3RwdWhrYWtuem9lb3FqIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTczNTY5NDQsImV4cCI6MjExMjkzMjk0NH0.G5rR34wI2yvYQxooCA5CjwDqvDssm12NbDDhWMzwJdo';
  // (chave pública "anon": pode ficar no app; a segurança está nas regras do banco)

  // 2) Nomes que aparecem no app
  static const nomeCampo = 'AD3 CIADSETA';
  static const nomeCongregacao = 'Congregação Nova Jerusalém';
  static const nomeCurto = 'Nova Jerusalém';

  // Link do APK para Android (preenchido sozinho pela publicação automática)
  static const linkApk = String.fromEnvironment('LINK_APK');

  // Data da versão da Política de Privacidade e dos Termos (mude quando alterar o texto)
  static const versaoPolitica = '15/12/2026 (rev. 2)';

  static bool get configurado => supabaseUrl.startsWith('https://');
}
