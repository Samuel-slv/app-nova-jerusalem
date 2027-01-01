import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config.dart';
import '../services/db.dart';
import '../theme.dart';
import '../widgets/comum.dart';

/// Links que já abrem a rota (Google Maps, Waze). Com coordenadas no link do mapa, a rota vai até a porta;
/// sem elas, usa o endereço escrito.
(String, String) linksDeRota(String endereco, String maps) {
  final q = Uri.tryParse(maps)?.queryParameters['query'] ?? '';
  final ponto = RegExp(r'^-?\d{1,2}\.\d+,-?\d{1,3}\.\d+$').hasMatch(q);
  final destino = Uri.encodeComponent(ponto ? q : endereco);
  return (
    'https://www.google.com/maps/dir/?api=1&destination=$destino',
    'https://waze.com/ul?${ponto ? 'll' : 'q'}=$destino&navigate=yes',
  );
}

/// Como chegar: endereço cadastrado em Dados da igreja, com link para o Google Maps
class LocalizacaoScreen extends StatefulWidget {
  const LocalizacaoScreen({super.key});
  @override
  State<LocalizacaoScreen> createState() => _LocalizacaoScreenState();
}

class _LocalizacaoScreenState extends State<LocalizacaoScreen> {
  late Future<Map<String, dynamic>> _futuro = Db.config();

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Localização')),
        body: FutureBuilder<Map<String, dynamic>>(
          future: _futuro,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const Carregando();
            if (snap.hasError) {
              return ErroView(mensagem: '${snap.error}', onTentar: () => setState(() => _futuro = Db.config()));
            }
            String v(String k) => (snap.data![k] ?? '').toString().trim();
            final endereco = v('endereco').isEmpty ? Config.enderecoPadrao : v('endereco');
            final maps = Config.linkMapa(endereco, v('maps_url'));
            final (rotaGoogle, rotaWaze) = linksDeRota(endereco, maps);
            void copiar(String texto, String msg) {
              Clipboard.setData(ClipboardData(text: texto));
              mostrarMsg(context, msg);
            }

            return Centralizado(
              max: 480,
              child: ListView(padding: const EdgeInsets.all(20), children: [
                const Icon(Icons.place, size: 64, color: Cores.dourado),
                const SizedBox(height: 10),
                const Text(Config.nomeCongregacao,
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                SelectableText(endereco, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, height: 1.4)),
                const SizedBox(height: 22),
                FilledButton.icon(
                    onPressed: () => abrirLink(context, rotaGoogle),
                    icon: const Icon(Icons.directions),
                    label: const Text('Ir pelo Google Maps')),
                const SizedBox(height: 10),
                FilledButton.icon(
                    onPressed: () => abrirLink(context, rotaWaze),
                    icon: const Icon(Icons.navigation_outlined),
                    label: const Text('Ir pelo Waze')),
                const SizedBox(height: 18),
                OutlinedButton.icon(
                    onPressed: () => copiar(endereco, 'Endereço copiado!'),
                    icon: const Icon(Icons.copy, size: 18),
                    label: const Text('Copiar endereço')),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                    onPressed: () => copiar(maps, 'Localização copiada! Cole no WhatsApp.'),
                    icon: const Icon(Icons.share_location, size: 18),
                    label: const Text('Copiar localização (link do mapa)')),
              ]),
            );
          },
        ),
      );
}
