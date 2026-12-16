import 'package:flutter/material.dart';

import '../../services/db.dart';
import '../../widgets/comum.dart';

/// Dados da igreja: endereço, contatos, redes sociais, dados legais e mural.
/// (O PIX tem tela própria: Área da Liderança > Ofertas (PIX).)
class ConfigAdmin extends StatefulWidget {
  const ConfigAdmin({super.key});
  @override
  State<ConfigAdmin> createState() => _ConfigAdminState();
}

class _ConfigAdminState extends State<ConfigAdmin> {
  static const _grupos = <String, List<List<String>>>{
    'Igreja': [
      ['sobre', 'Texto de apresentação', 'Ex.: Uma igreja que ama a Deus e as pessoas'],
      ['endereco', 'Endereço completo', 'Rua, número, bairro, cidade - UF'],
      ['maps_url', 'Link do Google Maps (opcional)', 'Se vazio, o app procura pelo endereço'],
    ],
    'Contatos': [
      ['whatsapp', 'WhatsApp da secretaria', '(00) 00000-0000'],
      ['telefone', 'Telefone', ''],
      ['email', 'E-mail', ''],
    ],
    'Redes sociais': [
      ['instagram', 'Instagram', '@usuario'],
      ['youtube', 'YouTube', '@canal ou link'],
      ['facebook', 'Facebook', 'nome da página ou link'],
    ],
    'Dados legais (aparecem na Política de Privacidade)': [
      ['razao_social', 'Razão social da igreja (como no CNPJ)', ''],
      ['cnpj', 'CNPJ', '00.000.000/0000-00'],
      ['encarregado_nome', 'Encarregado de dados (LGPD) — nome', 'Pessoa que responde sobre dados pessoais'],
      ['encarregado_email', 'Encarregado de dados — e-mail', ''],
    ],
  };

  final Map<String, TextEditingController> _c = {};
  bool _carregando = true;
  bool _salvando = false;
  String? _erro;

  @override
  void initState() {
    super.initState();
    for (final g in _grupos.values) {
      for (final f in g) {
        _c[f[0]] = TextEditingController();
      }
    }
    _carregar();
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _carregar() async {
    try {
      final d = await Db.config();
      _c.forEach((k, c) => c.text = (d[k] ?? '').toString());
      if (mounted) setState(() => _carregando = false);
    } catch (e) {
      if (mounted) {
        setState(() {
          _erro = mensagemAmigavel(e);
          _carregando = false;
        });
      }
    }
  }

  Future<void> _salvar() async {
    setState(() => _salvando = true);
    final dados = <String, dynamic>{};
    _c.forEach((k, c) => dados[k] = vazio(c.text));
    try {
      await Db.salvarConfig(dados);
      if (mounted) {
        mostrarMsg(context, 'Dados salvos!');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _salvando = false);
        mostrarMsg(context, mensagemAmigavel(e));
      }
    }
  }

  static String? vazio(String s) => s.trim().isEmpty ? null : s.trim();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Dados da igreja')),
      body: _carregando
          ? const Carregando()
          : _erro != null
              ? ErroView(mensagem: _erro!, onTentar: _carregar)
              : Centralizado(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                    children: [
                      for (final g in _grupos.entries) ...[
                        Secao(g.key),
                        for (final f in g.value) ...[
                          TextField(
                            controller: _c[f[0]],
                            maxLines: f[0] == 'sobre' ? 3 : 1,
                            decoration: InputDecoration(labelText: f[1], hintText: f[2].isEmpty ? null : f[2]),
                          ),
                          const SizedBox(height: 12),
                        ],
                      ],
                      const Secao('Mural de oração'),
                      Card(
                        color: Colors.white,
                        surfaceTintColor: Colors.white,
                        // Por segurança e LGPD, a aprovação passou a ser sempre obrigatória (regra no banco).
                        child: const ListTile(
                          leading: Icon(Icons.verified_outlined),
                          title: Text('Pedidos públicos sempre passam por aprovação'),
                          subtitle: Text('Cada pedido público só aparece no mural depois que a liderança aprova '
                              '(evita conteúdo impróprio ou dados de outras pessoas no site).'),
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _salvando ? null : _salvar,
                        icon: const Icon(Icons.save),
                        label: const Text('Salvar'),
                      ),
                    ],
                  ),
                ),
    );
  }
}
