import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models.dart';
import '../services/db.dart';
import '../services/turnstile.dart';
import '../theme.dart';
import '../widgets/comum.dart';

/// Pedidos de oração:
///  - aba "Enviar pedido": a pessoa escolhe PÚBLICO (vai pro mural) ou PRIVADO (só liderança)
///  - aba "Mural de oração": todos veem os pedidos públicos e tocam em "Orei"
class OracaoScreen extends StatelessWidget {
  const OracaoScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Pedidos de Oração'),
          bottom: const TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Cores.dourado,
            tabs: [Tab(text: 'Enviar pedido'), Tab(text: 'Mural de oração')],
          ),
        ),
        body: const TabBarView(children: [_EnviarPedido(), MuralOracao()]),
      ),
    );
  }
}

class _EnviarPedido extends StatefulWidget {
  const _EnviarPedido();
  @override
  State<_EnviarPedido> createState() => _EnviarPedidoState();
}

class _EnviarPedidoState extends State<_EnviarPedido> {
  // Aviso para quem escolhe tornar o pedido público (texto da igreja, ajustado para dizer
  // exatamente o que aparece: o TEXTO do pedido e o primeiro nome ou "Anônimo").
  static const avisoPublico = 'Se você escolher publicar no mural, o texto do pedido e seu primeiro nome '
      "(ou 'Anônimo') ficam visíveis a todos após aprovação da liderança. Seu telefone nunca é mostrado.";
  static const orientacaoPublico = 'No pedido público, não escreva detalhes de saúde (diagnósticos, exames) '
      'nem nomes completos ou dados de outras pessoas. Para isso, prefira "Privado".';

  final _form = GlobalKey<FormState>();
  final _nome = TextEditingController();
  final _telefone = TextEditingController();
  final _porQuem = TextEditingController();
  final _pedido = TextEditingController();
  String? _motivo;
  bool _publico = false;
  bool _anonimo = false;
  bool _querContato = true;
  bool _urgente = false;
  bool _consentiu = false;
  String? _erroConsentimento;
  bool _enviando = false;
  bool _enviado = false;
  String? _codigo;

  @override
  void dispose() {
    _nome.dispose();
    _telefone.dispose();
    _porQuem.dispose();
    _pedido.dispose();
    super.dispose();
  }

  Future<void> _enviar() async {
    final ok = _form.currentState!.validate();
    setState(() => _erroConsentimento = _consentiu ? null : 'Para enviar, marque a autorização acima.');
    if (!ok || !_consentiu) return;
    setState(() => _enviando = true);
    try {
      // CAPTCHA (Cloudflare Turnstile): quando configurado, o pedido vai pela verificação do servidor.
      String? token;
      try {
        token = await obterTokenTurnstile();
      } catch (_) {
        token = null;
      }
      final codigo = await Db.enviarPedido(
        nome: _nome.text,
        telefone: _telefone.text,
        motivo: _motivo ?? 'Outro',
        porQuem: _porQuem.text,
        pedido: _pedido.text,
        publico: _publico,
        urgente: _urgente,
        anonimo: _publico && _anonimo,
        querContato: _querContato,
        tokenCaptcha: token,
      );
      if (!mounted) return;
      setState(() {
        _enviando = false;
        _enviado = true;
        _codigo = codigo;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _enviando = false);
      mostrarMsg(context, Db.mensagemPedido(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_enviado) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.favorite, color: Cores.dourado, size: 56),
            const SizedBox(height: 16),
            const Text('Pedido recebido!', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(
              _publico
                  ? 'Depois de aprovado pela liderança, seu pedido aparece no Mural de Oração com '
                      '${_anonimo ? '"Anônimo" no lugar do nome' : 'o seu primeiro nome'}. '
                      '${_querContato ? 'Seu telefone fica visível só para o pastor e a liderança.' : ''}'
                  : 'Seu pedido foi enviado somente para o pastor e a liderança.',
              textAlign: TextAlign.center,
            ),
            if (_codigo != null && _codigo!.isNotEmpty) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.black12),
                ),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text('Código do seu pedido', style: TextStyle(color: Colors.black54, fontSize: 13)),
                  const SizedBox(height: 4),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    SelectableText(_codigo!,
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: 2)),
                    IconButton(
                      tooltip: 'Copiar código',
                      icon: const Icon(Icons.copy, size: 20),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: _codigo!));
                        if (context.mounted) mostrarMsg(context, 'Código copiado.');
                      },
                    ),
                  ]),
                  const SizedBox(height: 4),
                  const Text(
                    'Guarde este código. Com ele você pode pedir para ver, corrigir ou apagar o seu pedido '
                    '(veja "Exclusão de dados").',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.black54, fontSize: 12.5),
                  ),
                ]),
              ),
            ],
            if (_urgente && _querContato) ...[
              const SizedBox(height: 8),
              const Text('Marcamos como URGENTE. A liderança pode entrar em contato pelo seu telefone.',
                  textAlign: TextAlign.center, style: TextStyle(color: Color(0xFFC62828))),
            ],
            const SizedBox(height: 8),
            const Text('"Orai uns pelos outros" — Tiago 5:16',
                style: TextStyle(fontStyle: FontStyle.italic, color: Colors.black54)),
            const SizedBox(height: 24),
            OutlinedButton(
              onPressed: () {
                _pedido.clear();
                _porQuem.clear();
                setState(() {
                  _enviado = false;
                  _urgente = false;
                  _consentiu = false;
                  _codigo = null;
                });
              },
              child: const Text('Enviar outro pedido'),
            ),
          ]),
        ),
      );
    }

    String? obrigatorio(String? v) => (v ?? '').trim().isEmpty ? 'Preencha este campo' : null;

    return Centralizado(
      child: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _nome,
              textCapitalization: TextCapitalization.words,
              maxLength: 120,
              decoration: const InputDecoration(
                labelText: 'Nome *',
                counterText: '',
                helperText: 'No mural aparece só o primeiro nome (ou "Anônimo", se você escolher).',
              ),
              validator: obrigatorio,
            ),
            const SizedBox(height: 6),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _querContato,
              onChanged: (v) => setState(() => _querContato = v),
              title: const Text('Quero ser contatado pela liderança', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(_querContato
                  ? 'Informe seu telefone/WhatsApp para o pastor ou a liderança falar com você.'
                  : 'Sem contato: a liderança ora por você, mas não guardamos telefone e não conseguimos retornar.'),
            ),
            if (_querContato) ...[
              const SizedBox(height: 6),
              TextFormField(
                controller: _telefone,
                keyboardType: TextInputType.phone,
                maxLength: 20,
                decoration: const InputDecoration(
                  labelText: 'Telefone / WhatsApp *',
                  hintText: '(00) 00000-0000',
                  counterText: '',
                  helperText: 'Só o pastor e a liderança veem. Nunca aparece no mural.',
                ),
                validator: (v) {
                  final t = (v ?? '').trim();
                  if (RegExp(r'[^0-9 ()+.\-]').hasMatch(t)) return 'Use só números (com DDD)';
                  final d = t.replaceAll(RegExp(r'[^0-9]'), '');
                  return (d.length < 10 || d.length > 13) ? 'Coloque o número com DDD' : null;
                },
              ),
            ],
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              value: _motivo,
              decoration: const InputDecoration(labelText: 'Motivo da oração *'),
              items: [for (final m in motivosOracao) DropdownMenuItem(value: m, child: Text(m))],
              onChanged: (v) => setState(() => _motivo = v),
              validator: (v) => v == null ? 'Escolha o motivo' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _porQuem,
              maxLength: 200,
              decoration: const InputDecoration(
                counterText: '',
                labelText: 'Por quem devemos orar?',
                hintText: 'Ex.: por mim, pela minha mãe Maria',
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _pedido,
              maxLines: 5,
              maxLength: 2000,
              decoration: const InputDecoration(labelText: 'Conte o seu pedido *', alignLabelWithHint: true),
              validator: (v) => (v ?? '').trim().length < 3 ? 'Escreva o seu pedido' : null,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _urgente,
              activeColor: Color(0xFFC62828),
              onChanged: (v) => setState(() => _urgente = v),
              title: const Text('É urgente / emergência', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text('A liderança verá este pedido em destaque. '
                  '${_querContato ? '' : 'Para receber retorno, marque "Quero ser contatado". '}'
                  'Em emergência ligue 192 (SAMU) ou 188 (CVV, apoio emocional).'),
            ),
            const SizedBox(height: 8),
            const Text('Quem pode ver o seu pedido?', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            _Opcao(
              selecionada: !_publico,
              icone: Icons.lock_outline,
              titulo: 'Privado',
              texto: 'Somente o pastor e a liderança.',
              onTap: () => setState(() => _publico = false),
            ),
            const SizedBox(height: 8),
            _Opcao(
              selecionada: _publico,
              icone: Icons.groups_outlined,
              titulo: 'Público',
              texto: 'Aparece no Mural de Oração do site para a igreja orar junto, depois de aprovado pela liderança.',
              onTap: () => setState(() => _publico = true),
            ),
            // Aviso claro, exibido assim que a pessoa escolhe "Público"
            if (_publico)
              Semantics(
                liveRegion: true,
                child: Container(
                  margin: const EdgeInsets.only(top: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF8E1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFB45309)),
                  ),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Icon(Icons.info_outline, color: Color(0xFF92400E)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text(avisoPublico,
                            style: TextStyle(color: Color(0xFF78350F), fontSize: 14, height: 1.4, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 6),
                        const Text(orientacaoPublico,
                            style: TextStyle(color: Color(0xFF78350F), fontSize: 13, height: 1.35)),
                      ]),
                    ),
                  ]),
                ),
              ),
            if (_publico)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _anonimo,
                onChanged: (v) => setState(() => _anonimo = v),
                title: const Text('Publicar como anônimo', style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: const Text('No mural aparece "Anônimo" no lugar do seu nome. A liderança ainda vê o seu nome.'),
              ),
            const SizedBox(height: 16),
            // LGPD art. 11, I: consentimento específico e destacado para dados sensíveis
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _erroConsentimento != null ? Colors.red : Colors.black26),
              ),
              child: CheckboxListTile(
                value: _consentiu,
                controlAffinity: ListTileControlAffinity.leading,
                onChanged: (v) => setState(() {
                  _consentiu = v ?? false;
                  if (_consentiu) _erroConsentimento = null;
                }),
                title: const Text(
                  'Autorizo a igreja a guardar e usar os dados deste pedido, inclusive informações de saúde, '
                  'família ou fé que eu escrever (dados sensíveis), para orar por mim e, se eu pedi contato, '
                  'para o pastor e a liderança falarem comigo. Se eu escolhi "Público", autorizo também a '
                  'publicação do texto no mural após aprovação. '
                  'Tenho 18 anos ou mais, ou estou enviando com o meu responsável.',
                  style: TextStyle(fontSize: 13.5, height: 1.35),
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'O pedido fica guardado até a liderança encerrá-lo (se ficar 6 meses em aberto, é encerrado e o '
                    'telefone é apagado) e é apagado 12 meses depois do encerramento. Você pode pedir a exclusão '
                    'antes, a qualquer momento, com o código que aparece depois do envio.',
                    style: TextStyle(fontSize: 12.5, color: Colors.black.withValues(alpha: 0.65)),
                  ),
                ),
              ),
            ),
            if (_erroConsentimento != null)
              Padding(
                padding: const EdgeInsets.only(top: 6, left: 4),
                child: Text(_erroConsentimento!, style: const TextStyle(color: Color(0xFFC62828), fontSize: 13)),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => Navigator.pushNamed(context, '/privacidade'),
                icon: const Icon(Icons.privacy_tip_outlined, size: 18),
                label: const Text('Ler a Política de Privacidade'),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _enviando ? null : _enviar,
              icon: _enviando
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.send),
              label: const Text('Enviar pedido'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Opcao extends StatelessWidget {
  final bool selecionada;
  final IconData icone;
  final String titulo;
  final String texto;
  final VoidCallback onTap;
  const _Opcao({
    required this.selecionada,
    required this.icone,
    required this.titulo,
    required this.texto,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selecionada ? Cores.azul.withValues(alpha: 0.07) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selecionada ? Cores.azul : Colors.black12, width: selecionada ? 2 : 1),
        ),
        child: Row(children: [
          Icon(icone, color: selecionada ? Cores.azul : Colors.black45),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(titulo, style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(texto, style: const TextStyle(color: Colors.black54, fontSize: 13)),
            ]),
          ),
          Icon(selecionada ? Icons.radio_button_checked : Icons.radio_button_off,
              color: selecionada ? Cores.azul : Colors.black26),
        ]),
      ),
    );
  }
}

class MuralOracao extends StatefulWidget {
  const MuralOracao({super.key});
  @override
  State<MuralOracao> createState() => _MuralOracaoState();
}

class _MuralOracaoState extends State<MuralOracao> {
  List<({PedidoOracao pedido, String token})>? _pedidos;
  String? _erro;
  final Map<String, int> _contagem = {};
  final Set<String> _orei = {};

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    setState(() => _erro = null);
    try {
      final p = await Db.mural();
      if (mounted) setState(() => _pedidos = p);
    } catch (e) {
      if (mounted) setState(() => _erro = 'Verifique a internet e tente de novo.');
    }
  }

  Future<void> _orar(PedidoOracao p, String token) async {
    if (token.isEmpty || _orei.contains(token)) return;
    setState(() {
      _orei.add(token);
      _contagem[token] = (_contagem[token] ?? p.orando) + 1;
    });
    try {
      final n = await Db.orarPor(token);
      if (mounted && n > 0) setState(() => _contagem[token] = n);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (_erro != null) return ErroView(mensagem: _erro!, onTentar: _carregar);
    if (_pedidos == null) return const Carregando();
    if (_pedidos!.isEmpty) {
      return const Vazio(texto: 'Nenhum pedido público no momento.', icone: Icons.front_hand_outlined);
    }
    return RefreshIndicator(
      onRefresh: _carregar,
      child: Centralizado(
        child: ListView.builder(
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: _pedidos!.length,
          itemBuilder: (context, i) {
            final p = _pedidos![i].pedido;
            final token = _pedidos![i].token;
            final n = _contagem[token] ?? p.orando;
            final orei = _orei.contains(token);
            return Card(
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              color: Colors.white,
              surfaceTintColor: Colors.white,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(
                      child: Text(p.primeiroNome, style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                    if (p.atendido)
                      const Chip(
                        visualDensity: VisualDensity.compact,
                        backgroundColor: Color(0xFFE8F5E9),
                        label: Text('Oração atendida 🙌', style: TextStyle(color: Color(0xFF1B5E20), fontSize: 12)),
                      ),
                  ]),
                  // No mural aparecem SOMENTE o primeiro nome (ou "Anônimo") e o pedido (nada de telefone ou outros dados)
                  const SizedBox(height: 6),
                  Text(p.pedido, style: const TextStyle(fontSize: 15)),
                  Row(children: [
                    Text(n == 0 ? 'Seja o primeiro a orar' : '$n ${n == 1 ? 'pessoa orou' : 'pessoas oraram'}',
                        style: const TextStyle(color: Colors.black54, fontSize: 13)),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: orei ? null : () => _orar(p, token),
                      icon: Icon(orei ? Icons.favorite : Icons.front_hand_outlined),
                      label: Text(orei ? 'Orei' : 'Orei por isso'),
                    ),
                  ]),
                ]),
              ),
            );
          },
        ),
      ),
    );
  }
}
