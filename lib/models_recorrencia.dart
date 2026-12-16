import 'models.dart';

/// Programação recorrente (agenda automática): uma regra que gera cultos/eventos sozinha.
/// A mesma lógica de datas existe no banco (função recorrencia_bate) — manter as duas iguais.
class Recorrencia {
  final int? id;
  final String titulo;
  final int? categoriaId;
  final bool ehCulto;
  final String? horaInicio;
  final String? horaFim;
  final String? local;
  final String? descricao;

  /// 'semanal' ou 'mensal'
  final String frequencia;

  /// 0 = domingo ... 6 = sábado
  final int diaSemana;

  /// 1 = toda semana, 2 = a cada duas semanas (alternância)
  final int intervaloSemanas;

  /// Mensal: 1..5 = 1º..5º dia da semana do mês, -1 = último
  final int? semanaDoMes;
  final DateTime dataInicio;
  final DateTime? dataFim;
  final bool ativo;

  const Recorrencia({
    this.id,
    required this.titulo,
    this.categoriaId,
    this.ehCulto = true,
    this.horaInicio,
    this.horaFim,
    this.local,
    this.descricao,
    this.frequencia = 'semanal',
    required this.diaSemana,
    this.intervaloSemanas = 1,
    this.semanaDoMes,
    required this.dataInicio,
    this.dataFim,
    this.ativo = true,
  });

  factory Recorrencia.fromMap(Map<String, dynamic> m) {
    DateTime d(String s) {
      final x = DateTime.parse(s);
      return DateTime(x.year, x.month, x.day);
    }

    return Recorrencia(
      id: (m['id'] as num?)?.toInt(),
      titulo: (m['titulo'] ?? '') as String,
      categoriaId: (m['categoria_id'] as num?)?.toInt(),
      ehCulto: (m['eh_culto'] ?? true) as bool,
      horaInicio: m['hora_inicio'] as String?,
      horaFim: m['hora_fim'] as String?,
      local: m['local'] as String?,
      descricao: m['descricao'] as String?,
      frequencia: (m['frequencia'] ?? 'semanal') as String,
      diaSemana: ((m['dia_semana'] ?? 0) as num).toInt(),
      intervaloSemanas: ((m['intervalo_semanas'] ?? 1) as num).toInt(),
      semanaDoMes: (m['semana_do_mes'] as num?)?.toInt(),
      dataInicio: d((m['data_inicio'] ?? dataIso(DateTime.now())) as String),
      dataFim: m['data_fim'] == null ? null : d(m['data_fim'] as String),
      ativo: (m['ativo'] ?? true) as bool,
    );
  }

  /// Dados para gravar no banco (sem id).
  Map<String, dynamic> toMap() => {
        'titulo': titulo.trim(),
        'categoria_id': categoriaId,
        'eh_culto': ehCulto,
        'hora_inicio': horaInicio,
        'hora_fim': horaFim,
        'local': vazioNull(local),
        'descricao': vazioNull(descricao),
        'frequencia': frequencia,
        'dia_semana': diaSemana,
        'intervalo_semanas': frequencia == 'mensal' ? 1 : intervaloSemanas,
        'semana_do_mes': frequencia == 'mensal' ? (semanaDoMes ?? 1) : null,
        'data_inicio': dataIso(dataInicio),
        'data_fim': dataFim == null ? null : dataIso(dataFim!),
        'ativo': ativo,
      };

  Recorrencia copyWith({bool? ativo, DateTime? dataInicio}) => Recorrencia(
        id: id,
        titulo: titulo,
        categoriaId: categoriaId,
        ehCulto: ehCulto,
        horaInicio: horaInicio,
        horaFim: horaFim,
        local: local,
        descricao: descricao,
        frequencia: frequencia,
        diaSemana: diaSemana,
        intervaloSemanas: intervaloSemanas,
        semanaDoMes: semanaDoMes,
        dataInicio: dataInicio ?? this.dataInicio,
        dataFim: dataFim,
        ativo: ativo ?? this.ativo,
      );

  // ------------------------------------------------------------------ textos
  static const nomesDias = ['domingo', 'segunda', 'terça', 'quarta', 'quinta', 'sexta', 'sábado'];
  static const nomesSemanaMes = {1: '1º', 2: '2º', 3: '3º', 4: '4º', 5: '5º', -1: 'Último'};

  /// "Toda quarta · 19h30", "Quarta sim, quarta não · 19h30", "1º domingo do mês · 9h"
  String get descricaoLegivel {
    final dia = nomesDias[diaSemana];
    final masculino = diaSemana == 0 || diaSemana == 6;
    final String quando;
    if (frequencia == 'mensal') {
      final sm = semanaDoMes ?? 1;
      quando = sm == -1
          ? '${masculino ? 'Último' : 'Última'} $dia do mês'
          : '$sm${masculino ? 'º' : 'ª'} $dia do mês';
    } else if (intervaloSemanas == 2) {
      quando = '${_cap(dia)} sim, $dia não (a cada 2 semanas)';
    } else if (intervaloSemanas > 2) {
      quando = 'A cada $intervaloSemanas semanas, ${masculino ? 'no' : 'na'} $dia';
    } else {
      quando = '${masculino ? 'Todo' : 'Toda'} $dia';
    }
    final hora = horaInicio == null ? '' : ' · ${horaBonita(horaInicio)}${horaFim == null ? '' : ' às ${horaBonita(horaFim)}'}';
    final fim = dataFim == null
        ? ''
        : ' · até ${dataFim!.day.toString().padLeft(2, '0')}/${dataFim!.month.toString().padLeft(2, '0')}/${dataFim!.year}';
    return '$quando$hora$fim';
  }

  static String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  // ------------------------------------------------------------------ datas
  /// A data [d] bate com a regra? (mesma regra do SQL recorrencia_bate)
  bool bate(DateTime d0) {
    final d = DateTime(d0.year, d0.month, d0.day);
    if (d.isBefore(dataInicio)) return false;
    if (dataFim != null && d.isAfter(dataFim!)) return false;
    if (d.weekday % 7 != diaSemana) return false;
    if (frequencia == 'mensal') {
      if ((semanaDoMes ?? 1) == -1) return DateTime(d.year, d.month, d.day + 7).month != d.month;
      return ((d.day - 1) ~/ 7) + 1 == (semanaDoMes ?? 1);
    }
    final ancora = DateTime(
        dataInicio.year, dataInicio.month, dataInicio.day + ((diaSemana - dataInicio.weekday % 7 + 7) % 7));
    final dias = DateTime.utc(d.year, d.month, d.day).difference(DateTime.utc(ancora.year, ancora.month, ancora.day)).inDays;
    final intervalo = intervaloSemanas < 1 ? 1 : intervaloSemanas;
    return dias >= 0 && (dias ~/ 7) % intervalo == 0;
  }

  /// Próximas [n] datas a partir de [hoje] (prévia na tela).
  List<DateTime> proximas(DateTime hoje, {int n = 6}) {
    final out = <DateTime>[];
    var d = DateTime(hoje.year, hoje.month, hoje.day);
    if (d.isBefore(dataInicio)) d = dataInicio;
    for (var i = 0; i < 800 && out.length < n; i++) {
      if (dataFim != null && d.isAfter(dataFim!)) break;
      if (bate(d)) out.add(d);
      d = DateTime(d.year, d.month, d.day + 1);
    }
    return out;
  }
}
