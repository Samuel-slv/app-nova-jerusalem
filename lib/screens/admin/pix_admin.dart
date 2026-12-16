import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../services/auth.dart';
import '../../services/db.dart';
import '../../theme.dart';
import '../../widgets/comum.dart';
import '../ofertar_screen.dart' show qrDoProjeto;

/// Ofertas (PIX) — tudo o que aparece na tela pública "Ofertar" vem daqui:
/// imagem do QR Code, chave PIX, titular, banco e mensagem de orientação.
/// Nada de PIX fica fixo no código do site.
/// Segurança: só o administrador principal altera o PIX (o banco bloqueia os demais, registra a
/// tentativa e avisa o principal). Tela desligada por enquanto (lib/recursos.dart → pixAtivo).
class PixAdmin extends StatefulWidget {
  const PixAdmin({super.key});
  @override
  State<PixAdmin> createState() => _PixAdminState();
}

class _PixAdminState extends State<PixAdmin> {
  final _chave = TextEditingController();
  final _titular = TextEditingController();
  final _banco = TextEditingController();
  final _cidade = TextEditingController();
  final _mensagem = TextEditingController();
  String _tipo = 'aleatoria';
  String? _qrUrl;
  String? _qrPath;
  bool _carregando = true;
  bool _salvando = false;
  bool _enviandoImagem = false;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    for (final c in [_chave, _titular, _banco, _cidade, _mensagem]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _carregar() async {
    try {
      final d = await Db.config();
      String v(String k) => (d[k] ?? '').toString();
      _chave.text = v('pix_chave');
      _titular.text = v('pix_favorecido');
      _banco.text = v('pix_banco');
      _cidade.text = v('pix_cidade');
      _mensagem.text = v('pix_mensagem');
      _tipo = (d['pix_tipo'] ?? 'aleatoria').toString();
      _qrUrl = d['pix_qr_url'] as String?;
      _qrPath = d['pix_qr_path'] as String?;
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

  static String? _vazio(String s) => s.trim().isEmpty ? null : s.trim();

  static const _soPrincipal = 'Só o administrador principal altera o PIX.';

  /// Antes de mexer no PIX: só o principal. Retorna false (e avisa) se não for.
  bool _podeAlterar() {
    if (Auth.isPrincipal.value) return true;
    mostrarMsg(context, _soPrincipal);
    return false;
  }

  /// Grava no banco; se o banco ignorou (não é o principal), avisa.
  Future<bool> _gravar(Map<String, dynamic> dados) async {
    final ok = await Db.salvarPix(dados);
    if (!ok && mounted) mostrarMsg(context, _soPrincipal);
    return ok;
  }

  Future<void> _salvar() async {
    if (!_podeAlterar()) return;
    setState(() => _salvando = true);
    try {
      final ok = await _gravar({
        'pix_chave': _vazio(_chave.text),
        'pix_tipo': _tipo,
        'pix_favorecido': _vazio(_titular.text),
        'pix_banco': _vazio(_banco.text),
        'pix_cidade': _vazio(_cidade.text),
        'pix_mensagem': _vazio(_mensagem.text),
      });
      if (ok && mounted) mostrarMsg(context, 'Dados do PIX salvos. Já estão no site.');
    } catch (e) {
      if (mounted) mostrarMsg(context, 'Não foi possível salvar. ${mensagemAmigavel(e, padrao: 'Tente de novo.')}');
    }
    if (mounted) setState(() => _salvando = false);
  }

  /// Enviar ou trocar a imagem do QR Code (PNG, JPG ou WEBP, até 2 MB)
  Future<void> _enviarQr() async {
    if (!_podeAlterar()) return;
    final r = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['png', 'jpg', 'jpeg', 'webp'],
      withData: true,
    );
    final arq = r?.files.single;
    if (arq == null || arq.bytes == null) return;
    if (arq.size > 2 * 1024 * 1024) {
      if (mounted) mostrarMsg(context, 'A imagem passa de 2 MB. Use uma imagem menor (um print do QR Code basta).');
      return;
    }
    setState(() => _enviandoImagem = true);
    try {
      final antigo = _qrPath;
      final (url, caminho) = await Db.enviarImagem('pix', arq.bytes!, arq.extension ?? 'png');
      if (await _gravar({'pix_qr_url': url, 'pix_qr_path': caminho})) {
        await Db.apagarArquivo(antigo); // remove a imagem anterior
        if (mounted) {
          setState(() {
            _qrUrl = url;
            _qrPath = caminho;
          });
          mostrarMsg(context, 'QR Code atualizado. Já aparece no site.');
        }
      } else {
        await Db.apagarArquivo(caminho);
      }
    } catch (e) {
      if (mounted) {
        mostrarMsg(context, 'Não foi possível enviar a imagem. ${mensagemAmigavel(e, padrao: 'Tente de novo.')}');
      }
    }
    if (mounted) setState(() => _enviandoImagem = false);
  }

  Future<void> _removerQr() async {
    if (!_podeAlterar()) return;
    if (!await confirmar(context, 'Remover a imagem do QR Code do site?', sim: 'Remover')) return;
    try {
      if (!await _gravar({'pix_qr_url': null, 'pix_qr_path': null})) return;
      await Db.apagarArquivo(_qrPath);
      if (!mounted) return;
      setState(() {
        _qrUrl = null;
        _qrPath = null;
      });
      mostrarMsg(context, 'Imagem removida.');
    } catch (e) {
      if (mounted) mostrarMsg(context, mensagemAmigavel(e));
    }
  }

  Future<void> _removerTudo() async {
    if (!_podeAlterar()) return;
    if (!await confirmar(
        context, 'Remover TODOS os dados do PIX (QR Code, chave, titular, banco e mensagem)? A tela Ofertar ficará sem PIX.',
        sim: 'Remover tudo')) {
      return;
    }
    try {
      final ok = await _gravar({
        'pix_chave': null,
        'pix_favorecido': null,
        'pix_banco': null,
        'pix_cidade': null,
        'pix_mensagem': null,
        'pix_qr_url': null,
        'pix_qr_path': null,
      });
      if (!ok) return;
      await Db.apagarArquivo(_qrPath);
      if (!mounted) return;
      for (final c in [_chave, _titular, _banco, _cidade, _mensagem]) {
        c.clear();
      }
      setState(() {
        _qrUrl = null;
        _qrPath = null;
      });
      mostrarMsg(context, 'Dados do PIX removidos.');
    } catch (e) {
      if (mounted) mostrarMsg(context, mensagemAmigavel(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ofertas (PIX)')),
      body: _carregando
          ? const Carregando()
          : _erro != null
              ? ErroView(mensagem: _erro!, onTentar: _carregar)
              : Centralizado(
                  max: 600,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                    children: [
                      // ---- QR Code
                      const Secao('QR Code PIX'),
                      Card(
                        color: Colors.white,
                        surfaceTintColor: Colors.white,
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(children: [
                            if (_qrUrl != null && qrDoProjeto(_qrUrl!))
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.network(
                                  _qrUrl!,
                                  width: 220,
                                  height: 220,
                                  fit: BoxFit.contain,
                                  semanticLabel: 'QR Code PIX cadastrado',
                                  errorBuilder: (_, __, ___) =>
                                      const Text('Não foi possível mostrar a imagem.', textAlign: TextAlign.center),
                                ),
                              )
                            else
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 16),
                                child: Text(
                                  'Nenhuma imagem enviada. Sem imagem, o site gera um QR Code automático a partir da chave abaixo.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: Colors.black54),
                                ),
                              ),
                            const SizedBox(height: 12),
                            Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
                              FilledButton.icon(
                                onPressed: _enviandoImagem ? null : _enviarQr,
                                icon: _enviandoImagem
                                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                                    : const Icon(Icons.upload),
                                label: Text(_qrUrl == null ? 'Enviar imagem do QR Code' : 'Trocar imagem'),
                              ),
                              if (_qrUrl != null)
                                OutlinedButton.icon(
                                  onPressed: _removerQr,
                                  icon: const Icon(Icons.delete_outline, color: Color(0xFFC62828)),
                                  label: const Text('Remover imagem', style: TextStyle(color: Color(0xFFC62828))),
                                ),
                            ]),
                            const SizedBox(height: 8),
                            const Text('PNG, JPG ou WEBP, até 2 MB. Dica: no app do banco, gere o QR Code de recebimento e salve a imagem.',
                                textAlign: TextAlign.center, style: TextStyle(color: Colors.black54, fontSize: 12.5)),
                          ]),
                        ),
                      ),
                      // ---- Chave e titular
                      const Secao('Chave PIX'),
                      DropdownButtonFormField<String>(
                        value: _tipo,
                        decoration: const InputDecoration(labelText: 'Tipo da chave'),
                        items: const [
                          DropdownMenuItem(value: 'cnpj', child: Text('CNPJ')),
                          DropdownMenuItem(value: 'cpf', child: Text('CPF')),
                          DropdownMenuItem(value: 'telefone', child: Text('Telefone')),
                          DropdownMenuItem(value: 'email', child: Text('E-mail')),
                          DropdownMenuItem(value: 'aleatoria', child: Text('Chave aleatória')),
                        ],
                        onChanged: (v) => setState(() => _tipo = v ?? 'aleatoria'),
                      ),
                      const SizedBox(height: 12),
                      TextField(controller: _chave, decoration: const InputDecoration(labelText: 'Chave PIX (os membros poderão copiar)')),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _titular,
                        decoration: const InputDecoration(labelText: 'Nome do titular (como aparece no banco)'),
                      ),
                      const SizedBox(height: 12),
                      TextField(controller: _banco, decoration: const InputDecoration(labelText: 'Banco (opcional)')),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _cidade,
                        decoration: const InputDecoration(
                          labelText: 'Cidade da conta (opcional)',
                          helperText: 'Usada só no QR Code automático, quando não houver imagem.',
                        ),
                      ),
                      // ---- Mensagem
                      const Secao('Mensagem de orientação'),
                      TextField(
                        controller: _mensagem,
                        maxLines: 4,
                        decoration: const InputDecoration(
                          hintText: 'Se ficar vazio, o site mostra uma orientação padrão sobre como contribuir.',
                        ),
                      ),
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        onPressed: _salvando ? null : _salvar,
                        icon: const Icon(Icons.save),
                        label: const Text('Salvar dados do PIX'),
                      ),
                      const SizedBox(height: 24),
                      Center(
                        child: TextButton.icon(
                          onPressed: _removerTudo,
                          icon: const Icon(Icons.delete_forever_outlined, color: Color(0xFFC62828)),
                          label: const Text('Remover todos os dados do PIX', style: TextStyle(color: Color(0xFFC62828))),
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text('As alterações aparecem na tela Ofertar do site na hora.',
                          textAlign: TextAlign.center, style: TextStyle(color: Cores.azul, fontSize: 13)),
                    ],
                  ),
                ),
    );
  }
}
