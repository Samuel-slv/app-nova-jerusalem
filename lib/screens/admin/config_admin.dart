import 'package:flutter/material.dart';

import '../../services/db.dart';
import '../../widgets/comum.dart';

/// Dados da igreja: endereço, contatos, redes sociais e PIX.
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
    'PIX (dízimos e ofertas)': [
      ['pix_chave', 'Chave PIX', ''],
      ['pix_favorecido', 'Nome do favorecido (como está no banco)', ''],
      ['pix_cidade', 'Cidade da conta', ''],
      ['pix_banco', 'Banco (opcional)', ''],
    ],
  };

  final Map<String, TextEditingController> _c = {};
  String _pixTipo = 'aleatoria';
  bool _muralAprovacao = true;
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
      _pixTipo = (d['pix_tipo'] ?? 'aleatoria').toString();
      _muralAprovacao = (d['mural_aprovacao'] ?? true) as bool;
      if (mounted) setState(() => _carregando = false);
    } catch (e) {
      if (mounted) {
        setState(() {
          _erro = '$e';
          _carregando = false;
        });
      }
    }
  }

  Future<void> _salvar() async {
    setState(() => _salvando = true);
    final dados = <String, dynamic>{'pix_tipo': _pixTipo, 'mural_aprovacao': _muralAprovacao};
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
        mostrarMsg(context, 'Erro ao salvar: $e');
      }
    }
  }

  static String? vazio(String s) => s.trim().isEmpty ? null : s.trim();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Dados da igreja e PIX')),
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
                        if (g.key.startsWith('PIX')) ...[
                          DropdownButtonFormField<String>(
                            value: _pixTipo,
                            decoration: const InputDecoration(labelText: 'Tipo da chave PIX'),
                            items: const [
                              DropdownMenuItem(value: 'cnpj', child: Text('CNPJ')),
                              DropdownMenuItem(value: 'cpf', child: Text('CPF')),
                              DropdownMenuItem(value: 'telefone', child: Text('Telefone')),
                              DropdownMenuItem(value: 'email', child: Text('E-mail')),
                              DropdownMenuItem(value: 'aleatoria', child: Text('Chave aleatória')),
                            ],
                            onChanged: (v) => setState(() => _pixTipo = v ?? 'aleatoria'),
                          ),
                          const SizedBox(height: 12),
                        ],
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
                        child: SwitchListTile(
                          value: _muralAprovacao,
                          onChanged: (v) => setState(() => _muralAprovacao = v),
                          title: const Text('Aprovar pedidos públicos antes de aparecerem no mural'),
                          subtitle: Text(_muralAprovacao
                              ? 'Ligado: a liderança aprova cada pedido público (recomendado, evita conteúdo impróprio '
                                  'ou dados de outras pessoas no site).'
                              : 'Desligado: o pedido público aparece no mural assim que é enviado.'),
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
