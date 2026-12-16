import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../config.dart';
import '../services/ao_vivo.dart';
import '../services/db.dart';
import '../theme.dart';
import '../widgets/comum.dart';

/// Ofertar (público, somente leitura): QR Code, chave PIX com botão Copiar e orientação.
/// Tudo vem do cadastro feito pela liderança em Área da Liderança > Ofertas (PIX)
/// e se atualiza sozinho (tempo real). Nada de PIX fica fixo no código.
class OfertarScreen extends StatefulWidget {
  const OfertarScreen({super.key});
  @override
  State<OfertarScreen> createState() => _OfertarScreenState();
}

class _OfertarScreenState extends State<OfertarScreen> {
  late Future<Map<String, dynamic>> _futuro = Db.config();
  AoVivo? _aoVivo;

  static const _orientacaoPadrao =
      'Abra o aplicativo do seu banco, escolha a opção PIX e escaneie o QR Code. '
      'Se preferir, copie a chave PIX e cole na opção "Pix com chave". '
      'Antes de confirmar, confira se o nome do titular está correto.';

  @override
  void initState() {
    super.initState();
    _aoVivo = AoVivo(['configuracoes'], () {
      if (mounted) setState(() => _futuro = Db.config());
    });
  }

  @override
  void dispose() {
    _aoVivo?.parar();
    super.dispose();
  }

  void _copiar(String texto, String msg) {
    Clipboard.setData(ClipboardData(text: texto));
    mostrarMsg(context, msg);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ofertar')),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _futuro,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done && !snap.hasData) return const Carregando();
          if (snap.hasError) {
            return ErroView(mensagem: mensagemAmigavel(snap.error), onTentar: () => setState(() => _futuro = Db.config()));
          }
          final c = snap.data ?? const <String, dynamic>{};
          String v(String k) => (c[k] ?? '').toString().trim();
          final chave = v('pix_chave');
          final titular = v('pix_favorecido');
          final banco = v('pix_banco');
          final cidade = v('pix_cidade');
          // Só mostra imagem de QR Code enviada pelo app (Storage do próprio projeto, pasta pix/).
          // Qualquer outro endereço é ignorado e o QR Code é gerado a partir da chave.
          final qrUrl = qrDoProjeto(v('pix_qr_url')) ? v('pix_qr_url') : '';
          final mensagem = v('pix_mensagem').isEmpty ? _orientacaoPadrao : v('pix_mensagem');

          if (chave.isEmpty && qrUrl.isEmpty) {
            return const Vazio(
              texto: 'A igreja ainda não cadastrou os dados do PIX.',
              icone: Icons.qr_code_2,
            );
          }
          final copiaECola = chave.isEmpty
              ? null
              : gerarPixCopiaECola(
                  chave: chave,
                  tipo: v('pix_tipo').isEmpty ? 'aleatoria' : v('pix_tipo'),
                  nome: titular.isEmpty ? 'IGREJA' : titular,
                  cidade: cidade.isEmpty ? 'BRASIL' : cidade,
                );

          return Centralizado(
            max: 480,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const ExcludeSemantics(child: Icon(Icons.volunteer_activism, size: 44, color: Cores.dourado)),
                const SizedBox(height: 8),
                const Text(
                  '"Cada um contribua segundo propôs no seu coração; não com tristeza, ou por necessidade; '
                  'porque Deus ama ao que dá com alegria."',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontStyle: FontStyle.italic, fontSize: 15),
                ),
                const SizedBox(height: 4),
                const Text('2 Coríntios 9:7', textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)),
                const SizedBox(height: 20),
                Card(
                  color: Colors.white,
                  surfaceTintColor: Colors.white,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(children: [
                      const Text('Dízimos e Ofertas via PIX',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 16),
                      // QR Code: a imagem enviada pela liderança; sem imagem, gerado a partir da chave cadastrada
                      if (qrUrl.isNotEmpty)
                        Image.network(
                          qrUrl,
                          width: 240,
                          height: 240,
                          fit: BoxFit.contain,
                          semanticLabel:
                              'QR Code PIX da igreja. Se não puder escanear, use o botão Copiar chave PIX abaixo.',
                          errorBuilder: (_, __, ___) => copiaECola == null
                              ? const Text('Não foi possível carregar o QR Code.')
                              : QrImageView(data: copiaECola, size: 220, backgroundColor: Colors.white),
                        )
                      else if (copiaECola != null)
                        Semantics(
                          label: 'QR Code PIX da igreja. Se não puder escanear, use o botão Copiar chave PIX abaixo.',
                          image: true,
                          child: ExcludeSemantics(
                              child: QrImageView(data: copiaECola, size: 220, backgroundColor: Colors.white)),
                        ),
                      const SizedBox(height: 6),
                      const Text('Escaneie com o app do seu banco',
                          style: TextStyle(color: Colors.black54, fontSize: 12.5)),
                      if (chave.isNotEmpty) ...[
                        const Divider(height: 32),
                        const Text('Chave PIX', style: TextStyle(color: Colors.black54)),
                        const SizedBox(height: 2),
                        SelectableText(chave,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 10),
                        FilledButton.icon(
                          onPressed: () => _copiar(chave, 'Chave PIX copiada! Cole no app do seu banco.'),
                          icon: const Icon(Icons.copy),
                          label: const Text('Copiar chave PIX'),
                        ),
                        if (copiaECola != null)
                          TextButton.icon(
                            onPressed: () => _copiar(copiaECola, 'Código PIX Copia e Cola copiado!'),
                            icon: const Icon(Icons.content_paste, size: 18),
                            label: const Text('Copiar código PIX "Copia e Cola"'),
                          ),
                      ],
                      if (titular.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text('Titular: $titular', textAlign: TextAlign.center),
                      ],
                      if (banco.isNotEmpty) Text('Banco: $banco', textAlign: TextAlign.center),
                    ]),
                  ),
                ),
                const SizedBox(height: 14),
                // Orientação de como contribuir (cadastrada pela liderança ou padrão)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF4FB),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Cores.azul.withValues(alpha: 0.25)),
                  ),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Icon(Icons.info_outline, color: Cores.azul),
                    const SizedBox(width: 10),
                    Expanded(child: Text(mensagem, style: const TextStyle(fontSize: 14, height: 1.4))),
                  ]),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// A imagem do QR Code é do Storage do próprio projeto (pasta pix/, enviada pelo app)?
bool qrDoProjeto(String url) {
  final base = '${Config.supabaseUrl}/storage/v1/object/public/publico/pix/';
  if (!url.startsWith(base)) return false;
  return RegExp(r'^[0-9]+\.(png|jpg|jpeg|webp)$').hasMatch(url.substring(base.length));
}

// ---------------------------------------------------------------------------
// Gera o código "PIX Copia e Cola" (BR Code estático, sem valor definido)
// ---------------------------------------------------------------------------
/// tipo: cpf | cnpj | telefone | email | aleatoria
String normalizarChavePix(String chave, String tipo) {
  final k = chave.trim();
  final dig = k.replaceAll(RegExp(r'[^0-9]'), '');
  switch (tipo) {
    case 'cpf':
    case 'cnpj':
      return dig;
    case 'telefone':
      return dig.startsWith('55') && dig.length >= 12 ? '+$dig' : '+55$dig';
    case 'email':
      return k.toLowerCase();
    default:
      return k;
  }
}

String gerarPixCopiaECola(
    {required String chave, required String tipo, required String nome, required String cidade}) {
  String campo(String id, String valor) => '$id${valor.length.toString().padLeft(2, '0')}$valor';

  final k = normalizarChavePix(chave, tipo);
  final conta = campo('00', 'br.gov.bcb.pix') + campo('01', k);
  final semCrc = campo('00', '01') +
      campo('26', conta) +
      campo('52', '0000') +
      campo('53', '986') +
      campo('58', 'BR') +
      campo('59', _limpar(nome, 25)) +
      campo('60', _limpar(cidade, 15)) +
      campo('62', campo('05', '***')) +
      '6304';
  return semCrc + _crc16(semCrc);
}

String _limpar(String s, int max) {
  const de = 'ÁÀÂÃÄáàâãäÉÈÊËéèêëÍÌÎÏíìîïÓÒÔÕÖóòôõöÚÙÛÜúùûüÇçÑñ';
  const para = 'AAAAAaaaaaEEEEeeeeIIIIiiiiOOOOOoooooUUUUuuuuCcNn';
  final b = StringBuffer();
  for (final ch in s.split('')) {
    final i = de.indexOf(ch);
    b.write(i >= 0 ? para[i] : ch);
  }
  var r = b.toString().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9 ]'), '').trim();
  if (r.length > max) r = r.substring(0, max).trim();
  return r.isEmpty ? 'NA' : r;
}

String _crc16(String s) {
  var crc = 0xFFFF;
  for (final b in s.codeUnits) {
    crc ^= b << 8;
    for (var i = 0; i < 8; i++) {
      if ((crc & 0x8000) != 0) {
        crc = ((crc << 1) ^ 0x1021) & 0xFFFF;
      } else {
        crc = (crc << 1) & 0xFFFF;
      }
    }
  }
  return crc.toRadixString(16).toUpperCase().padLeft(4, '0');
}
