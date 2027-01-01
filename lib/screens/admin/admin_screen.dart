import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';

import '../../services/auth.dart';
import '../../theme.dart';
import '../../widgets/comum.dart';
import '../agenda_screen.dart';
import '../horarios_screen.dart';
import '../aniversariantes_screen.dart';
import '../fotos_screen.dart';
import '../ministerios_screen.dart';
import 'carregar_agenda.dart';
import 'categorias_admin.dart';
import 'config_admin.dart';
import 'cultos_semana_admin.dart';
import 'equipe_admin.dart';
import 'pedidos_admin.dart';
import 'pix_admin.dart';
import 'recorrencias_admin.dart';

/// Área da Liderança: o centro de gerenciamento do site.
/// Tudo o que é cadastrado aqui aparece sozinho na parte pública (membros só consultam).
/// Cada administrador vê só as abas que o principal liberou (o banco também bloqueia).
class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});
  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  @override
  void initState() {
    super.initState();
    Auth.atualizarPermissoes();
  }

  bool _saindo = false;

  /// Sai do painel, encerra o login e volta para a tela inicial do site
  Future<void> _sair({required bool perguntar}) async {
    if (_saindo) return;
    _saindo = true;
    if (perguntar && !await confirmar(context, 'Deseja sair do painel da liderança?', sim: 'Sair')) {
      _saindo = false;
      return;
    }
    await Auth.sair();
    if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
  }

  /// Voltar também sai: no celular pergunta antes (é fácil tocar sem querer); no computador sai direto.
  static bool get _celular =>
      defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (voltou, _) => voltou ? null : _sair(perguntar: _celular),
        child: ValueListenableBuilder(
            valueListenable: Auth.permissoes, builder: (context, _, __) => _painel(context)),
      );

  Widget _painel(BuildContext context) {
    final agenda = Auth.pode('agenda'), horarios = Auth.pode('horarios');
    final ministerios = Auth.pode('ministerios'), igreja = Auth.pode('igreja');
    final nenhuma = !const ['agenda', 'horarios', 'pix', 'ministerios', 'fotos', 'aniversarios', 'igreja', 'pedidos'].any(Auth.pode);
    void abrir(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));

    Widget item(IconData i, String t, String s, VoidCallback onTap, {Color? cor}) => Card(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          color: Colors.white,
          surfaceTintColor: Colors.white,
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: (cor ?? Cores.azul).withValues(alpha: 0.12),
              child: Icon(i, color: cor ?? Cores.azul),
            ),
            title: Text(t, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(s),
            trailing: const Icon(Icons.chevron_right),
            onTap: onTap,
          ),
        );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Área da Liderança'),
        actions: [
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: Colors.white, minimumSize: const Size(48, 48)),
            onPressed: () => _sair(perguntar: true),
            icon: const Icon(Icons.logout, size: 20),
            label: const Text('Sair'),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Centralizado(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            Container(
              margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Cores.azulEscuro, Cores.azul]),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(children: [
                const Icon(Icons.admin_panel_settings, color: Cores.dourado, size: 34),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Painel de gerenciamento',
                        style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
                    Text('Conectado como ${Auth.nomeAtual ?? ''}',
                        style: const TextStyle(color: Colors.white70, fontSize: 13)),
                  ]),
                ),
              ]),
            ),
            if (agenda && horarios) const CartaoAgenda2027(),
            if (nenhuma)
              const Vazio(texto: 'Nenhuma aba liberada para você ainda. Fale com o administrador.', icone: Icons.lock_outline),
            const Secao('Programação'),
            if (agenda) item(Icons.calendar_month, 'Agenda e eventos', 'Novo evento, editar e excluir — aparece na agenda e nos destaques',
                () => abrir(const AgendaScreen(gerenciar: true))),
            item(Icons.person_add_alt_1, 'Novos administradores', 'Só o administrador principal',
                () => abrirNovosAdministradores(context), cor: const Color(0xFF8A6A00)),
            if (agenda) item(Icons.church_outlined, 'Eventos da semana', 'Conferir, ajustar e confirmar a programação da semana',
                () => abrir(const CultosSemanaAdmin())),
            if (agenda) item(Icons.event_repeat, 'Programações recorrentes', 'Agenda automática: semanal, quinzenal, 1º domingo...',
                () => abrir(const RecorrenciasAdmin())),
            if (horarios) item(Icons.access_time, 'Horários dos cultos', 'Quadro fixo de horários da semana',
                () => abrir(const HorariosScreen(gerenciar: true))),
            if (agenda) item(Icons.palette_outlined, 'Tipos de evento e cores', 'Culto geral, ceia, senhoras, jovens...',
                () => abrir(const CategoriasAdmin())),
            if (Auth.pode('pix')) const Secao('Ofertas'),
            if (Auth.pode('pix')) item(Icons.qr_code_2, 'Ofertas (PIX)', 'Um PIX para cada grupo, com horário para abrir e fechar',
                () => abrir(const PixAdmin()), cor: const Color(0xFF15803D)),
            if (Auth.pode('pedidos')) const Secao('Cuidado pastoral'),
            if (Auth.pode('pedidos')) item(Icons.front_hand_outlined, 'Pedidos de oração', 'Abertos e encerrados, contatos e mural',
                () => abrir(const PedidosAdmin()), cor: const Color(0xFFC62828)),
            if (ministerios || igreja || Auth.pode('fotos') || Auth.pode('aniversarios')) const Secao('Igreja'),
            if (ministerios) item(Icons.groups_outlined, 'Ministérios e grupos', 'Crianças, jovens, obreiros, banda...',
                () => abrir(const MinisteriosScreen(gerenciar: true))),
            if (Auth.pode('fotos')) item(Icons.photo_library_outlined, 'Fotos', 'Colocar fotos da igreja e dos grupos',
                () => abrir(const FotosScreen(gerenciar: true))),
            if (Auth.pode('aniversarios')) item(Icons.cake_outlined, 'Aniversariantes', 'Nome, dia, mês e foto',
                () => abrir(const AniversariantesScreen(gerenciar: true))),
            if (igreja) item(Icons.info_outline, 'Dados da igreja', 'Endereço, contatos, redes sociais, dados legais e mural',
                () => abrir(const ConfigAdmin())),
            const Secao('Privacidade'),
            item(Icons.privacy_tip_outlined, 'Privacidade e termos', 'O que o site informa às pessoas (LGPD)',
                () => Navigator.pushNamed(context, '/privacidade'), cor: Colors.black54),
          ],
        ),
      ),
    );
  }
}
