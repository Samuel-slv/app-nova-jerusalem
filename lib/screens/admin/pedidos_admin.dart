import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../config.dart';
import '../../models.dart';
import '../../services/ao_vivo.dart';
import '../../services/auth.dart';
import '../../services/db.dart';
import '../../theme.dart';
import '../../widgets/comum.dart';

/// Pedidos de oração para o pastor e a liderança (somente lista de acesso).
///  - Abas: Abertos / Encerrados (encerrados com filtro: atendidas / não atendidas)
///  - O pedido fica em aberto até alguém da liderança encerrar
///  - Encerrar: "Oração atendida" ou "Oração não atendida"
///  - O telefone fica escondido até tocar em "Mostrar contato" (cada consulta fica registrada)
///  - Quem encerrou e quando são gravados pelo servidor (conta logada)
///  - A lista se atualiza sozinha quando chega um pedido novo (tempo real)
class PedidosAdmin extends StatefulWidget {
  const PedidosAdmin({super.key});
  @override
  State<PedidosAdmin> createState() => _PedidosAdminState();
}

class _PedidosAdminState extends State<PedidosAdmin> {
  static String _ultimoQuem = '';
  List<PedidoOracao>? _pedidos;
  // Dados extras por pedido (código, anônimo, quer contato, tem telefone)
  Map<int, ({PedidoOracao pedido, String codigo, bool anonimo, bool querContato, bool temTelefone})> _extras = {};
  // Telefones já abertos nesta tela (cada abertura é registrada no banco)
  final Map<int, String?> _contatos = {};
  String? _erro;
  String _filtroEncerrados = 'todos'; // todos | atendido | nao_atendido
  AoVivo? _aoVivo;

  @override
  void initState() {
    super.initState();
    if (_ultimoQuem.isEmpty) _ultimoQuem = (Auth.emailAtual ?? '').split('@').first;
    // Prazo de guarda (também roda todo dia no banco): encerrados há mais de 12 meses são apagados;
    // abertos há mais de 6 meses são encerrados e têm o telefone apagado.
    Db.limparPedidosAntigos().catchError((_) => 0).whenComplete(_carregar);
    _aoVivo = AoVivo(['pedidos_oracao'], _carregar);
  }

  @override
  void dispose() {
    _aoVivo?.parar();
    super.dispose();
  }

  Future<void> _carregar() async {
    try {
      final l = await Db.pedidosLideranca();
      if (mounted) {
        setState(() {
          _pedidos = l.map((e) => e.pedido).toList();
          _extras = {for (final e in l) e.pedido.id: e};
          _erro = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _erro = Db.mensagemPedido(e, padrao: 'Verifique a internet e tente de novo.'));
    }
  }

  bool _temTelefone(PedidoOracao p) => _extras[p.id]?.temTelefone ?? false;

  /// Busca o telefone no banco (fica registrado quem viu e quando).
  Future<String?> _abrirContato(PedidoOracao p) async {
    if (_contatos.containsKey(p.id)) return _contatos[p.id];
    try {
      final t = await Db.abrirContato(p.id);
      if (mounted) setState(() => _contatos[p.id] = t);
      return t;
    } catch (e) {
      if (mounted) mostrarMsg(context, Db.mensagemPedido(e, padrao: 'Não foi possível abrir o contato. Tente de novo.'));
      return null;
    }
  }

  String _msgWhatsapp(PedidoOracao p, String quem) =>
      'Olá, ${p.primeiroNome}! A paz do Senhor. Aqui é $quem, da ${Config.nomeCongregacao}. '
      'Recebemos o seu pedido de oração e estamos orando com você. Como você está?';

  // ------------------------------------------------------------------ encerrar
  Future<void> _encerrar(PedidoOracao p) async {
    final quem = TextEditingController(text: _ultimoQuem);
    final obs = TextEditingController();
    bool? atendida;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Encerrar pedido'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Pedido de ${p.nome ?? 'Anônimo'}', style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 12),
                _OpcaoEncerrar(
                  selecionada: atendida == true,
                  icone: Icons.celebration_outlined,
                  cor: const Color(0xFF15803D),
                  titulo: 'Oração atendida',
                  texto: 'A pessoa informou que o pedido foi atendido.',
                  onTap: () => setD(() => atendida = true),
                ),
                const SizedBox(height: 8),
                _OpcaoEncerrar(
                  selecionada: atendida == false,
                  icone: Icons.inventory_2_outlined,
                  cor: Colors.black54,
                  titulo: 'Oração não atendida',
                  texto: 'Encerrar sem essa confirmação.',
                  onTap: () => setD(() => atendida = false),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: quem,
                  decoration: const InputDecoration(
                    labelText: 'Seu nome na mensagem de WhatsApp (opcional)',
                    hintText: 'Ex.: Pr. João',
                    helperText: 'Quem encerrou fica registrado automaticamente pela sua conta.',
                    helperMaxLines: 2,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: obs,
                  maxLines: 3,
                  maxLength: 1000,
                  decoration: const InputDecoration(labelText: 'Observação (opcional)', hintText: 'Ex.: Cirurgia correu bem'),
                ),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            FilledButton(
              onPressed: atendida == null ? null : () => Navigator.pop(ctx, true),
              child: const Text('Encerrar'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || atendida == null) return;
    final nomeQuem = quem.text.trim().isEmpty ? 'Liderança' : quem.text.trim();
    _ultimoQuem = nomeQuem;
    try {
      await Db.encerrarPedido(p.id, atendida: atendida!, observacao: obs.text);
      await _carregar();
      if (mounted) _mostrarContato(p, nomeQuem, atendida!);
    } catch (e) {
      if (mounted) mostrarMsg(context, Db.mensagemPedido(e, padrao: 'Não foi possível encerrar. Tente de novo.'));
    }
  }

  void _mostrarContato(PedidoOracao p, String quem, bool atendida) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final aberto = _contatos.containsKey(p.id);
          final tel = _contatos[p.id];
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(atendida ? Icons.celebration : Icons.check_circle, color: const Color(0xFF15803D)),
                  const SizedBox(width: 8),
                  Text(atendida ? 'Encerrado: oração atendida' : 'Encerrado: oração não atendida',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                ]),
                const SizedBox(height: 12),
                if (!_temTelefone(p))
                  const Text('A pessoa não deixou telefone (não pediu contato).', style: TextStyle(fontSize: 15))
                else if (!aberto)
                  OutlinedButton.icon(
                    onPressed: () async {
                      await _abrirContato(p);
                      if (ctx.mounted) setS(() {});
                    },
                    icon: const Icon(Icons.visibility_outlined),
                    label: Text('Mostrar contato de ${p.nome ?? 'a pessoa'}'),
                  )
                else ...[
                  Text('Contato de ${p.nome ?? 'a pessoa'}:', style: const TextStyle(fontSize: 15)),
                  const SizedBox(height: 4),
                  SelectableText(tel ?? 'sem telefone',
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 16),
                  if (tel != null) _botoesContato(ctx, p, tel, quem),
                ],
              ]),
            ),
          );
        },
      ),
    );
  }

  Widget _botoesContato(BuildContext ctx, PedidoOracao p, String telefone, String quem) =>
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1B7F3B)),
          onPressed: () => abrirLink(ctx, linkWhatsapp(telefone, texto: _msgWhatsapp(p, quem))),
          icon: const Icon(Icons.chat),
          label: const Text('WhatsApp'),
        ),
        OutlinedButton.icon(
          onPressed: () => abrirLink(ctx, 'tel:${telefone.replaceAll(RegExp(r'[^0-9+]'), '')}'),
          icon: const Icon(Icons.phone),
          label: const Text('Ligar'),
        ),
      ]);

  // ------------------------------------------------------------------ outras ações
  Future<void> _acao(PedidoOracao p, String acao) async {
    try {
      switch (acao) {
        case 'reabrir':
          await Db.reabrir(p.id);
        case 'aprovar':
          await Db.aprovarNoMural(p.id, true);
        case 'desaprovar':
          await Db.aprovarNoMural(p.id, false);
        case 'privado':
          if (!await confirmar(context,
              'Tornar privado? O pedido sai do mural e não poderá voltar a ser público (a escolha de publicar é da pessoa).',
              sim: 'Tornar privado')) {
            return;
          }
          await Db.tornarPrivado(p.id);
        case 'apagar':
          if (!await confirmar(context, 'Apagar definitivamente o pedido de ${p.nome ?? 'Anônimo'}?')) return;
          await Db.apagar('pedidos_oracao', p.id);
      }
      _carregar();
    } catch (e) {
      if (mounted) mostrarMsg(context, Db.mensagemPedido(e, padrao: 'Não foi possível concluir. Tente de novo.'));
    }
  }

  // ------------------------------------------------------------------ tela
  @override
  Widget build(BuildContext context) {
    final abertos = _pedidos?.where((p) => p.aberto).length ?? 0;
    final encerrados = _pedidos?.where((p) => p.encerrado).length ?? 0;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Pedidos de Oração'),
          actions: [IconButton(tooltip: 'Atualizar', onPressed: _carregar, icon: const Icon(Icons.refresh))],
          bottom: TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Cores.dourado,
            tabs: [Tab(text: 'Abertos ($abertos)'), Tab(text: 'Encerrados ($encerrados)')],
          ),
        ),
        body: TabBarView(children: [_lista(abertos: true), _lista(abertos: false)]),
      ),
    );
  }

  Widget _lista({required bool abertos}) {
    if (_erro != null) return ErroView(mensagem: _erro!, onTentar: _carregar);
    if (_pedidos == null) return const Carregando();
    var l = _pedidos!.where((p) => abertos ? p.aberto : p.encerrado).toList();
    if (!abertos && _filtroEncerrados != 'todos') l = l.where((p) => p.status == _filtroEncerrados).toList();
    if (abertos) {
      l.sort((a, b) {
        if (a.urgente != b.urgente) return a.urgente ? -1 : 1;
        return b.criadoEm.compareTo(a.criadoEm);
      });
    } else {
      l.sort((a, b) => (b.atendidoEm ?? b.criadoEm).compareTo(a.atendidoEm ?? a.criadoEm));
    }
    return RefreshIndicator(
      onRefresh: _carregar,
      child: Centralizado(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            if (!abertos)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                child: Wrap(spacing: 8, children: [
                  for (final f in const [
                    ['todos', 'Todos'],
                    ['atendido', 'Atendidas'],
                    ['nao_atendido', 'Não atendidas'],
                  ])
                    ChoiceChip(
                      label: Text(f[1]),
                      selected: _filtroEncerrados == f[0],
                      onSelected: (_) => setState(() => _filtroEncerrados = f[0]),
                    ),
                ]),
              ),
            if (l.isEmpty)
              Vazio(texto: abertos ? 'Nenhum pedido em aberto. Glória a Deus!' : 'Nenhum pedido encerrado.'),
            for (final p in l) _card(p),
          ],
        ),
      ),
    );
  }

  Widget _card(PedidoOracao p) {
    Widget selo(String t, Color c) => Container(
          margin: const EdgeInsets.only(right: 6, top: 4),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
          child: Text(t, style: TextStyle(color: c, fontSize: 11, fontWeight: FontWeight.w700)),
        );
    final urgenteAberto = p.urgente && p.aberto;
    final extra = _extras[p.id];
    final temTelefone = extra?.temTelefone ?? false;
    final aberto = _contatos.containsKey(p.id);
    final telefone = _contatos[p.id];
    final tel = telefone ?? '';

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      color: urgenteAberto ? const Color(0xFFFFF1F0) : Colors.white,
      surfaceTintColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: urgenteAberto ? const BorderSide(color: Color(0xFFC62828), width: 1.5) : BorderSide.none,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 4, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.nome ?? 'Anônimo', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                Text('Enviado em ${DateFormat("dd/MM/yyyy 'às' HH:mm").format(p.criadoEm)}',
                    style: const TextStyle(color: Colors.black54, fontSize: 12)),
                Wrap(children: [
                  if (urgenteAberto) selo('URGENTE', const Color(0xFFC62828)),
                  if (p.atendido) selo('ORAÇÃO ATENDIDA', const Color(0xFF15803D)),
                  if (p.naoAtendido) selo('ORAÇÃO NÃO ATENDIDA', Colors.black87),
                  selo(p.publico ? 'PÚBLICO' : 'PRIVADO', p.publico ? const Color(0xFF1D4ED8) : Colors.black87),
                  if (p.publico && !p.aprovadoMural) selo('AGUARDANDO APROVAÇÃO', const Color(0xFFB45309)),
                  if (p.publico && p.aprovadoMural) selo('NO MURAL', const Color(0xFF15803D)),
                  if (p.motivo != null) selo(p.motivo!.toUpperCase(), Cores.azul),
                  if (p.publico && (extra?.anonimo ?? false)) selo('ANÔNIMO NO MURAL', Colors.black54),
                  if (extra != null && !extra.querContato) selo('NÃO PEDIU CONTATO', Colors.black54),
                  if (p.publico && p.orando > 0) selo('${p.orando} ORARAM', const Color(0xFF15803D)),
                ]),
                if (extra != null && extra.codigo.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: SelectableText('Código do pedido: ${extra.codigo}',
                        style: const TextStyle(color: Colors.black54, fontSize: 12)),
                  ),
              ]),
            ),
            PopupMenuButton<String>(
              tooltip: 'Mais opções',
              onSelected: (a) => _acao(p, a),
              itemBuilder: (_) => [
                if (p.encerrado) const PopupMenuItem(value: 'reabrir', child: Text('Reabrir pedido')),
                if (p.publico && !p.aprovadoMural)
                  const PopupMenuItem(value: 'aprovar', child: Text('Aprovar para o mural')),
                if (p.publico && p.aprovadoMural)
                  const PopupMenuItem(value: 'desaprovar', child: Text('Tirar do mural')),
                if (p.publico) const PopupMenuItem(value: 'privado', child: Text('Tornar privado')),
                const PopupMenuItem(value: 'apagar', child: Text('Apagar', style: TextStyle(color: Color(0xFFC62828)))),
              ],
            ),
          ]),
          if (p.porQuem != null) ...[
            const SizedBox(height: 8),
            Text('Orar por: ${p.porQuem}', style: const TextStyle(fontStyle: FontStyle.italic)),
          ],
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Text(p.pedido, style: const TextStyle(fontSize: 15)),
          ),
          const SizedBox(height: 8),
          // Contato escondido até tocar em "Mostrar contato" (cada consulta fica registrada) — nunca aparece ao público
          Row(children: [
            const Icon(Icons.phone, size: 16, color: Colors.black54),
            const SizedBox(width: 6),
            if (!temTelefone)
              const Expanded(child: Text('sem telefone (não pediu contato)', style: TextStyle(color: Colors.black54)))
            else if (!aberto)
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => _abrirContato(p),
                    child: const Text('Mostrar contato'),
                  ),
                ),
              )
            else ...[
              Expanded(
                  child: SelectableText(telefone ?? 'sem telefone', style: const TextStyle(fontWeight: FontWeight.w600))),
              if (telefone != null) ...[
                IconButton(
                  tooltip: 'WhatsApp',
                  icon: const Icon(Icons.chat, color: Color(0xFF1B7F3B)),
                  onPressed: () => abrirLink(context, linkWhatsapp(tel, texto: _msgWhatsapp(p, _ultimoQuem))),
                ),
                IconButton(
                  tooltip: 'Ligar',
                  icon: const Icon(Icons.call, color: Cores.azul),
                  onPressed: () => abrirLink(context, 'tel:${tel.replaceAll(RegExp(r'[^0-9+]'), '')}'),
                ),
              ],
            ],
          ]),
          if (p.encerrado)
            Container(
              margin: const EdgeInsets.only(top: 4, right: 12),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: p.atendido ? const Color(0xFFE8F5E9) : const Color(0xFFF1F3F5),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '${p.statusTexto} · encerrado por ${p.atendidoPor ?? '-'}'
                '${p.atendidoEm != null ? ' em ${DateFormat('dd/MM/yyyy').format(p.atendidoEm!)}' : ''}'
                '${p.observacao != null ? '\n${p.observacao}' : ''}',
                style: TextStyle(color: p.atendido ? const Color(0xFF1B5E20) : Colors.black87),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(right: 8, top: 4),
              child: Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: [
                if (p.publico && !p.aprovadoMural)
                  OutlinedButton.icon(
                    onPressed: () => _acao(p, 'aprovar'),
                    icon: const Icon(Icons.public),
                    label: const Text('Aprovar para o mural'),
                  ),
                FilledButton.icon(
                  onPressed: () => _encerrar(p),
                  icon: const Icon(Icons.task_alt),
                  label: const Text('Encerrar pedido'),
                ),
              ]),
            ),
        ]),
      ),
    );
  }
}

class _OpcaoEncerrar extends StatelessWidget {
  final bool selecionada;
  final IconData icone;
  final Color cor;
  final String titulo;
  final String texto;
  final VoidCallback onTap;
  const _OpcaoEncerrar({
    required this.selecionada,
    required this.icone,
    required this.cor,
    required this.titulo,
    required this.texto,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selecionada,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: selecionada ? cor.withValues(alpha: 0.08) : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: selecionada ? cor : Colors.black26, width: selecionada ? 2 : 1),
          ),
          child: Row(children: [
            Icon(icone, color: cor),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(titulo, style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(texto, style: const TextStyle(color: Colors.black54, fontSize: 13)),
              ]),
            ),
            Icon(selecionada ? Icons.radio_button_checked : Icons.radio_button_off,
                color: selecionada ? cor : Colors.black38),
          ]),
        ),
      ),
    );
  }
}
