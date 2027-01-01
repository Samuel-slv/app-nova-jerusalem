import 'package:supabase_flutter/supabase_flutter.dart';

/// Carrega a agenda 2027 pelo próprio painel (com o login da liderança), sem precisar do SQL Editor.
/// Dados: assets/agenda_2027.json (mesmo conteúdo de supabase/dados/TUDO_agenda_2027.sql).
/// Pode ser chamado de novo se a internet cair no meio: continua de onde parou, sem duplicar.
class Agenda2027 {
  static const marcaGeral = 'Calendário geral AD3 2027';
  static const marcaLocal = 'Programação semanal · Congregação Nova Jerusalém';

  /// Ainda falta carregar? (o Horário dos Cultos é o último passo)
  static Future<bool> pendente(SupabaseClient c) async {
    final geral = await c.from('eventos').select('id').like('descricao', '%$marcaGeral').limit(1);
    if (geral.isEmpty) return true;
    final horarios = await c.from('horarios').select('id').limit(1);
    return horarios.isEmpty;
  }

  /// Devolve (itens do calendário geral, cultos da congregação) que ficaram na agenda.
  static Future<(int, int)> carregar(SupabaseClient c, Map<String, dynamic> dados) async {
    List<Map<String, dynamic>> lista(String k) => List<Map<String, dynamic>>.from(dados[k] as List);
    String n(Object? s) => (s ?? '').toString().trim().toLowerCase();

    // 1) tipos de evento e cores
    var cats = await c.from('categorias').select();
    var ordem = cats.fold<int>(0, (m, x) => ((x['ordem'] ?? 0) as num) > m ? (x['ordem'] as num).toInt() : m);
    final novas = [
      for (final x in lista('categorias'))
        if (!cats.any((y) => n(y['nome']) == n(x['nome']))) {...x, 'ordem': ++ordem}
    ];
    final usadas = {for (final e in lista('eventos')) n(e['categoria'])};
    final faltam = usadas.where((u) => ![...cats, ...novas].any((y) => n(y['nome']) == u));
    if (faltam.isNotEmpty) {
      throw Exception('Tipo de evento não encontrado: ${faltam.join(', ')}. Ele foi renomeado? Nada foi gravado.');
    }
    if (novas.isNotEmpty) await c.from('categorias').insert(novas);
    // cores antigas claras demais para o texto branco (só se ainda forem as originais)
    await c.from('categorias').update({'cor': '#C84B00'}).eq('nome', 'Culto Geral de Jovens').eq('cor', '#EA580C');
    await c.from('categorias').update({'cor': '#946A00'}).eq('nome', 'Crianças').eq('cor', '#CA8A04');
    cats = await c.from('categorias').select();
    int idCat(Object? nome) => (cats.firstWhere((y) => n(y['nome']) == n(nome))['id'] as num).toInt();

    // 2) calendário geral (um envio só: ou entra tudo, ou nada)
    final jaTem = await c.from('eventos').select('id').like('descricao', '%$marcaGeral').limit(1);
    if (jaTem.isEmpty) {
      await c.from('eventos').insert([
        for (final e in lista('eventos')) {...e, 'categoria_id': idCat(e['categoria'])}..remove('categoria')
      ]);
    }

    // 3) cultos da congregação (programações recorrentes: o banco gera as datas)
    final regras = await c.from('programacoes_recorrentes').select();
    for (final r in lista('regras')) {
      final existe = regras.any((x) =>
          x['dia_semana'] == r['dia_semana'] &&
          (n(x['titulo']) == n(r['titulo']) || (x['ativo'] == true && x['hora_inicio'] == r['hora_inicio'])));
      if (existe) continue;
      await c.from('programacoes_recorrentes').insert({
        ...r,
        'categoria_id': idCat(r['titulo']),
        'eh_culto': true,
        'local': 'Nova Jerusalém',
        'descricao': marcaLocal,
        'frequencia': 'semanal',
        'data_inicio': '2027-01-01',
      });
    }
    await c.rpc('gerar_eventos_recorrentes', params: {'p_dias': 365});

    // 4) dias em que o calendário geral toma o lugar do culto local
    final nossas = await c.from('programacoes_recorrentes').select('id, titulo').eq('descricao', marcaLocal);
    final semCulto = Map<String, dynamic>.from(dados['sem_culto'] as Map);
    for (final r in nossas) {
      final datas = semCulto[r['titulo']] as List?;
      if (datas == null) continue;
      await c.from('eventos').delete().eq('recorrencia_id', r['id'] as Object).inFilter('data', datas);
    }

    // 5) cultos semanais que tinham sido lançados à mão como evento
    for (final (titulo, datas) in const [
      ('Culto do Ensino', ['2027-01-01', '2027-01-08']),
      ('Culto do senhores/senhoras', ['2027-01-06']),
    ]) {
      await c.from('eventos').delete().eq('titulo', titulo).inFilter('data', datas).isFilter('recorrencia_id', null);
    }

    // 6) Horário dos Cultos
    final horarios = await c.from('horarios').select();
    final novos = [
      for (final h in lista('horarios'))
        if (!horarios.any((x) => x['dia_semana'] == h['dia_semana'] && n(x['titulo']) == n(h['titulo']))) h
    ];
    if (novos.isNotEmpty) await c.from('horarios').insert(novos);

    final g = await c.from('eventos').select('id').like('descricao', '%$marcaGeral');
    final l = await c.from('eventos').select('id').eq('descricao', marcaLocal).lte('data', '2027-12-31');
    return (g.length, l.length);
  }
}
