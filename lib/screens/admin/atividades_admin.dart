import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/auth.dart';
import '../../theme.dart';
import '../../widgets/comum.dart';

/// Consultas da tela "Atividades e alertas".
/// O banco só libera estes dados para o administrador principal (regras de acesso).
class AtividadesDb {
  static SupabaseClient get c => Supabase.instance.client;

  static Future<List<Map<String, dynamic>>> alertas() async {
    final r = await c.from('alertas').select().order('quando', ascending: false).limit(200);
    return List<Map<String, dynamic>>.from(r);
  }

  /// (alertas não lidos, alertas de PIX não lidos)
  static Future<(int, int)> contarNaoLidos() async {
    final r = await c.from('alertas').select('id, tipo').eq('lido', false).limit(500);
    final l = List<Map<String, dynamic>>.from(r);
    return (l.length, l.where((a) => a['tipo'] == 'pix').length);
  }

  static Future<void> marcarLido(int id) async {
    await c.from('alertas').update({'lido': true}).eq('id', id);
  }

  static Future<void> marcarTodosLidos() async {
    await c.from('alertas').update({'lido': true}).eq('lido', false);
  }

  static Future<List<Map<String, dynamic>>> atividades({String? tabela, bool soExclusoes = false}) async {
    var q = c.from('auditoria').select();
    if (tabela != null) q = q.eq('tabela', tabela);
    if (soExclusoes) q = q.eq('operacao', 'DELETE');
    final r = await q.order('quando', ascending: false).limit(300);
    return List<Map<String, dynamic>>.from(r);
  }

  /// IDs de registros de exclusão que já foram restaurados
  static Future<Set<int>> restaurados() async {
    final r = await c.from('auditoria').select('antes').eq('operacao', 'RESTAURAR').limit(2000);
    final s = <int>{};
    for (final m in List<Map<String, dynamic>>.from(r)) {
      final a = m['antes'];
      if (a is Map && a['auditoria_id'] != null) {
        final id = int.tryParse('${a['auditoria_id']}');
        if (id != null) s.add(id);
      }
    }
    return s;
  }

  static Future<void> restaurar(int idAuditoria) async {
    await c.rpc('restaurar_da_auditoria', params: {'p_id': idAuditoria});
  }

  static Future<Map<String, dynamic>> resumo() async {
    final r = await c.rpc('resumo_seguranca');
    return r is Map ? Map<String, dynamic>.from(r) : <String, dynamic>{};
  }

  static Future<List<Map<String, dynamic>>> eventosSeguranca() async {
    final r = await c.from('eventos_seguranca').select().order('quando', ascending: false).limit(200);
    return List<Map<String, dynamic>>.from(r);
  }
}

String _quando(dynamic v) {
  final d = DateTime.tryParse('${v ?? ''}');
  if (d == null) return '';
  return DateFormat('dd/MM/yyyy HH:mm', 'pt_BR').format(d.toLocal());
}

const _nomesTabela = <String, String>{
  'pedidos_oracao': 'Pedidos de oração',
  'eventos': 'Agenda e eventos',
  'programacoes_recorrentes': 'Programações recorrentes',
  'configuracoes': 'Dados da igreja',
  'admins': 'Lista de acesso',
  'categorias': 'Tipos de evento',
  'horarios': 'Horários dos cultos',
  'ministerios': 'Ministérios',
};

String _nomeOperacao(String op) {
  switch (op) {
    case 'INSERT':
      return 'Inclusão';
    case 'UPDATE':
      return 'Alteração';
    case 'DELETE':
      return 'Exclusão';
    case 'DELETE_SISTEMA':
      return 'Limpeza automática';
    case 'PIX':
      return 'Alteração do PIX';
    case 'RESTAURAR':
      return 'Restauração';
    case 'ENCERRAR_A_PARTIR':
      return 'Exclusão de datas futuras';
    default:
      return op;
  }
}

/// Área do administrador principal: alertas, registro de atividades e segurança.
class AtividadesAdmin extends StatelessWidget {
  const AtividadesAdmin({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: Auth.isPrincipal,
      builder: (_, principal, __) {
        if (!principal) {
          return Scaffold(
            appBar: AppBar(title: const Text('Atividades e alertas')),
            body: const Vazio(texto: 'Só o administrador principal vê esta área.', icone: Icons.lock_outline),
          );
        }
        return DefaultTabController(
          length: 3,
          child: Scaffold(
            appBar: AppBar(
              title: const Text('Atividades e alertas'),
              bottom: const TabBar(
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white70,
                indicatorColor: Cores.dourado,
                tabs: [Tab(text: 'Alertas'), Tab(text: 'Atividades'), Tab(text: 'Segurança')],
              ),
            ),
            body: const TabBarView(children: [_AbaAlertas(), _AbaAtividades(), _AbaSeguranca()]),
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Alertas
// ---------------------------------------------------------------------------
class _AbaAlertas extends StatefulWidget {
  const _AbaAlertas();
  @override
  State<_AbaAlertas> createState() => _AbaAlertasState();
}

class _AbaAlertasState extends State<_AbaAlertas> {
  late Future<List<Map<String, dynamic>>> _futuro = AtividadesDb.alertas();

  void _recarregar() => setState(() => _futuro = AtividadesDb.alertas());

  Future<void> _marcar(int id) async {
    try {
      await AtividadesDb.marcarLido(id);
      _recarregar();
    } catch (e) {
      if (mounted) mostrarMsg(context, mensagemAmigavel(e));
    }
  }

  Future<void> _marcarTodos() async {
    try {
      await AtividadesDb.marcarTodosLidos();
      _recarregar();
    } catch (e) {
      if (mounted) mostrarMsg(context, mensagemAmigavel(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _futuro,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) return const Carregando();
        if (snap.hasError) return ErroView(mensagem: mensagemAmigavel(snap.error), onTentar: _recarregar);
        final l = snap.data ?? const <Map<String, dynamic>>[];
        if (l.isEmpty) {
          return const Vazio(texto: 'Nenhum alerta. Tudo tranquilo.', icone: Icons.notifications_none);
        }
        final naoLidos = l.where((a) => a['lido'] != true).length;
        return RefreshIndicator(
          onRefresh: () async => _recarregar(),
          child: Centralizado(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                if (naoLidos > 0)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: _marcarTodos,
                        icon: const Icon(Icons.done_all),
                        label: Text('Marcar todos como lidos ($naoLidos)'),
                      ),
                    ),
                  ),
                for (final a in l)
                  Card(
                    margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    color: a['lido'] == true ? Colors.white : const Color(0xFFFFF4E5),
                    surfaceTintColor: Colors.white,
                    child: ListTile(
                      leading: Icon(
                        a['tipo'] == 'pix' ? Icons.qr_code_2 : Icons.shield_outlined,
                        color: a['lido'] == true ? Colors.black38 : const Color(0xFFC62828),
                      ),
                      title: Text('${a['mensagem'] ?? ''}',
                          style: TextStyle(fontWeight: a['lido'] == true ? FontWeight.normal : FontWeight.w600)),
                      subtitle: Text(_quando(a['quando'])),
                      trailing: a['lido'] == true
                          ? const Icon(Icons.check, color: Colors.black26)
                          : IconButton(
                              tooltip: 'Marcar como lido',
                              icon: const Icon(Icons.mark_email_read_outlined),
                              onPressed: () => _marcar((a['id'] as num).toInt()),
                            ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Atividades (registro de quem fez o quê)
// ---------------------------------------------------------------------------
class _AbaAtividades extends StatefulWidget {
  const _AbaAtividades();
  @override
  State<_AbaAtividades> createState() => _AbaAtividadesState();
}

class _AbaAtividadesState extends State<_AbaAtividades> {
  String? _tabela;
  bool _soExclusoes = false;
  late Future<(List<Map<String, dynamic>>, Set<int>)> _futuro = _carregar();

  Future<(List<Map<String, dynamic>>, Set<int>)> _carregar() async {
    final l = await AtividadesDb.atividades(tabela: _tabela, soExclusoes: _soExclusoes);
    final r = await AtividadesDb.restaurados();
    return (l, r);
  }

  void _recarregar() => setState(() => _futuro = _carregar());

  static bool _podeRestaurar(Map<String, dynamic> a) {
    if (a['operacao'] != 'DELETE') return false;
    final antes = a['antes'];
    if (antes is! Map) return false;
    if (a['tabela'] == 'pedidos_oracao') return antes.containsKey('pedido');
    return a['tabela'] == 'eventos' && antes.containsKey('titulo');
  }

  /// Uma linha curta sobre o que aconteceu (sem expor dados além do necessário)
  static String _resumo(Map<String, dynamic> a) {
    final antes = a['antes'];
    final depois = a['depois'];
    final op = '${a['operacao']}';
    if (op == 'DELETE' && antes is Map) {
      final nome = antes['titulo'] ?? antes['nome'] ?? antes['email'] ?? '';
      final data = antes['data'] != null ? ' · ${antes['data']}' : '';
      return '$nome$data'.trim();
    }
    if (op == 'INSERT' && depois is Map) {
      return '${depois['titulo'] ?? depois['nome'] ?? depois['email'] ?? ''}';
    }
    if ((op == 'UPDATE' || op == 'PIX') && depois is Map) {
      return 'Campos: ${depois.keys.join(', ')}';
    }
    if (op == 'ENCERRAR_A_PARTIR' && depois is Map) {
      return 'A partir de ${depois['a_partir_de'] ?? ''} · ${depois['quantidade'] ?? 0} data(s)';
    }
    return '';
  }

  Future<void> _restaurar(Map<String, dynamic> a) async {
    if (!await confirmar(context, 'Restaurar este item apagado? Ele volta exatamente como estava.', sim: 'Restaurar')) {
      return;
    }
    try {
      await AtividadesDb.restaurar((a['id'] as num).toInt());
      if (mounted) mostrarMsg(context, 'Item restaurado.');
      _recarregar();
    } catch (e) {
      if (mounted) mostrarMsg(context, mensagemAmigavel(e));
    }
  }

  void _detalhes(Map<String, dynamic> a, bool podeRestaurar) {
    const enc = JsonEncoder.withIndent('  ');
    String bonito(dynamic v) => v == null ? '—' : enc.convert(v);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${_nomesTabela[a['tabela']] ?? a['tabela']} · ${_nomeOperacao('${a['operacao']}')}'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text('Quem: ${a['quem_email'] ?? 'sistema'}'),
              Text('Quando: ${_quando(a['quando'])}'),
              if (a['registro'] != null) Text('Registro: ${a['registro']}'),
              const SizedBox(height: 12),
              const Text('Antes', style: TextStyle(fontWeight: FontWeight.w700)),
              SelectableText(bonito(a['antes']), style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
              const SizedBox(height: 12),
              const Text('Depois', style: TextStyle(fontWeight: FontWeight.w700)),
              SelectableText(bonito(a['depois']), style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
            ]),
          ),
        ),
        actions: [
          if (podeRestaurar)
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                _restaurar(a);
              },
              icon: const Icon(Icons.restore),
              label: const Text('Restaurar'),
            ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fechar')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Centralizado(
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            SizedBox(
              width: 260,
              child: DropdownButtonFormField<String?>(
                value: _tabela,
                decoration: const InputDecoration(labelText: 'Área', isDense: true),
                items: [
                  const DropdownMenuItem<String?>(value: null, child: Text('Todas')),
                  for (final e in _nomesTabela.entries)
                    DropdownMenuItem<String?>(value: e.key, child: Text(e.value)),
                ],
                onChanged: (v) {
                  _tabela = v;
                  _recarregar();
                },
              ),
            ),
            FilterChip(
              label: const Text('Só exclusões'),
              selected: _soExclusoes,
              onSelected: (v) {
                _soExclusoes = v;
                _recarregar();
              },
            ),
          ]),
        ),
        Expanded(
          child: FutureBuilder<(List<Map<String, dynamic>>, Set<int>)>(
            future: _futuro,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) return const Carregando();
              if (snap.hasError) return ErroView(mensagem: mensagemAmigavel(snap.error), onTentar: _recarregar);
              final (l, restaurados) = snap.data!;
              if (l.isEmpty) return const Vazio(texto: 'Nenhuma atividade registrada.', icone: Icons.history);
              return RefreshIndicator(
                onRefresh: () async => _recarregar(),
                child: ListView.builder(
                  padding: const EdgeInsets.only(bottom: 24),
                  itemCount: l.length,
                  itemBuilder: (_, i) {
                    final a = l[i];
                    final op = '${a['operacao']}';
                    final jaRestaurado = restaurados.contains((a['id'] as num).toInt());
                    final podeRestaurar = _podeRestaurar(a) && !jaRestaurado;
                    final exclusao = op == 'DELETE' || op == 'ENCERRAR_A_PARTIR' || op == 'DELETE_SISTEMA';
                    final resumo = _resumo(a);
                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      color: Colors.white,
                      surfaceTintColor: Colors.white,
                      child: ListTile(
                        leading: Icon(
                          exclusao
                              ? Icons.delete_outline
                              : op == 'PIX'
                                  ? Icons.qr_code_2
                                  : op == 'RESTAURAR'
                                      ? Icons.restore
                                      : op == 'INSERT'
                                          ? Icons.add_circle_outline
                                          : Icons.edit_outlined,
                          color: exclusao || op == 'PIX' ? const Color(0xFFC62828) : Cores.azul,
                        ),
                        title: Text('${_nomesTabela[a['tabela']] ?? a['tabela']} · ${_nomeOperacao(op)}'),
                        subtitle: Text([
                          if (resumo.isNotEmpty) resumo,
                          '${a['quem_email'] ?? 'sistema'} · ${_quando(a['quando'])}',
                          if (jaRestaurado) 'Já restaurado',
                        ].join('\n')),
                        isThreeLine: resumo.isNotEmpty || jaRestaurado,
                        trailing: podeRestaurar
                            ? IconButton(
                                tooltip: 'Restaurar',
                                icon: const Icon(Icons.restore, color: Color(0xFF15803D)),
                                onPressed: () => _restaurar(a),
                              )
                            : null,
                        onTap: () => _detalhes(a, podeRestaurar),
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// Segurança (tentativas suspeitas e resumo)
// ---------------------------------------------------------------------------
class _AbaSeguranca extends StatefulWidget {
  const _AbaSeguranca();
  @override
  State<_AbaSeguranca> createState() => _AbaSegurancaState();
}

class _AbaSegurancaState extends State<_AbaSeguranca> {
  late Future<(Map<String, dynamic>, List<Map<String, dynamic>>)> _futuro = _carregar();

  Future<(Map<String, dynamic>, List<Map<String, dynamic>>)> _carregar() async {
    final r = await AtividadesDb.resumo();
    final l = await AtividadesDb.eventosSeguranca();
    return (r, l);
  }

  void _recarregar() => setState(() => _futuro = _carregar());

  static String _nomeTipo(String t) {
    const nomes = <String, String>{
      'pix_bloqueado': 'Tentativa de alterar o PIX (bloqueada)',
    };
    return nomes[t] ?? t.replaceAll('_', ' ');
  }

  Widget _numero(String rotulo, dynamic valor, {Color cor = Cores.azul}) => Expanded(
        child: Card(
          color: Colors.white,
          surfaceTintColor: Colors.white,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
            child: Column(children: [
              Text('${valor ?? 0}', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: cor)),
              const SizedBox(height: 4),
              Text(rotulo, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: Colors.black54)),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<(Map<String, dynamic>, List<Map<String, dynamic>>)>(
      future: _futuro,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) return const Carregando();
        if (snap.hasError) return ErroView(mensagem: mensagemAmigavel(snap.error), onTentar: _recarregar);
        final (r, eventos) = snap.data!;
        final por7d = r['eventos_7d'] is Map ? Map<String, dynamic>.from(r['eventos_7d'] as Map) : <String, dynamic>{};
        return RefreshIndicator(
          onRefresh: () async => _recarregar(),
          child: Centralizado(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 24),
              children: [
                Row(children: [
                  _numero('Ocorrências\n(24 horas)', r['total_24h'],
                      cor: ((r['total_24h'] ?? 0) as num) > 0 ? const Color(0xFFC62828) : Cores.azul),
                  _numero('Ocorrências\n(7 dias)', r['total_7d']),
                  _numero('Alertas\nnão lidos', r['alertas_nao_lidos'],
                      cor: ((r['alertas_nao_lidos'] ?? 0) as num) > 0 ? const Color(0xFFC62828) : Cores.azul),
                ]),
                Row(children: [
                  _numero('Atividades\n(24 horas)', r['atividades_24h']),
                  _numero('Exclusões\n(7 dias)', r['exclusoes_7d']),
                  if (r.containsKey('contas_novas_7d')) _numero('Contas novas\n(7 dias)', r['contas_novas_7d']),
                ]),
                if (por7d.isNotEmpty) ...[
                  const Secao('Por tipo (7 dias)'),
                  for (final e in por7d.entries)
                    ListTile(dense: true, title: Text(_nomeTipo(e.key)), trailing: Text('${e.value}')),
                ],
                const Secao('Últimas ocorrências'),
                if (eventos.isEmpty)
                  const Vazio(texto: 'Nenhuma tentativa suspeita registrada.', icone: Icons.verified_user_outlined),
                for (final ev in eventos)
                  Card(
                    margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                    color: Colors.white,
                    surfaceTintColor: Colors.white,
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.warning_amber_rounded, color: Color(0xFFB45309)),
                      title: Text(_nomeTipo('${ev['tipo']}')),
                      subtitle: Text('${ev['email'] ?? '—'} · ${_quando(ev['quando'])}'),
                    ),
                  ),
                const SizedBox(height: 12),
                const Text(
                  'Aqui aparecem tentativas suspeitas registradas pelo sistema (convites errados, códigos do '
                  'autenticador errados, tentativas de alterar o PIX sem permissão...). Muitas ocorrências '
                  'seguidas geram um alerta.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.black54, fontSize: 12.5),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
