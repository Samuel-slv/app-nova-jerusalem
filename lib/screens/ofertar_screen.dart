import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../services/db.dart';
import '../theme.dart';
import '../widgets/comum.dart';

class OfertarScreen extends StatefulWidget {
  const OfertarScreen({super.key});
  @override
  State<OfertarScreen> createState() => _OfertarScreenState();
}

class _OfertarScreenState extends State<OfertarScreen> {
  late Future<Map<String, dynamic>> _futuro = Db.config();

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
          if (snap.connectionState != ConnectionState.done) return const Carregando();
          if (snap.hasError) {
            return ErroView(mensagem: '${snap.error}', onTentar: () => setState(() => _futuro = Db.config()));
          }
          final c = snap.data!;
          final chave = (c['pix_chave'] ?? '').toString().trim();
          final favorecido = (c['pix_favorecido'] ?? '').toString().trim();
          final cidade = (c['pix_cidade'] ?? '').toString().trim();
          final banco = (c['pix_banco'] ?? '').toString().trim();

          if (chave.isEmpty) {
            return const Vazio(
              texto: 'A chave PIX da igreja ainda não foi cadastrada.\n(Área da liderança > Dados da igreja e PIX)',
              icone: Icons.pix,
            );
          }
          final tipo = (c['pix_tipo'] ?? 'aleatoria').toString();
          final payload = gerarPixCopiaECola(
            chave: chave,
            tipo: tipo,
            nome: favorecido.isEmpty ? 'IGREJA' : favorecido,
            cidade: cidade.isEmpty ? 'BRASIL' : cidade,
          );

          return Centralizado(
            max: 480,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const ExcludeSemantics(child: Icon(Icons.volunteer_activism, size: 48, color: Cores.dourado)),
                const SizedBox(height: 10),
                const Text(
                  '"Cada um contribua segundo propôs no seu coração; não com tristeza, ou por necessidade; '
                  'porque Deus ama ao que dá com alegria."',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontStyle: FontStyle.italic, fontSize: 15),
                ),
                const SizedBox(height: 4),
                const Text('2 Coríntios 9:7',
                    textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)),
                const SizedBox(height: 24),
                Card(
                  color: Colors.white,
                  surfaceTintColor: Colors.white,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(children: [
                      const Text('Dízimos e Ofertas via PIX',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 16),
                      Semantics(
                        label: 'QR Code do PIX da igreja. Use o botão Copiar PIX Copia e Cola abaixo se não puder ler o código.',
                        image: true,
                        child: ExcludeSemantics(
                            child: QrImageView(data: payload, size: 220, backgroundColor: Colors.white)),
                      ),
                      const SizedBox(height: 6),
                      const Text('Aponte a câmera do app do seu banco',
                          style: TextStyle(color: Colors.black54, fontSize: 12)),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: () => _copiar(payload, 'PIX Copia e Cola copiado! Cole no app do seu banco.'),
                        icon: const Icon(Icons.copy),
                        label: const Text('Copiar PIX Copia e Cola'),
                      ),
                      const Divider(height: 32),
                      const Text('Chave PIX', style: TextStyle(color: Colors.black54)),
                      SelectableText(chave,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                      TextButton.icon(
                        onPressed: () => _copiar(chave, 'Chave PIX copiada!'),
                        icon: const Icon(Icons.copy, size: 18),
                        label: const Text('Copiar só a chave'),
                      ),
                      if (favorecido.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text('Favorecido: $favorecido', textAlign: TextAlign.center),
                      ],
                      if (banco.isNotEmpty) Text('Banco: $banco', textAlign: TextAlign.center),
                    ]),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Confira o nome do favorecido no app do banco antes de confirmar.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.black54, fontSize: 12),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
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
