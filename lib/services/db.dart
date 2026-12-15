import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';

/// Todas as conversas com o banco de dados (Supabase) ficam aqui.
class Db {
  static SupabaseClient get c => Supabase.instance.client;

  // ---------------- genérico ----------------
  static Future<List<Map<String, dynamic>>> lista(String tabela) async {
    final r = await c.from(tabela).select().order('id', ascending: true);
    return List<Map<String, dynamic>>.from(r);
  }

  static Future<void> inserir(String tabela, Map<String, dynamic> dados) async {
    await c.from(tabela).insert(dados);
  }

  static Future<void> inserirVarios(String tabela, List<Map<String, dynamic>> dados) async {
    await c.from(tabela).insert(dados);
  }

  static Future<void> atualizar(String tabela, int id, Map<String, dynamic> dados) async {
    await c.from(tabela).update(dados).eq('id', id);
  }

  static Future<void> apagar(String tabela, int id) async {
    await c.from(tabela).delete().eq('id', id);
  }

  // ---------------- configurações (endereço, PIX, contatos) ----------------
  static Future<Map<String, dynamic>> config() async {
    final r = await c.from('configuracoes').select().eq('id', 1).maybeSingle();
    return r ?? <String, dynamic>{};
  }

  static Future<void> salvarConfig(Map<String, dynamic> dados) async {
    await c.from('configuracoes').update(dados).eq('id', 1);
  }

  // ---------------- agenda ----------------
  static Future<List<Categoria>> categorias() async {
    final r = await c.from('categorias').select().order('ordem', ascending: true);
    final l = List<Map<String, dynamic>>.from(r).map(Categoria.fromMap).toList();
    l.sort((a, b) => a.ordem != b.ordem ? a.ordem.compareTo(b.ordem) : a.id.compareTo(b.id));
    return l;
  }

  static Future<List<Evento>> eventos({required DateTime desde}) async {
    final r = await c
        .from('eventos')
        .select()
        .gte('data', dataIso(desde))
        .order('data', ascending: true)
        .limit(3000);
    final l = List<Map<String, dynamic>>.from(r).map(Evento.fromMap).toList();
    l.sort((a, b) {
      final d = a.data.compareTo(b.data);
      if (d != 0) return d;
      return (a.horaInicio ?? '').compareTo(b.horaInicio ?? '');
    });
    return l;
  }

  // ---------------- pedidos de oração ----------------
  static Future<void> enviarPedido({
    required String nome,
    required String telefone,
    required String motivo,
    String? porQuem,
    required String pedido,
    required bool publico,
    required bool urgente,
  }) async {
    await c.from('pedidos_oracao').insert({
      'nome': nome.trim(),
      'telefone': telefone.trim(),
      'motivo': motivo,
      'por_quem': vazioNull(porQuem),
      'pedido': pedido.trim(),
      'publico': publico,
      'urgente': urgente,
    });
  }

  static Future<void> marcarAtendido(int id, {required String quem, String? observacao}) async {
    await c.from('pedidos_oracao').update({
      'status': 'atendido',
      'atendido_por': quem,
      'atendido_em': DateTime.now().toUtc().toIso8601String(),
      'observacao': vazioNull(observacao),
    }).eq('id', id);
  }

  static Future<void> reabrir(int id) async {
    await c.from('pedidos_oracao').update({'status': 'aberto', 'atendido_por': null, 'atendido_em': null}).eq('id', id);
  }

  /// Mural: só pedidos públicos, sem telefone/contato.
  static Future<List<PedidoOracao>> mural() async {
    final r = await c.rpc('pedidos_publicos');
    return List<Map<String, dynamic>>.from(r as List).map(PedidoOracao.fromMap).toList();
  }

  static Future<int> orarPor(int id) async {
    final r = await c.rpc('orar_por', params: {'p_id': id});
    return (r as num?)?.toInt() ?? 0;
  }

  /// Liderança: todos os pedidos (públicos e privados).
  static Future<List<PedidoOracao>> todosPedidos() async {
    final r = await c.from('pedidos_oracao').select().order('criado_em', ascending: false).limit(500);
    return List<Map<String, dynamic>>.from(r).map(PedidoOracao.fromMap).toList();
  }

  // ---------------- lista de acesso (liderança) ----------------
  static Future<List<Map<String, dynamic>>> equipe() async {
    final r = await c.rpc('equipe_lista');
    return List<Map<String, dynamic>>.from(r as List);
  }

  static Future<void> adicionarNaEquipe(String email, String? nome) async {
    await c.from('admins').insert({'email': email.trim().toLowerCase(), 'nome': vazioNull(nome)});
  }

  static Future<void> removerDaEquipe(String email) async {
    await c.from('admins').delete().eq('email', email);
  }
}
