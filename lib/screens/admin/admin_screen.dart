import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';

import '../../services/auth.dart';
import '../../widgets/comum.dart';
import '../../widgets/verde.dart';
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

    Widget secao(String titulo, List<(IconData, String, String, VoidCallback)> itens) => itens.isEmpty
        ? const SizedBox.shrink()
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 20, 2, 12),
              child: Row(children: [
                Semantics(
                  header: true,
                  child: Text(titulo.toUpperCase(),
                      style: const TextStyle(
                          color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 1.1)),
                ),
                const SizedBox(width: 12),
                const Expanded(child: Divider(color: Colors.white38, height: 1)),
              ]),
            ),
            GridView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 148, mainAxisSpacing: 14, crossAxisSpacing: 14, childAspectRatio: 0.76),
              children: [for (final (icone, nome, ajuda, abrir) in itens) _Quadro(icone, nome, ajuda, abrir)],
            ),
          ]);

    return Scaffold(
      backgroundColor: Verde.maisEscuro,
      body: Column(children: [
        CustomPaint(
          painter: const ListasVerdes(),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 10, 8, 50),
              child: Row(children: [
                const BackButton(color: Colors.white),
                Container(
                  width: 46,
                  height: 46,
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
                  child: Image.asset('assets/logo_ad3.png', color: Verde.escuro, excludeFromSemantics: true),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Área da Liderança',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
                    Text('Conectado: ${Auth.nomeAtual ?? ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: 13)),
                  ]),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: Colors.white, minimumSize: const Size(48, 48)),
                  onPressed: () => _sair(perguntar: true),
                  icon: const Icon(Icons.logout, size: 20),
                  label: const Text('Sair'),
                ),
              ]),
            ),
          ),
        ),
        Expanded(
          child: Container(
            decoration: const BoxDecoration(
                gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Verde.escuro, Color(0xFF0C2E10)])),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 32),
              child: Centralizado(
                max: 960,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (agenda && horarios) const CartaoAgenda2027(),
                  if (nenhuma)
                    const Padding(
                      padding: EdgeInsets.fromLTRB(8, 24, 8, 8),
                      child: Text('Nenhuma aba liberada para você ainda. Fale com o administrador.',
                          textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 16)),
                    ),
                  secao('Programação', [
                    if (agenda) ...[
                      (Icons.calendar_month_outlined, 'Agenda e eventos', 'Novo evento, editar e excluir',
                          () => abrir(const AgendaScreen(gerenciar: true))),
                      (Icons.church_outlined, 'Eventos da semana', 'Conferir, ajustar e confirmar a programação da semana',
                          () => abrir(const CultosSemanaAdmin())),
                      (Icons.event_repeat, 'Agenda automática', 'Programações que se repetem: semanal, quinzenal, 1º domingo...',
                          () => abrir(const RecorrenciasAdmin())),
                    ],
                    if (horarios)
                      (Icons.access_time, 'Horários dos cultos', 'Quadro fixo de horários da semana',
                          () => abrir(const HorariosScreen(gerenciar: true))),
                    if (agenda)
                      (Icons.palette_outlined, 'Tipos e cores', 'Tipos de evento: culto geral, ceia, senhoras, jovens...',
                          () => abrir(const CategoriasAdmin())),
                  ]),
                  secao('Igreja', [
                    if (Auth.pode('pedidos'))
                      (Icons.front_hand_outlined, 'Pedidos de oração', 'Abertos e encerrados, contatos e mural',
                          () => abrir(const PedidosAdmin())),
                    if (Auth.pode('pix'))
                      (Icons.volunteer_activism_outlined, 'Ofertas (PIX)', 'Um PIX para cada grupo, com horário para abrir e fechar',
                          () => abrir(const PixAdmin())),
                    if (ministerios)
                      (Icons.groups_outlined, 'Ministérios e grupos', 'Crianças, jovens, obreiros, banda...',
                          () => abrir(const MinisteriosScreen(gerenciar: true))),
                    if (Auth.pode('fotos'))
                      (Icons.photo_library_outlined, 'Fotos', 'Colocar fotos da igreja e dos grupos',
                          () => abrir(const FotosScreen(gerenciar: true))),
                    if (Auth.pode('aniversarios'))
                      (Icons.cake_outlined, 'Aniversários', 'Nome, dia, mês e foto',
                          () => abrir(const AniversariantesScreen(gerenciar: true))),
                    if (igreja)
                      (Icons.info_outline, 'Dados da igreja', 'Endereço, contatos, redes sociais, dados legais e mural',
                          () => abrir(const ConfigAdmin())),
                  ]),
                  secao('Administração', [
                    (Icons.person_add_alt_1_outlined, 'Novos acessos', 'Novos administradores: só o administrador principal',
                        () => abrirNovosAdministradores(context)),
                    (Icons.privacy_tip_outlined, 'Privacidade e termos', 'O que o site informa às pessoas (LGPD)',
                        () => Navigator.pushNamed(context, '/privacidade')),
                  ]),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Quadrinho do painel, no mesmo estilo dos botões da tela inicial do site
class _Quadro extends StatelessWidget {
  final IconData icone;
  final String nome, ajuda;
  final VoidCallback aoTocar;
  const _Quadro(this.icone, this.nome, this.ajuda, this.aoTocar);

  @override
  Widget build(BuildContext context) => Tooltip(
        message: ajuda,
        excludeFromSemantics: true,
        child: Semantics(
          button: true,
          label: '$nome. $ajuda',
          excludeSemantics: true,
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: aoTocar,
            child: Column(children: [
              Expanded(
                child: AspectRatio(
                  aspectRatio: 1,
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.4)),
                    ),
                    child: LayoutBuilder(
                        builder: (_, c) => Icon(icone, color: Colors.white, size: c.maxWidth * 0.46)),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 34,
                child: Text(nome.toUpperCase(),
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: const TextStyle(
                        color: Colors.white, fontSize: 12, height: 1.2, fontWeight: FontWeight.w500)),
              ),
            ]),
          ),
        ),
      );
}
