import 'package:flutter/material.dart';

import '../config.dart';
import '../services/db.dart';
import '../theme.dart';
import '../widgets/comum.dart';

/// Política de Privacidade, Termos de Uso e Exclusão de Dados.
/// Os dados da igreja (razão social, CNPJ, encarregado) vêm da Área da Liderança >
/// Dados da igreja — nada é inventado: o que não foi preenchido aparece como "a informar".
/// Textos preparados para revisão jurídica: não declaram conformidade com a LGPD.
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
    return s.isEmpty ? 'a informar' : s;
  }

  String get _contato {
    final partes = <String>[];
    final e = (_c?['encarregado_email'] ?? '').toString().trim();
    final w = (_c?['whatsapp'] ?? '').toString().trim();
    final m = (_c?['email'] ?? '').toString().trim();
    if (e.isNotEmpty) partes.add('e-mail $e');
    if (m.isNotEmpty && m != e) partes.add('e-mail $m');
    if (w.isNotEmpty) partes.add('WhatsApp $w');
    return partes.isEmpty ? 'os contatos da tela Fale Conosco' : partes.join(' ou ');
  }

  List<_Sec> _privacidade() => [
        _Sec('Quem é o responsável pelos seus dados', [
          'O controlador dos dados (quem decide como eles são usados) é a igreja abaixo, que mantém este aplicativo e o site.',
          '• Nome: ${Config.nomeCampo} – ${Config.nomeCongregacao}',
          '• Razão social: ${_v('razao_social')}',
          '• CNPJ: ${_v('cnpj')}',
          '• Endereço: ${_v('endereco')}',
          '• Encarregado pelo tratamento de dados (LGPD, art. 41): ${_v('encarregado_nome')}',
          '• Contato do encarregado: ${_v('encarregado_email')}',
        ]),
        const _Sec('Quais dados coletamos e para quê', [
          '• Pedido de oração: nome, motivo, por quem orar, o texto do pedido, se é urgente, se é público ou privado e se deve aparecer como "Anônimo" no mural. Finalidade: orar por você.',
          '• Telefone/WhatsApp: somente se você marcar "Quero ser contatado". Finalidade: o pastor e a liderança falarem com você. Sem essa marcação, o telefone não é guardado.',
          '• Código do pedido: um código aleatório mostrado depois do envio, para você pedir acesso, correção ou exclusão.',
          '• Registro do seu consentimento: data e hora (definidas pelo servidor) e a versão desta política em vigor.',
          '• Proteção contra envios em massa: guardamos um código derivado (hash com segredo) do endereço IP de quem enviou, que não permite ver o IP. Ele serve só para limitar envios repetidos e é apagado junto com o pedido.',
          '• Botão "Orei por isso": apenas um contador. Para evitar cliques repetidos, guardamos por até 1 dia o mesmo tipo de código derivado do IP, sem identificar quem tocou.',
          '• Liderança (somente quem tem acesso à área restrita): nome, e-mail e senha. A senha é guardada de forma criptografada (hash) pelo provedor de autenticação, e a igreja não tem acesso a ela. Ações da liderança nos pedidos (aprovar, encerrar, ver o telefone, apagar) ficam registradas.',
          '• Dados técnicos: como em qualquer site, os provedores que hospedam o app recebem o endereço IP e informações do navegador ou do aparelho para entregar o conteúdo.',
          'Não usamos ferramentas de publicidade, de estatística de visitas nem de rastreamento.',
        ]),
        const _Sec('Dados sensíveis e consentimento', [
          'Um pedido de oração pode revelar informações sobre saúde, vida familiar e convicção religiosa. A LGPD considera esses dados sensíveis (art. 5º, II). Por isso só registramos o pedido depois do seu consentimento específico e destacado, dado na própria tela, para as finalidades descritas ali (art. 11, I). Se você escolher "Público", o consentimento inclui a publicação do texto no mural após aprovação.',
          'Escreva apenas o necessário. No pedido público, não coloque detalhes de saúde nem nomes ou dados de outras pessoas. Evite dados de saúde de outras pessoas sem a autorização delas.',
          'Você pode revogar o consentimento a qualquer momento (veja "Seus direitos"). A revogação não afeta o que foi feito antes dela.',
        ]),
        const _Sec('Quem pode ver o seu pedido', [
          '• Privado: somente o pastor e as pessoas da lista de acesso da liderança.',
          '• Público: depois de aprovado pela liderança (a aprovação é sempre obrigatória), aparece no Mural de Oração para qualquer pessoa que use o app ou o site, mostrando somente o texto do pedido e o seu primeiro nome, ou "Anônimo" se você escolher. O telefone, o motivo, por quem orar e os demais dados nunca aparecem no mural.',
          '• O mural mostra os pedidos em aberto e, por 60 dias, os que foram encerrados como "oração atendida". A liderança pode tirar um pedido do mural a qualquer momento. Um pedido privado nunca é tornado público pela liderança.',
          '• O telefone fica escondido também na área da liderança: só aparece quando alguém da liderança toca em "Mostrar contato", e cada consulta fica registrada.',
        ]),
        const _Sec('Com quem os dados são compartilhados (operadores) e onde ficam', [
          'A igreja não vende nem cede os seus dados. Para funcionar, o app usa estes prestadores de serviço (operadores), que tratam os dados em nome da igreja:',
          '• Supabase: banco de dados (onde ficam os pedidos) e login da liderança. O banco de dados fica em São Paulo, Brasil.',
          '• Cloudflare: hospedagem e entrega do site (rede mundial) e, quando ativada, a verificação contra robôs (Turnstile), que recebe o IP e dados do navegador.',
          '• GitHub: guarda o código do aplicativo e publica o site. Não recebe os pedidos.',
          '• Google (gstatic): arquivos técnicos e fontes usados pela versão web do app; recebe o IP de quem abre o site.',
          '• bible-api.com: texto da Bíblia, quando você abre a Bíblia; recebe o IP de quem consulta.',
          '• WhatsApp (Meta): quando a liderança fala com você pelo WhatsApp, o número e as mensagens passam por esse serviço, conforme as regras dele.',
        ]),
        const _Sec('Transferência internacional', [
          'Com exceção do banco de dados (no Brasil), alguns desses serviços podem tratar dados fora do Brasil (por exemplo, nos Estados Unidos). Nesse caso há transferência internacional de dados, que deve seguir uma das hipóteses do art. 33 da LGPD, como as cláusulas contratuais oferecidas por esses prestadores.',
          'Links de WhatsApp, Google Agenda e Google Maps só abrem esses serviços quando você toca neles. A partir daí valem as políticas de cada um.',
        ]),
        const _Sec('Cookies e armazenamento no aparelho', [
          'O app e o site não usam cookies de publicidade nem de rastreamento. O único armazenamento local serve para manter conectada a pessoa da liderança que fez login. Ele é estritamente necessário e é apagado ao sair.',
        ]),
        const _Sec('Por quanto tempo guardamos', [
          '• Pedido em aberto: até a liderança encerrar. Se ficar 6 meses em aberto, ele é encerrado automaticamente e o telefone é apagado.',
          '• Pedido encerrado (oração atendida ou não atendida): apagado 12 meses depois do encerramento.',
          '• A limpeza roda automaticamente todos os dias. Você pode pedir a exclusão antes, a qualquer momento.',
          '• Registro de atividades da liderança (quem aprovou, encerrou, viu o contato ou apagou): até 2 anos, sem o telefone. Quando um pedido é apagado, uma cópia fica por até 30 dias nesse registro, acessível só ao administrador principal, para desfazer exclusões feitas por engano; depois disso a cópia é reduzida a dados não sensíveis.',
          '• Contas da liderança: enquanto a pessoa tiver acesso. A conta pode ser excluída pela própria pessoa no app.',
        ]),
        _Sec('Seus direitos', [
          'Pela LGPD (art. 18), você pode pedir a confirmação de que tratamos seus dados, o acesso a eles, a correção, a exclusão, a revogação do consentimento e informações sobre o compartilhamento. Também pode reclamar à Autoridade Nacional de Proteção de Dados (ANPD).',
          'Como pedir: fale com a igreja pelo $_contato e informe o CÓDIGO DO PEDIDO (mostrado depois do envio). Para confirmar que é você, a liderança pode pedir que a mensagem venha do mesmo WhatsApp informado no pedido. Sem o código, informe seu nome, o telefone usado e a data aproximada do envio.',
          'Prazo: respondemos em até 15 dias (art. 19 da LGPD). Se você revogar o consentimento ou pedir a exclusão, o seu pedido de oração é apagado.',
        ]),
        const _Sec('Crianças e adolescentes', [
          'Pedidos de menores de 18 anos devem ser enviados por um dos pais ou responsável, ou com a autorização deles.',
        ]),
        const _Sec('Segurança', [
          'Usamos conexão criptografada (HTTPS), regras de acesso no banco de dados (só a lista de acesso da liderança vê pedidos privados), telefone visível só sob registro, convite com código para novos acessos, limite de envios contra spam, registro das ações da liderança e senhas guardadas com hash. Nenhum sistema é 100% imune a falhas. Se houver um incidente que possa causar risco ou dano relevante, a igreja comunicará você e a ANPD, como manda a lei.',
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
          'O texto bíblico vem da tradução Almeida Revista e Corrigida (1911), de domínio público, por meio do serviço bible-api.com, e pode ficar indisponível se esse serviço sair do ar. Os ícones usam a biblioteca Material Icons (licença Apache 2.0).',
        ]),
        const _Sec('Área da liderança', [
          'O acesso é pessoal e intransferível, liberado pela própria igreja por convite. Quem tem acesso deve manter a senha em sigilo e usar os dados dos pedidos apenas para o cuidado pastoral, nunca para outra finalidade.',
        ]),
        const _Sec('Disponibilidade e alterações', [
          'O app pode passar por manutenção, mudar ou sair do ar. Estes termos podem ser atualizados, e a data da versão aparece no fim da página. Aplica-se a legislação brasileira.',
        ]),
      ];

  List<_Sec> _exclusao() => [
        _Sec('Como pedir acesso, correção ou exclusão dos seus dados', [
          '• Pedido de oração: fale com a igreja pelo $_contato e informe o CÓDIGO DO PEDIDO, que aparece na tela depois do envio. Para confirmar que é você, a liderança pode pedir que a mensagem venha do mesmo WhatsApp informado no pedido. Sem o código, informe seu nome, o telefone usado e a data aproximada do envio.',
          '• A liderança localiza o pedido pelo código e apaga na Área da Liderança (menu ⋮ > Apagar). Respondemos em até 15 dias.',
          '• Sem pedido de exclusão: o pedido é apagado 12 meses depois de ser encerrado. Se ficar 6 meses em aberto, é encerrado e o telefone é apagado.',
          '• Conta da liderança: no app, toque no cadeado > Área da Liderança > "Excluir minha conta". O e-mail sai da lista de acesso e o login é apagado. Se você não conseguir entrar, peça a exclusão pelo $_contato.',
          'Os dados são apagados do banco de dados principal. Uma cópia do pedido apagado fica por até 30 dias no registro interno de segurança (só o administrador principal acessa), para desfazer exclusões por engano, e depois é reduzida a dados não sensíveis. Cópias técnicas de segurança mantidas pelos provedores são descartadas conforme a rotina de cada um.',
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
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Cores.azul)),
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
