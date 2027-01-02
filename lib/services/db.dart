import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import '../models.dart';
import '../util/imagem.dart';
import '../util/pix.dart';
import '../util/semana.dart';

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

  /// true = pedido público só aparece no mural depois que a liderança aprova
  static Future<bool> muralComAprovacao() async {
    try {
      final r = await c.from('configuracoes').select('mural_aprovacao').eq('id', 1).maybeSingle();
      return (r?['mural_aprovacao'] ?? true) as bool;
    } catch (_) {
      return true;
    }
  }

  // ---------------- PIX (um por grupo, com horário) ----------------
  /// O que o visitante pode ver agora: fora do horário o banco não entrega a chave.
  static Future<List<Pix>> pixPublico() async {
    try {
      final r = await c.rpc('pix_publico');
      return List<Map<String, dynamic>>.from(r as List).map(Pix.fromMap).toList();
    } on PostgrestException catch (e) {
      if (e.code != 'PGRST202') rethrow;
      // banco ainda sem a migração 006: usa o PIX único do cadastro antigo
      final d = await config();
      if ((d['pix_chave'] ?? '').toString().trim().isEmpty) return const [];
      return [
        Pix.fromMap({
          'id': 0,
          'nome': 'Geral',
          'aberto': true,
          'modo': 'sempre',
          'tipo': d['pix_tipo'],
          'chave': d['pix_chave'],
          'titular': d['pix_favorecido'],
          'banco': d['pix_banco'],
          'cidade': d['pix_cidade'],
          'mensagem': d['pix_mensagem'],
        })
      ];
    }
  }

  /// Todos, para o painel (só quem tem a aba do PIX)
  static Future<List<Pix>> pixTodos() async {
    final r = await c.from('pix_chaves').select('*, aberto:aberto_agora').order('id', ascending: true);
    return List<Map<String, dynamic>>.from(r).map(Pix.fromMap).toList();
  }

  // ---------------- fotos e aniversariantes ----------------
  /// Endereço público de um arquivo enviado pela liderança
  static String linkArquivo(String caminho) => c.storage.from('publico').getPublicUrl(caminho);

  /// Envia a imagem para a pasta (fotos ou aniversarios) e devolve o caminho
  static Future<String> enviarImagem(String pasta, Imagem img) async {
    final caminho = '$pasta/${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}.${img.extensao}';
    await c.storage
        .from('publico')
        .uploadBinary(caminho, img.bytes, fileOptions: FileOptions(contentType: img.mime, cacheControl: '31536000'));
    return caminho;
  }

  static Future<void> apagarArquivo(String caminho) async {
    await c.storage.from('publico').remove([caminho]);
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
    return semLocaisSubstituidos(l); // o calendário geral é o principal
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
      'consentiu': true,
      'versao_politica': Config.versaoPolitica,
    });
  }

  /// Encerra um pedido: oração atendida (true) ou não atendida (false). Só a liderança consegue.
  static Future<void> encerrarPedido(int id,
      {required bool atendida, required String quem, String? observacao}) async {
    await c.from('pedidos_oracao').update({
      'status': atendida ? 'atendido' : 'nao_atendido',
      'atendido_por': quem,
      'atendido_em': DateTime.now().toUtc().toIso8601String(),
      'observacao': vazioNull(observacao),
    }).eq('id', id);
  }

  static Future<void> aprovarNoMural(int id, bool aprovado) async {
    await c.from('pedidos_oracao').update({'aprovado_mural': aprovado}).eq('id', id);
  }

  /// Apaga pedidos com mais de 12 meses (política de retenção). Retorna quantos apagou.
  static Future<int> limparPedidosAntigos() async {
    final r = await c.rpc('limpar_pedidos_antigos');
    return (r as num?)?.toInt() ?? 0;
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

  // Administradores: o banco exige ser o administrador principal E a senha dele em cada mudança
  static Future<void> conferirPrincipal(String minhaSenha) async {
    await c.rpc('conferir_principal', params: {'p_minha_senha': minhaSenha});
  }

  /// Cria um administrador e devolve o nome de usuário (ex.: carol.cruz).
  static Future<String> criarUsuario(
          String nome, String senha, bool trocar, List<String> permissoes, String minhaSenha) async =>
      await c.rpc('criar_usuario', params: {
        'p_nome': nome,
        'p_senha': senha,
        'p_trocar': trocar,
        'p_permissoes': permissoes,
        'p_minha_senha': minhaSenha,
      }) as String;

  /// Abas em que a pessoa pode mexer
  static Future<void> mudarPermissoes(String login, List<String> permissoes, String minhaSenha) async {
    await c.rpc('mudar_permissoes',
        params: {'p_login': login, 'p_permissoes': permissoes, 'p_minha_senha': minhaSenha});
  }

  static Future<void> trocarSenhaUsuario(String usuario, String senha, bool trocar, String minhaSenha) async {
    await c.rpc('trocar_senha_usuario',
        params: {'p_usuario': usuario, 'p_senha': senha, 'p_trocar': trocar, 'p_minha_senha': minhaSenha});
  }

  /// [login]: nome de usuário ou, nos convites antigos, o e-mail.
  static Future<void> removerAdministrador(String login, String minhaSenha) async {
    await c.rpc('remover_administrador', params: {'p_login': login, 'p_minha_senha': minhaSenha});
  }

  /// Dá ou tira o nível de administrador principal (só o dono)
  static Future<void> mudarNivel(String usuario, bool principal, String minhaSenha) async {
    await c.rpc('mudar_nivel',
        params: {'p_usuario': usuario, 'p_principal': principal, 'p_minha_senha': minhaSenha});
  }

  /// Muda o nome mostrado na lista (o usuário de entrar continua o mesmo)
  static Future<void> renomearAdministrador(String login, String nome, String minhaSenha) async {
    await c.rpc('renomear_administrador',
        params: {'p_login': login, 'p_nome': nome, 'p_minha_senha': minhaSenha});
  }

  /// Dá ou tira o nível Líder (só o dono)
  static Future<void> mudarLider(String usuario, bool lider, String minhaSenha) async {
    await c.rpc('mudar_lider', params: {'p_usuario': usuario, 'p_lider': lider, 'p_minha_senha': minhaSenha});
  }

  /// Desliga por [dias] (null = até religar; 0 = religa agora), sem excluir.
  static Future<void> desligarAdministrador(String login, int? dias, String minhaSenha) async {
    await c.rpc('desligar_administrador',
        params: {'p_login': login, 'p_dias': dias, 'p_minha_senha': minhaSenha});
  }
}
