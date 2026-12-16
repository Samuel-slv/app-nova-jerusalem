import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;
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

  /// Dados do PIX: só o administrador principal altera (regra do banco). Quando quem tenta não é o
  /// principal, o banco ignora a alteração (e avisa o principal) — aqui isso vira `false`.
  static Future<bool> salvarPix(Map<String, dynamic> dados) async {
    final r = await c.from('configuracoes').update(dados).eq('id', 1).select('id');
    return r.isNotEmpty;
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

  // ---------------- arquivos (imagem do QR Code do PIX) ----------------
  /// Envia uma imagem para o armazenamento público e devolve (link público, caminho).
  static Future<(String, String)> enviarImagem(String pasta, List<int> bytes, String extensao) async {
    final ext = extensao.toLowerCase().replaceAll('jpeg', 'jpg');
    final tipo = ext == 'png' ? 'image/png' : (ext == 'webp' ? 'image/webp' : 'image/jpeg');
    final caminho = '$pasta/${DateTime.now().millisecondsSinceEpoch}.$ext';
    await c.storage.from('publico').uploadBinary(
          caminho,
          Uint8List.fromList(bytes),
          // nome novo a cada envio: nunca sobrescreve um arquivo que já existe
          fileOptions: FileOptions(contentType: tipo, upsert: false),
        );
    return (c.storage.from('publico').getPublicUrl(caminho), caminho);
  }

  static Future<void> apagarArquivo(String? caminho) async {
    if (caminho == null || caminho.isEmpty) return;
    try {
      await c.storage.from('publico').remove([caminho]);
    } catch (e) {
      debugPrint('apagarArquivo: $e'); // arquivo antigo que sobrou não atrapalha o site
    }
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
  /// Envia o pedido e devolve o CÓDIGO do pedido (a pessoa usa para pedir acesso/exclusão).
  /// Com token do CAPTCHA (Turnstile), envia pela Edge Function "enviar-pedido";
  /// sem token, envia direto ao banco (função enviar_pedido). As regras são as mesmas no banco:
  /// data, versão da política, limites e aprovação do mural são definidos pelo servidor.
  static Future<String?> enviarPedido({
    required String nome,
    required String telefone,
    required String motivo,
    String? porQuem,
    required String pedido,
    required bool publico,
    required bool urgente,
    bool anonimo = false,
    bool querContato = true,
    String? tokenCaptcha,
  }) async {
    final tel = querContato ? telefone.trim() : '';
    if (tokenCaptcha != null && tokenCaptcha.isNotEmpty) {
      try {
        final r = await c.functions.invoke('enviar-pedido', body: {
          'token': tokenCaptcha,
          'nome': nome.trim(),
          'telefone': tel.isEmpty ? null : tel,
          'motivo': motivo,
          'por_quem': vazioNull(porQuem),
          'pedido': pedido.trim(),
          'publico': publico,
          'urgente': urgente,
          'anonimo': anonimo,
          'quer_contato': querContato,
          'consentiu': true,
        });
        final d = r.data;
        if (d is Map && d['codigo'] != null) return d['codigo'].toString();
        if (d is Map && d['erro'] != null) throw ErroPedido(d['erro'].toString());
        return null;
      } on FunctionException catch (e) {
        final d = e.details;
        throw ErroPedido(d is Map && d['erro'] != null ? d['erro'].toString() : ErroPedido.padrao);
      }
    }
    final r = await c.rpc('enviar_pedido', params: {
      'p_nome': nome.trim(),
      'p_telefone': tel.isEmpty ? null : tel,
      'p_motivo': motivo,
      'p_por_quem': vazioNull(porQuem),
      'p_pedido': pedido.trim(),
      'p_publico': publico,
      'p_urgente': urgente,
      'p_anonimo': anonimo,
      'p_quer_contato': querContato,
      'p_consentiu': true,
    });
    return r?.toString();
  }

  /// Transforma um erro de pedido numa mensagem amigável (sem detalhes técnicos).
  static String mensagemPedido(Object e, {String padrao = ErroPedido.padrao}) {
    if (e is ErroPedido) return e.mensagem;
    final msg = e is PostgrestException ? e.message : '';
    const conhecidas = [
      'Recebemos muitos pedidos',
      'Telefone inválido',
      'Informe o telefone',
      'O pedido deve ter',
      'Nome muito longo',
      'Campo "por quem orar"',
      'Motivo inválido',
      'Para enviar,',
      'Envie um pedido de cada vez',
      'Texto muito longo',
      'Um pedido privado não pode',
      'Os dados enviados pela pessoa',
      'Observação muito longa',
      'O contador de orações',
      'Pedido não encontrado',
    ];
    for (final k in conhecidas) {
      if (msg.startsWith(k)) return msg;
    }
    if (msg.contains('sem permissão') || msg.contains('permission denied')) {
      return 'Você não tem permissão para isso. Entre de novo na Área da Liderança.';
    }
    return padrao;
  }

  /// Colunas que a liderança lê (o telefone NÃO vem aqui: só por abrirContato, com registro).
  static const _colunasPedido = 'id,nome,motivo,por_quem,pedido,publico,urgente,status,atendido_por,'
      'atendido_em,observacao,orando,criado_em,aprovado_mural,anonimo,quer_contato,codigo,tem_telefone';

  /// Encerra um pedido: oração atendida (true) ou não atendida (false). Só a liderança consegue.
  /// Quem encerrou e quando são gravados pelo servidor (conta logada), não pelo app.
  static Future<void> encerrarPedido(int id, {required bool atendida, String? observacao}) async {
    await c.from('pedidos_oracao').update({
      'status': atendida ? 'atendido' : 'nao_atendido',
      'observacao': vazioNull(observacao),
    }).eq('id', id);
  }

  static Future<void> aprovarNoMural(int id, bool aprovado) async {
    await c.from('pedidos_oracao').update({'aprovado_mural': aprovado}).eq('id', id);
  }

  /// Tira o pedido do mural de vez (vira privado). Um pedido privado nunca volta a ser público.
  static Future<void> tornarPrivado(int id) async {
    await c.from('pedidos_oracao').update({'publico': false, 'aprovado_mural': false}).eq('id', id);
  }

  /// Prazo de guarda: encerra (e apaga o telefone de) pedidos abertos há mais de 6 meses e apaga
  /// encerrados há mais de 12 meses. Também roda todo dia sozinho no banco. Retorna quantos apagou.
  static Future<int> limparPedidosAntigos() async {
    final r = await c.rpc('limpar_pedidos_antigos');
    return (r as num?)?.toInt() ?? 0;
  }

  static Future<void> reabrir(int id) async {
    await c.from('pedidos_oracao').update({'status': 'aberto'}).eq('id', id);
  }

  /// Mural: só pedidos públicos aprovados, sem telefone/contato e sem id do banco.
  /// O "token" identifica o pedido para o botão "Orei por isso".
  static Future<List<({PedidoOracao pedido, String token})>> mural() async {
    final r = await c.rpc('pedidos_publicos');
    return List<Map<String, dynamic>>.from(r as List)
        .map((m) => (pedido: PedidoOracao.fromMap(m), token: (m['token'] ?? '').toString()))
        .toList();
  }

  static Future<int> orarPor(String token) async {
    final r = await c.rpc('orar_por_token', params: {'p_token': token});
    return (r as num?)?.toInt() ?? 0;
  }

  /// Liderança: todos os pedidos (públicos e privados), sem o telefone.
  static Future<List<PedidoOracao>> todosPedidos() async =>
      (await pedidosLideranca()).map((e) => e.pedido).toList();

  /// Liderança: pedidos + dados extras (código, anônimo, se quer contato, se tem telefone).
  static Future<List<({PedidoOracao pedido, String codigo, bool anonimo, bool querContato, bool temTelefone})>>
      pedidosLideranca() async {
    final r = await c.from('pedidos_oracao').select(_colunasPedido).order('criado_em', ascending: false).limit(500);
    return List<Map<String, dynamic>>.from(r)
        .map((m) => (
              pedido: PedidoOracao.fromMap(m),
              codigo: (m['codigo'] ?? '').toString(),
              anonimo: (m['anonimo'] ?? false) as bool,
              querContato: (m['quer_contato'] ?? true) as bool,
              temTelefone: (m['tem_telefone'] ?? false) as bool,
            ))
        .toList();
  }

  /// Liderança: mostra o telefone de um pedido. Cada consulta fica registrada (auditoria).
  static Future<String?> abrirContato(int id) async {
    final r = await c.rpc('abrir_contato', params: {'p_id': id});
    final t = r?.toString().trim() ?? '';
    return t.isEmpty ? null : t;
  }

  // ---------------- lista de acesso (liderança) ----------------
  static Future<List<Map<String, dynamic>>> equipe() async {
    final r = await c.rpc('equipe_lista');
    return List<Map<String, dynamic>>.from(r as List);
  }

  /// Inclui (ou renova) alguém na lista e devolve o código de convite (válido por 7 dias).
  static Future<String> gerarConvite(String email, String? nome) async {
    final r = await c.rpc('gerar_convite', params: {'p_email': email.trim().toLowerCase(), 'p_nome': vazioNull(nome)});
    return r as String;
  }

  static Future<void> excluirMinhaConta() async {
    await c.rpc('excluir_minha_conta');
  }

  /// Só o administrador principal: nomeia ou tira outro principal
  static Future<void> definirPrincipal(String email, bool principal) async {
    await c.rpc('definir_principal', params: {'p_email': email, 'p_principal': principal});
  }

  static Future<void> removerDaEquipe(String email) async {
    await c.from('admins').delete().eq('email', email);
  }
}

/// Erro de envio de pedido com mensagem já pronta para mostrar na tela.
class ErroPedido implements Exception {
  static const padrao = 'Não foi possível enviar agora. Verifique a internet e tente de novo.';
  final String mensagem;
  const ErroPedido(this.mensagem);
  @override
  String toString() => mensagem;
}
