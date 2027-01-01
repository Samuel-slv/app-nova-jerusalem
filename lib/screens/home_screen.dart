import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../config.dart';
import '../services/auth.dart';
import '../services/pwa.dart';
import '../theme.dart';
import '../widgets/comum.dart';
import '../widgets/eventos_destaque.dart';
import 'admin/admin_screen.dart';
import 'admin/login_screen.dart';
import 'agenda_screen.dart';
import 'aniversariantes_screen.dart';
import 'biblia_screen.dart';
import 'fotos_screen.dart';
import 'harpa_screen.dart';
import 'localizacao_screen.dart';
import 'horarios_screen.dart';
import 'eventos_screen.dart';
import 'ministerios_screen.dart';
import 'ofertar_screen.dart';
import 'oracao_screen.dart';
import 'redes_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _Item {
  final String titulo;
  final IconData icone;
  final VoidCallback onTap;
  _Item(this.titulo, this.icone, this.onTap);
}

class _HomeScreenState extends State<HomeScreen> {
  bool _fecharFaixaInstalar = false;

  void _abrir(Widget tela) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => tela));
  }

  void _areaLideranca() {
    _abrir(Auth.isAdmin.value ? const AdminScreen() : const LoginScreen());
  }

  // ------------------------------------------------------------------ instalar (PWA)
  Future<void> _instalar() async {
    final info = pwaInfo();
    if (info == null) return;
    if (info.podePrompt) {
      final r = await pwaInstalar();
      if (!mounted) return;
      if (r == 'accepted') {
        mostrarMsg(context, 'Pronto! O ícone da Nova Jerusalém foi adicionado.');
        setState(() {});
        return;
      }
      if (r == 'dismissed') return;
    }
    if (!mounted) return;
    final String titulo;
    final List<String> passos;
    if (info.ios) {
      titulo = 'Instalar site no iPhone / iPad';
      passos = info.safari
          ? [
              'Toque no botão Compartilhar (o quadrado com a seta para cima), na barra do Safari.',
              'Role as opções e toque em "Adicionar à Tela de Início".',
              'Toque em "Adicionar". O ícone da Nova Jerusalém aparece na tela inicial.',
            ]
          : [
              'Abra este endereço no Safari (no iPhone, a instalação só funciona pelo Safari).',
              'Toque em Compartilhar e depois em "Adicionar à Tela de Início".',
            ];
    } else {
      titulo = 'Instalar site no Android';
      passos = [
        'No Chrome, toque no menu ⋮ (três pontinhos, no canto de cima).',
        'Toque em "Instalar app" ou "Adicionar à tela inicial".',
        'Confirme. O ícone da Nova Jerusalém aparece na tela inicial e abre o site direto.',
      ];
    }
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(titulo),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var i = 0; i < passos.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                CircleAvatar(
                  radius: 12,
                  backgroundColor: Cores.principal,
                  child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontSize: 12)),
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(passos[i])),
              ]),
            ),
        ]),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Entendi'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final itens = <_Item>[
      _Item('Horário dos Cultos', Icons.access_time, () => _abrir(const HorariosScreen())),
      _Item('Eventos', Icons.event_note_outlined, () => _abrir(const EventosScreen())),
      _Item('Agenda da Congregação', Icons.church_outlined,
          () => _abrir(const AgendaScreen(de: AgendaDe.congregacao))),
      _Item('Agenda do Campo', Icons.calendar_month_outlined, () => _abrir(const AgendaScreen(de: AgendaDe.campo))),
      _Item('Pedidos de Oração', Icons.front_hand_outlined, () => _abrir(const OracaoScreen())),
      _Item('Bíblia', Icons.menu_book_outlined, () => _abrir(const BibliaScreen())),
      _Item('Harpa Cristã', Icons.music_note_outlined, () => _abrir(const HarpaScreen())),
      _Item('Ofertar', Icons.volunteer_activism_outlined, () => _abrir(const OfertarScreen())),
      _Item('Ministérios', Icons.groups_outlined, () => _abrir(const MinisteriosScreen())),
      _Item('Fotos', Icons.photo_library_outlined, () => _abrir(const FotosScreen())),
      _Item('Aniversários', Icons.cake_outlined, () => _abrir(const AniversariantesScreen())),
      _Item('Localização', Icons.place_outlined, () => _abrir(const LocalizacaoScreen())),
      _Item('Redes Sociais', Icons.camera_alt_outlined, () => _abrir(const RedesScreen())),
      if (_podeInstalar)
        _Item('Instalar site', Icons.install_mobile, _instalar),
    ];

    return Scaffold(
      backgroundColor: Cores.principalEscuro,
      body: Stack(children: [
        // Fundo: coloque uma foto da igreja em assets/fundo.jpg (opcional)
        Positioned.fill(
          child: Image.asset(
            'assets/fundo.jpg',
            fit: BoxFit.cover,
            excludeFromSemantics: true,
            errorBuilder: (_, __, ___) => Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Cores.principal, Cores.principalEscuro],
                ),
              ),
            ),
          ),
        ),
        Positioned.fill(child: Container(color: Colors.black.withValues(alpha: 0.45))),
        SafeArea(
          child: Column(children: [
            _topo(),
            if (!_largo) _navCelular(),
            if (_podeInstalar && !_fecharFaixaInstalar) _faixaInstalar(),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                child: Centralizado(
                  max: 520,
                  child: Column(children: [
                    // Eventos em Destaque: esta semana + próximos (atualiza sozinho)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 18),
                      child: EventosDestaque(
                        escuro: true,
                        compacto: true,
                        onVerTodos: () => _abrir(const EventosScreen()),
                      ),
                    ),
                    GridView.count(
                      crossAxisCount: 3,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 14,
                      crossAxisSpacing: 14,
                      childAspectRatio: 0.78,
                      children: [for (final i in itens) _Botao(item: i)],
                    ),
                  ]),
                ),
              ),
            ),
          ]),
        ),
      ]),
    );
  }

  /// Celular ou tablet, no navegador e ainda sem o site instalado (no computador não aparece)
  bool get _podeInstalar {
    final info = kIsWeb ? pwaInfo() : null;
    return info != null && info.movel && !info.instalado;
  }

  Widget _faixaInstalar() => Material(
        color: Cores.dourado,
        child: InkWell(
          onTap: _instalar,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 4, 2),
            child: Row(children: [
              const Icon(Icons.install_mobile, color: Colors.black, size: 22),
              const SizedBox(width: 10),
              const Expanded(
                child: Text('Instalar site',
                    style: TextStyle(color: Colors.black, fontSize: 15, fontWeight: FontWeight.w700)),
              ),
              IconButton(
                tooltip: 'Fechar aviso de instalação',
                onPressed: () => setState(() => _fecharFaixaInstalar = true),
                icon: const Icon(Icons.close, color: Colors.black, size: 20),
              ),
            ]),
          ),
        ),
      );

  /// Computador: os links cabem na barra de cima. Celular: vão numa faixa logo abaixo.
  bool get _largo => MediaQuery.sizeOf(context).width >= 760;

  List<Widget> _links() => [
        for (final (nome, rota) in const [
          ('Privacidade', '/privacidade'),
          ('Termos de uso', '/termos'),
          ('Exclusão de dados', '/exclusao-de-dados'),
        ])
          _LinkTopo(nome, () => Navigator.pushNamed(context, rota)),
      ];

  Widget _navCelular() => Container(
        width: double.infinity,
        color: Cores.principal,
        // letras grandes ou tela pequena: encolhe para caber numa linha só
        child: FittedBox(fit: BoxFit.scaleDown, child: Row(children: _links())),
      );

  Widget _topo() {
    return Container(
      color: Colors.black.withValues(alpha: 0.85),
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
      child: Row(children: [
        Container(
          width: 50,
          height: 50,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
          child: Image.asset('assets/logo.png',
              semanticLabel: 'Logo Nova Jerusalém, AD3 Assembleia de Deus',
              errorBuilder: (_, __, ___) => const SizedBox()),
        ),
        const SizedBox(width: 10),
        const Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(Config.nomeCampo,
                style: TextStyle(color: Cores.dourado, fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 1)),
            Text(Config.nomeCongregacao,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600)),
          ]),
        ),
        if (_largo) ..._links(),
        if (kIsWeb)
          const IconButton(
            tooltip: 'Recarregar a página',
            onPressed: pwaRecarregar,
            icon: Icon(Icons.refresh, color: Colors.white, size: 28),
          ),
        ValueListenableBuilder<bool>(
          valueListenable: Auth.isAdmin,
          builder: (context, admin, _) => IconButton(
            tooltip: 'Área da liderança',
            onPressed: _areaLideranca,
            icon: Icon(admin ? Icons.admin_panel_settings : Icons.lock_outline,
                color: admin ? Cores.dourado : Colors.white, size: 28),
          ),
        ),
      ]),
    );
  }

}

class _Botao extends StatelessWidget {
  final _Item item;
  const _Botao({required this.item});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: item.titulo,
      excludeSemantics: true,
      child: InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: item.onTap,
      child: Column(children: [
        Expanded(
          child: AspectRatio(
            aspectRatio: 1,
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
              ),
              child: LayoutBuilder(
                builder: (context, c) => Icon(item.icone, color: Colors.white, size: c.maxWidth * 0.46),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 34,
          child: Text(
            item.titulo.toUpperCase(),
            textAlign: TextAlign.center,
            maxLines: 2,
            style: const TextStyle(color: Colors.white, fontSize: 12, height: 1.2, fontWeight: FontWeight.w500),
          ),
        ),
      ]),
      ),
    );
  }
}

class _LinkTopo extends StatelessWidget {
  final String texto;
  final VoidCallback onTap;
  const _LinkTopo(this.texto, this.onTap);
  @override
  Widget build(BuildContext context) => TextButton(
        style: TextButton.styleFrom(foregroundColor: Colors.white, minimumSize: const Size(48, 44)),
        onPressed: onTap,
        child: Text(texto, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      );
}
