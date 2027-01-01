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
  static const versaoPolitica = '01/01/2027 (rev. 3)';

  // Fuso horário da igreja em horas em relação ao UTC (Brasília = -3). Usado em lib/util/tempo.dart
  static const fusoHorasUtc = -3;

  /// Redes sociais. A da congregação pode ser trocada no painel (Dados da igreja).
  static const instagramPadrao = 'https://www.instagram.com/ad3.nova.jerusalem/';
  static const instagramDosGrupos = [
    ('Jovens', 'https://www.instagram.com/adoradoresdecristo_ad3/'),
  ];

  /// Usado enquanto o endereço não é preenchido em Dados da igreja
  static const enderecoPadrao = 'Jardim Aureny III (Taquaralto), Palmas - TO, 77062-078';

  /// Link do mapa: o cadastrado; senão o ponto exato (só vale para o endereço padrão); senão procura o endereço
  static String linkMapa(String endereco, String mapsUrl) => mapsUrl.isNotEmpty
      ? mapsUrl
      : 'https://www.google.com/maps/search/?api=1&query='
          '${endereco == enderecoPadrao ? '-10.31944%2C-48.32419' : Uri.encodeComponent(endereco)}';

  static bool get configurado => supabaseUrl.startsWith('https://');
}
