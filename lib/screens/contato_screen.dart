import 'package:flutter/material.dart';

import '../config.dart';
import '../services/db.dart';
import '../theme.dart';
import '../widgets/comum.dart';

class ContatoScreen extends StatefulWidget {
  const ContatoScreen({super.key});
  @override
  State<ContatoScreen> createState() => _ContatoScreenState();
}

class _ContatoScreenState extends State<ContatoScreen> {
  late Future<Map<String, dynamic>> _futuro = Db.config();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Fale Conosco')),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _futuro,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Carregando();
          if (snap.hasError) {
            return ErroView(mensagem: '${snap.error}', onTentar: () => setState(() => _futuro = Db.config()));
          }
          final c = snap.data!;
          String? v(String k) {
            final s = (c[k] ?? '').toString().trim();
            return s.isEmpty ? null : s;
          }

          final endereco = v('endereco');
          final maps = v('maps_url') ??
              (endereco == null
                  ? null
                  : 'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(endereco)}');

          Widget item(IconData i, String titulo, String? valor, String? link, {Color? cor}) {
            if (valor == null) return const SizedBox.shrink();
            return Card(
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              color: Colors.white,
              surfaceTintColor: Colors.white,
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: (cor ?? Cores.azul).withValues(alpha: 0.12),
                  child: Icon(i, color: cor ?? Cores.azul),
                ),
                title: Text(titulo),
                subtitle: Text(valor),
                trailing: link == null ? null : const Icon(Icons.open_in_new, size: 18),
                onTap: link == null ? null : () => abrirLink(context, link),
              ),
            );
          }

          String? rede(String? valor, String base) {
            if (valor == null) return null;
            if (valor.startsWith('http')) return valor;
            return '$base${valor.replaceAll('@', '')}';
          }

          return Centralizado(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                Container(
                  padding: const EdgeInsets.all(24),
                  color: Cores.azul,
                  child: Column(children: [
                    Container(
                      width: 110,
                      height: 110,
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
                      child: Image.asset('assets/logo.png',
                          semanticLabel: 'Logo Nova Jerusalém, AD3 Assembleia de Deus',
                          errorBuilder: (_, __, ___) => const SizedBox()),
                    ),
                    const SizedBox(height: 8),
                    const Text(Config.nomeCampo,
                        style: TextStyle(color: Cores.dourado, fontWeight: FontWeight.bold, letterSpacing: 1)),
                    const Text(Config.nomeCongregacao,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600)),
                    if (v('sobre') != null) ...[
                      const SizedBox(height: 12),
                      Text(v('sobre')!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
                    ],
                  ]),
                ),
                const SizedBox(height: 8),
                item(Icons.place, 'Endereço', endereco, maps),
                item(Icons.chat, 'WhatsApp', v('whatsapp'),
                    v('whatsapp') == null ? null : linkWhatsapp(v('whatsapp')!), cor: const Color(0xFF25D366)),
                item(Icons.phone, 'Telefone', v('telefone'),
                    v('telefone') == null ? null : 'tel:${v('telefone')!.replaceAll(RegExp(r'[^0-9+]'), '')}'),
                item(Icons.email_outlined, 'E-mail', v('email'), v('email') == null ? null : 'mailto:${v('email')}'),
                item(Icons.camera_alt_outlined, 'Instagram', v('instagram'),
                    rede(v('instagram'), 'https://instagram.com/'), cor: const Color(0xFFC13584)),
                item(Icons.play_circle_outline, 'YouTube', v('youtube'),
                    rede(v('youtube'), 'https://youtube.com/@'), cor: Color(0xFFC62828)),
                item(Icons.facebook, 'Facebook', v('facebook'),
                    rede(v('facebook'), 'https://facebook.com/'), cor: const Color(0xFF1877F2)),
              ],
            ),
          );
        },
      ),
    );
  }
}
