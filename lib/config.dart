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

  // Data da versão da Política de Privacidade e dos Termos (mude quando alterar o texto)
  static const versaoPolitica = '15/12/2026 (rev. 2)';

  // Fuso horário da igreja em horas em relação ao UTC (Brasília = -3). Usado em lib/util/tempo.dart
  static const fusoHorasUtc = -3;

  // 3) Cloudflare Turnstile ("não sou robô") — chave PÚBLICA do site (Site Key), não a secreta.
  //    Cloudflare > Turnstile > Add widget (domínio nova-jerusalem.pages.dev) > copie a "Site Key".
  //    Vazio = desligado. A chave SECRETA vai só no painel do Supabase/Edge Function, nunca aqui.
  static const turnstileSiteKey = '';

  static bool get configurado => supabaseUrl.startsWith('https://');
}
