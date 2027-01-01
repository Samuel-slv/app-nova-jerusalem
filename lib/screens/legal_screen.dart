import 'package:flutter/material.dart';

import '../config.dart';
import '../services/db.dart';
import '../theme.dart';
import '../widgets/comum.dart';

/// Política de Privacidade, Termos de Uso e Exclusão de Dados.
/// Os dados da igreja (razão social, CNPJ, encarregado) vêm da Área da Liderança >
/// Dados da igreja — nada é inventado: o que não foi preenchido aparece como "não informado".
///
/// No site, cada página tem endereço próprio (para lojas de apps e para compartilhar):
///   /#/privacidade   /#/termos   /#/exclusao-de-dados
enum TipoLegal { privacidade, termos, exclusao }

class LegalScreen extends StatefulWidget {
  final TipoLegal tipo;
  const LegalScreen({super.key, required this.tipo});

  @override
  State<LegalScreen> createState() => _LegalScreenState();
}

class _Sec {
  final String titulo;
  final List<String> linhas; // linha que começa com "• " vira item de lista
  const _Sec(this.titulo, this.linhas);
}

class _LegalScreenState extends State<LegalScreen> {
  Map<String, dynamic>? _c;

  @override
  void initState() {
    super.initState();
    Db.config().then((v) {
      if (mounted) setState(() => _c = v);
    }).catchError((_) {
      if (mounted) setState(() => _c = <String, dynamic>{});
    });
  }

  String _v(String k) {
    final s = (_c?[k] ?? '').toString().trim();
    return s.isEmpty ? 'não informado' : s;
  }

  String get _contato {
    final partes = <String>[];
    final e = (_c?['encarregado_email'] ?? '').toString().trim();
    final w = (_c?['whatsapp'] ?? '').toString().trim();
    final m = (_c?['email'] ?? '').toString().trim();
    if (e.isNotEmpty) partes.add('e-mail $e');
    if (m.isNotEmpty && m != e) partes.add('e-mail $m');
    if (w.isNotEmpty) partes.add('WhatsApp $w');
    return partes.isEmpty ? 'atendimento presencial com o pastor ou a liderança, nos dias de culto' : partes.join(' ou ');
  }

  List<_Sec> _privacidade() => [
        _Sec('Quem é o responsável pelos seus dados', [
          'O controlador dos dados é a igreja abaixo, que mantém este aplicativo e o site.',
          '• Nome: ${Config.nomeCampo} – ${Config.nomeCongregacao}',
          '• Razão social: ${_v('razao_social')}',
          '• CNPJ: ${_v('cnpj')}',
          '• Endereço: ${_v('endereco')}',
          '• Encarregado de dados (LGPD): ${_v('encarregado_nome')} – ${_v('encarregado_email')}',
        ]),
        const _Sec('Quais dados coletamos e para quê', [
          '• Pedido de oração: nome completo, telefone/WhatsApp, motivo, por quem orar, o texto do pedido, se é urgente e se é público ou privado. Finalidade: orar por você e permitir que o pastor e a liderança entrem em contato com você.',
          '• Fotos da igreja e dos grupos: publicadas pela liderança e visíveis para todos, com a autorização das pessoas que aparecem.',
          '• Aniversariantes: nome, dia e mês (nunca o ano), com foto opcional, visíveis para todos, com a autorização da pessoa.',
          '• Registro do seu consentimento: data e hora, e a versão desta política que você aceitou.',
          '• Botão "Orei por isso": apenas um contador. Não identifica quem tocou.',
          '• Liderança (somente quem tem acesso à área restrita): nome, e-mail e senha. A senha é guardada de forma criptografada (hash) pelo provedor de autenticação, e a igreja não tem acesso a ela.',
          '• Dados técnicos: como em qualquer site, os provedores que hospedam o app recebem o endereço IP e informações do navegador ou do aparelho para entregar o conteúdo.',
          'Não usamos ferramentas de publicidade, de estatística de visitas nem de rastreamento.',
        ]),
        const _Sec('Dados sensíveis', [
          'Um pedido de oração pode revelar informações sobre saúde, vida familiar e convicção religiosa. A LGPD considera esses dados sensíveis (art. 5º, II). Por isso só registramos o pedido depois do seu consentimento específico e destacado, dado na própria tela (art. 11, I).',
          'Escreva apenas o necessário. Evite dados de saúde de outras pessoas sem a autorização delas.',
        ]),
        const _Sec('Quem pode ver o seu pedido', [
          '• Privado: somente o pastor e as pessoas da lista de acesso da liderança.',
          '• Público: aparece no Mural de Oração para qualquer pessoa que use o app ou o site, mostrando somente o seu primeiro nome e o texto do pedido. O telefone, o motivo, por quem orar e os demais dados nunca aparecem no mural. Quando a igreja ativa a aprovação, o pedido só aparece depois que a liderança aprova.',
          '• O mural mostra os pedidos em aberto e, por 60 dias, os que foram encerrados como "oração atendida". A liderança pode tirar um pedido do mural a qualquer momento.',
        ]),
        const _Sec('Com quem os dados são compartilhados', [
          'A igreja não vende nem cede os seus dados. Para funcionar, o app usa estes prestadores de serviço (operadores), que tratam os dados em nome da igreja:',
          '• Supabase: banco de dados e login da liderança.',
          '• Cloudflare: hospedagem do site.',
          '• GitHub: hospedagem do site (GitHub Pages) e do código.',
          '• Google (gstatic): arquivos técnicos e fontes usados pela versão web do app.',
          'Alguns desses serviços podem armazenar dados fora do Brasil. Nesse caso, a transferência internacional segue o art. 33 da LGPD.',
          'Links de WhatsApp, Google Agenda e Google Maps só abrem esses serviços quando você toca neles. A partir daí valem as políticas de cada um.',
        ]),
        const _Sec('Cookies e armazenamento no aparelho', [
          'O app e o site não usam cookies de publicidade nem de rastreamento. O login da liderança não fica guardado no aparelho: termina ao sair do painel, recarregar a página ou fechar o navegador.',
        ]),
        const _Sec('Por quanto tempo guardamos', [
          '• Pedidos de oração: ficam guardados enquanto estiverem em aberto, até a liderança encerrá-los (como oração atendida ou não atendida). Depois de encerrados, são apagados após 12 meses. A limpeza é executada sempre que a liderança acessa a tela de pedidos. Você pode pedir a exclusão antes a qualquer momento.',
          '• Fotos e aniversariantes: até a liderança apagar ou a pessoa pedir a retirada.',
          '• Contas da liderança: enquanto a pessoa tiver acesso. A pessoa pode pedir a exclusão da conta ao administrador principal.',
        ]),
        _Sec('Seus direitos', [
          'Pela LGPD (art. 18), você pode pedir a confirmação de que tratamos seus dados, o acesso a eles, a correção, a exclusão, a revogação do consentimento e informações sobre o compartilhamento. Também pode reclamar à Autoridade Nacional de Proteção de Dados (ANPD).',
          'Para exercer esses direitos, fale com a igreja pelo $_contato. Se você revogar o consentimento, o seu pedido de oração é apagado.',
        ]),
        const _Sec('Crianças e adolescentes', [
          'Fotos e aniversários de crianças e adolescentes só são publicados com a autorização dos pais ou responsáveis, que podem pedir a retirada a qualquer momento.',
          'Pedidos de menores de 18 anos devem ser enviados por um dos pais ou responsável, ou com a autorização deles.',
        ]),
        const _Sec('Segurança', [
          'Usamos conexão criptografada (HTTPS), regras de acesso no banco de dados (só a lista de acesso da liderança vê pedidos privados e telefones), senha própria para cada pessoa da liderança, limite de envios contra spam e senhas guardadas com hash. Nenhum sistema é 100% imune a falhas. Se houver um incidente que possa causar risco ou dano relevante, a igreja comunicará você e a ANPD, como manda a lei.',
        ]),
        const _Sec('Alterações', [
          'Esta política pode mudar. A data da versão aparece no fim da página, e uma mudança relevante será avisada no app.',
        ]),
      ];

  List<_Sec> _termos() => [
        const _Sec('Sobre o app', [
          'Este aplicativo e o site são gratuitos, sem fins comerciais, e servem para informar a programação da igreja, receber pedidos de oração e facilitar o contato com a congregação.',
        ]),
        const _Sec('Uso adequado', [
          '• Envie informações verdadeiras e respeitosas.',
          '• Não publique conteúdo ofensivo, discriminatório, enganoso, propaganda ou dados de outras pessoas sem a autorização delas.',
          '• A liderança pode recusar, tirar do mural ou apagar pedidos que não sigam estas regras.',
        ]),
        const _Sec('Pedidos de oração não substituem atendimento profissional', [
          'Em caso de emergência, procure ajuda imediata: SAMU 192, Polícia 190, Bombeiros 193. Em sofrimento emocional, o CVV atende de graça pelo telefone 188, 24 horas. A liderança vai procurar responder os pedidos, mas não há garantia de prazo de retorno.',
        ]),
        _Sec('Dízimos e ofertas', [
          'As contribuições são voluntárias e feitas por PIX direto para a conta da igreja. O app só mostra a chave e o QR Code. Ele não processa pagamentos nem guarda dados bancários. Confira o nome do favorecido no app do seu banco antes de confirmar. Para dúvidas sobre uma contribuição, fale com a igreja pelo $_contato.',
        ]),
        const _Sec('Conteúdo de terceiros', [
          'O texto bíblico é da Bíblia Livre (Textus Receptus), © 2018 Diego Santos, Mario Sérgio e Marco Teles (sites.google.com/site/biblialivre), usada sob a licença Creative Commons Atribuição 3.0 Brasil (creativecommons.org/licenses/by/3.0/br), com pequenas correções de digitação e espaçamento. Os ícones usam a biblioteca Material Icons (licença Apache 2.0).',
        ]),
        const _Sec('Área da liderança', [
          'O acesso é pessoal e intransferível, liberado pela própria igreja. Quem tem acesso deve manter a senha em sigilo e usar os dados dos pedidos apenas para o cuidado pastoral, nunca para outra finalidade.',
        ]),
        const _Sec('Disponibilidade e alterações', [
          'O app pode passar por manutenção, mudar ou sair do ar. Estes termos podem ser atualizados, e a data da versão aparece no fim da página. Aplica-se a legislação brasileira.',
        ]),
      ];

  List<_Sec> _exclusao() => [
        _Sec('Como pedir a exclusão dos seus dados', [
          '• Pedido de oração: peça a exclusão pelo $_contato, informando seu nome e telefone. A liderança apaga o pedido na Área da Liderança (menu ⋮ > Apagar). Sem pedido de exclusão, ele é apagado 12 meses depois de ser encerrado pela liderança.',
          '• Conta da liderança: peça a exclusão ao administrador principal ou pelo $_contato. Você sai da lista de acesso e o login é apagado.',
          'Os dados são apagados do banco de dados principal. Cópias técnicas de segurança mantidas pelos provedores são descartadas conforme a rotina de cada um.',
        ]),
      ];

  @override
  Widget build(BuildContext context) {
    final titulo = switch (widget.tipo) {
      TipoLegal.privacidade => 'Política de Privacidade',
      TipoLegal.termos => 'Termos de Uso',
      TipoLegal.exclusao => 'Exclusão de dados',
    };
    final secoes = switch (widget.tipo) {
      TipoLegal.privacidade => _privacidade(),
      TipoLegal.termos => _termos(),
      TipoLegal.exclusao => _exclusao(),
    };
    return Scaffold(
      appBar: AppBar(title: Text(titulo)),
      body: _c == null
          ? const Carregando()
          : Centralizado(
              max: 760,
              child: SelectionArea(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
                  children: [
                    Semantics(
                      header: true,
                      child: Text(titulo, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                    ),
                    const SizedBox(height: 4),
                    Text('${Config.nomeCampo} · ${Config.nomeCongregacao}',
                        style: const TextStyle(color: Colors.black54)),
                    for (final s in secoes) ...[
                      const SizedBox(height: 20),
                      Semantics(
                        header: true,
                        child: Text(s.titulo,
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Cores.principal)),
                      ),
                      const SizedBox(height: 6),
                      for (final l in s.linhas)
                        Padding(
                          padding: EdgeInsets.only(bottom: 6, left: l.startsWith('• ') ? 8 : 0),
                          child: Text(l, style: const TextStyle(fontSize: 15, height: 1.45)),
                        ),
                    ],
                    const SizedBox(height: 24),
                    const Text('Versão de ${Config.versaoPolitica}',
                        style: TextStyle(color: Colors.black54, fontSize: 13)),
                    const SizedBox(height: 16),
                    Wrap(spacing: 8, children: [
                      if (widget.tipo != TipoLegal.privacidade)
                        TextButton(
                            onPressed: () => Navigator.pushNamed(context, '/privacidade'),
                            child: const Text('Política de Privacidade')),
                      if (widget.tipo != TipoLegal.termos)
                        TextButton(
                            onPressed: () => Navigator.pushNamed(context, '/termos'),
                            child: const Text('Termos de Uso')),
                      if (widget.tipo != TipoLegal.exclusao)
                        TextButton(
                            onPressed: () => Navigator.pushNamed(context, '/exclusao-de-dados'),
                            child: const Text('Exclusão de dados')),
                    ]),
                  ],
                ),
              ),
            ),
    );
  }
}
