import 'package:supabase_flutter/supabase_flutter.dart';

import '../models_recorrencia.dart';

/// Programações recorrentes (só a liderança acessa — regras no banco).
/// Ao gravar/ativar/desativar/excluir, o próprio banco atualiza a agenda:
/// gera os futuros, atualiza só os não personalizados e nunca apaga histórico.
class RecorrenciaDb {
  static SupabaseClient get c => Supabase.instance.client;

  static Future<List<Recorrencia>> listar() async {
    final r = await c.from('programacoes_recorrentes').select().order('dia_semana', ascending: true);
    final l = List<Map<String, dynamic>>.from(r).map(Recorrencia.fromMap).toList();
    l.sort((a, b) {
      if (a.ativo != b.ativo) return a.ativo ? -1 : 1;
      final d = a.diaSemana.compareTo(b.diaSemana);
      return d != 0 ? d : (a.horaInicio ?? '').compareTo(b.horaInicio ?? '');
    });
    return l;
  }

  static Future<void> salvar(Recorrencia r) async {
    if (r.id == null) {
      await c.from('programacoes_recorrentes').insert(r.toMap());
    } else {
      await c.from('programacoes_recorrentes').update(r.toMap()).eq('id', r.id!);
    }
  }

  /// Grava várias regras de uma vez (ex.: alternância Senhoras / Senhores).
  static Future<void> salvarVarias(List<Recorrencia> regras) async {
    await c.from('programacoes_recorrentes').insert([for (final r in regras) r.toMap()]);
  }

  static Future<void> ativar(int id, bool ativo) async {
    await c.from('programacoes_recorrentes').update({'ativo': ativo}).eq('id', id);
  }

  static Future<void> excluir(int id) async {
    await c.from('programacoes_recorrentes').delete().eq('id', id);
  }

  /// Gera os cultos futuros de todas as regras ativas (sem duplicar). Retorna quantos criou.
  static Future<int> gerar({int dias = 120}) async {
    final r = await c.rpc('gerar_eventos_recorrentes', params: {'p_dias': dias});
    return (r as num?)?.toInt() ?? 0;
  }
}
