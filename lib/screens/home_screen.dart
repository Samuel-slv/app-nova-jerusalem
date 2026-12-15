import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../config.dart';
import '../models.dart';
import '../services/auth.dart';
import '../services/db.dart';
import '../theme.dart';
import '../widgets/comum.dart';
import 'admin/admin_screen.dart';
import 'admin/login_screen.dart';
import 'agenda_screen.dart';
import 'biblia_screen.dart';
import 'contato_screen.dart';
import 'horarios_screen.dart';
import 'ministerios_screen.dart';
import 'ofertar_screen.dart';
import 'oracao_screen.dart';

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
  Evento? _proximo;
  Categoria? _proximoCat;

  @override
  void initState() {
    super.initState();
    _carregarProximo();
  }

  Future<void> _carregarProximo() async {
    try {
      final evs = await Db.eventos(desde: DateTime.now());
      if (evs.isEmpty) return;
      final cats = await Db.categorias();
      if (!mounted) return;
      setState(() {
        _proximo = evs.first;
        _proximoCat = catPorId(cats, evs.first.categoriaId);
      });
    } catch (_) {/* sem internet: só não mostra o card */}
  }

  void _abrir(Widget tela) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => tela)).then((_) => _carregarProximo());
  }

  void _areaLideranca() {
    _abrir(Auth.isAdmin.value ? const AdminScreen() : const LoginScreen());
  }

  void _instalar() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Instalar o app'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('iPhone', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          const Text('1. Abra este site no Safari\n'
              '2. Toque no botão Compartilhar (quadrado com seta)\n'
              '3. Toque em "Adicionar à Tela de Início"'),
          const SizedBox(height: 16),
          const Text('Android', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(Config.linkApk.isEmpty
              ? 'No Chrome, toque nos 3 pontinhos e em "Instalar app" ou "Adicionar à tela inicial".'
              : 'Baixe o aplicativo pelo botão abaixo e permita a instalação quando o celular pedir.'),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fechar')),
          if (Config.linkApk.isNotEmpty)
            FilledButton.icon(
              onPressed: () => abrirLink(ctx, Config.linkApk),
              icon: const Icon(Icons.android),
              label: const Text('Baixar para Android'),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final itens = <_Item>[
      _Item('Horário dos Cultos', Icons.access_time, () => _abrir(const HorariosScreen())),
      _Item('Agenda do Campo', Icons.calendar_month_outlined, () => _abrir(const AgendaScreen())),
      _Item('Pedidos de Oração', Icons.front_hand_outlined, () => _abrir(const OracaoScreen())),
      _Item('Bíblia', Icons.menu_book_outlined, () => _abrir(const BibliaScreen())),
      _Item('Ofertar', Icons.volunteer_activism_outlined, () => _abrir(const OfertarScreen())),
      _Item('Ministérios', Icons.groups_outlined, () => _abrir(const MinisteriosScreen())),
      _Item('Fale Conosco', Icons.mail_outline, () => _abrir(const ContatoScreen())),
      if (kIsWeb) _Item('Instalar App', Icons.install_mobile, _instalar),
    ];

    return Scaffold(
      backgroundColor: Cores.azulEscuro,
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
                  colors: [Cores.azul, Cores.azulEscuro],
                ),
              ),
            ),
          ),
        ),
        Positioned.fill(child: Container(color: Colors.black.withValues(alpha: 0.45))),
        SafeArea(
          child: Column(children: [
            _topo(),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                child: Centralizado(
                  max: 520,
                  child: Column(children: [
                    if (_proximo != null) _cardProximo(),
                    GridView.count(
                      crossAxisCount: 3,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 14,
                      crossAxisSpacing: 14,
                      childAspectRatio: 0.78,
                      children: [for (final i in itens) _Botao(item: i)],
                    ),
                    const SizedBox(height: 20),
                    Wrap(alignment: WrapAlignment.center, children: [
                      _LinkRodape('Privacidade', () => Navigator.pushNamed(context, '/privacidade')),
                      _LinkRodape('Termos de uso', () => Navigator.pushNamed(context, '/termos')),
                      _LinkRodape('Exclusão de dados', () => Navigator.pushNamed(context, '/exclusao-de-dados')),
                    ]),
                  ]),
                ),
              ),
            ),
          ]),
        ),
      ]),
    );
  }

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

  Widget _cardProximo() {
    final e = _proximo!;
    final cor = _proximoCat?.color ?? Cores.dourado;
    final data = DateFormat("EEE, d 'de' MMM", 'pt_BR').format(e.data);
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Material(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _abrir(const AgendaScreen()),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
            ),
            child: Row(children: [
              Container(width: 6, height: 44, decoration: BoxDecoration(color: cor, borderRadius: BorderRadius.circular(3))),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('PRÓXIMO EVENTO',
                      style: TextStyle(color: Cores.dourado, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1)),
                  const SizedBox(height: 2),
                  Text(e.titulo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600)),
                  Text('$data · ${e.horario}${e.local != null ? ' · ${e.local}' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white70, fontSize: 13)),
                ]),
              ),
              const Icon(Icons.chevron_right, color: Colors.white70),
            ]),
          ),
        ),
      ),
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

class _LinkRodape extends StatelessWidget {
  final String texto;
  final VoidCallback onTap;
  const _LinkRodape(this.texto, this.onTap);
  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: onTap,
        child: Text(texto,
            style: const TextStyle(color: Colors.white, fontSize: 13, decoration: TextDecoration.underline,
                decorationColor: Colors.white)),
      );
}
