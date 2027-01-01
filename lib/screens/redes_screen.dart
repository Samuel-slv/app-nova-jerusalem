import 'package:flutter/material.dart';

import '../config.dart';
import '../services/db.dart';
import '../theme.dart';
import '../widgets/comum.dart';

/// Monta o link a partir do que foi escrito no painel: "@usuario", "usuario" ou o link inteiro.
/// Só aceita endereço da própria rede; qualquer outra coisa devolve null e não aparece no site.
String? linkDaRede(String site, String valor) {
  final v = valor.trim();
  final u = Uri.tryParse(v.contains('://') ? v : 'https://$v');
  final host = u?.host.toLowerCase() ?? '';
  if (host == site || host.endsWith('.$site')) {
    return u!.path.length > 1 && u.userInfo.isEmpty ? u.replace(scheme: 'https').toString() : null;
  }
  final nome = v.startsWith('@') ? v.substring(1) : v;
  if (!RegExp(r'^[A-Za-z0-9._-]{1,100}$').hasMatch(nome)) return null;
  return site == 'youtube.com' ? 'https://www.youtube.com/@$nome' : 'https://www.$site/$nome';
}

/// "https://www.instagram.com/ad3.nova.jerusalem/" -> "@ad3.nova.jerusalem"
String nomeNaRede(String link) {
  final u = Uri.parse(link);
  final p = u.pathSegments.where((s) => s.isNotEmpty);
  if (p.length != 1 || u.hasQuery) return u.host.replaceFirst('www.', '');
  return p.first.startsWith('@') ? p.first : '@${p.first}';
}

/// Redes sociais: as da congregação vêm de Dados da igreja; as dos grupos ficam em Config.
class RedesScreen extends StatefulWidget {
  const RedesScreen({super.key});
  @override
  State<RedesScreen> createState() => _RedesScreenState();
}

class _RedesScreenState extends State<RedesScreen> {
  // sem internet ou com erro no banco, mostra os perfis padrão em vez de uma tela de erro
  late final Future<Map<String, dynamic>> _futuro = Db.config().catchError((_) => <String, dynamic>{});

  Widget _cartao(String titulo, String rede, String link, IconData icone, List<Color> cores) => Card(
        margin: const EdgeInsets.only(bottom: 12),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          leading: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: LinearGradient(begin: Alignment.bottomLeft, end: Alignment.topRight, colors: cores),
            ),
            child: Icon(icone, color: Colors.white, size: 28),
          ),
          title: Text(titulo, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          subtitle: Text('$rede · ${nomeNaRede(link)}'),
          trailing: const Icon(Icons.open_in_new, size: 20, color: Cores.principal),
          onTap: () => abrirLink(context, link),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Redes Sociais')),
        body: FutureBuilder<Map<String, dynamic>>(
          future: _futuro,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const Carregando();
            String? link(String campo, String site) =>
                linkDaRede(site, (snap.data?[campo] ?? '').toString());
            const insta = [Color(0xFFF58529), Color(0xFFDD2A7B), Color(0xFF8134AF)];
            final youtube = link('youtube', 'youtube.com');
            final facebook = link('facebook', 'facebook.com');
            return Centralizado(
              max: 560,
              child: ListView(padding: const EdgeInsets.all(20), children: [
                const Text('Acompanhe a congregação e os grupos',
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: Colors.black54)),
                const SizedBox(height: 18),
                _cartao('Congregação', 'Instagram', link('instagram', 'instagram.com') ?? Config.instagramPadrao,
                    Icons.camera_alt_outlined, insta),
                for (final (grupo, perfil) in Config.instagramDosGrupos)
                  _cartao(grupo, 'Instagram', perfil, Icons.camera_alt_outlined, insta),
                if (youtube != null)
                  _cartao('Congregação', 'YouTube', youtube, Icons.play_arrow_rounded,
                      const [Color(0xFFCC0000), Color(0xFFFF0000)]),
                if (facebook != null)
                  _cartao('Congregação', 'Facebook', facebook, Icons.facebook,
                      const [Color(0xFF0B5FCC), Color(0xFF1877F2)]),
              ]),
            );
          },
        ),
      );
}
