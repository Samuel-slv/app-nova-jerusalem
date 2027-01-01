import 'package:flutter/material.dart';

Color corDeHex(String? hex) {
  try {
    final h = (hex ?? '').replaceAll('#', '').trim();
    if (h.length != 6) return Colors.grey;
    return Color(int.parse('FF$h', radix: 16));
  } catch (_) {
    return Colors.grey;
  }
}

/// Chave única por dia (ignora hora e fuso).
String chaveDia(DateTime d) => '${d.year}-${d.month}-${d.day}';

/// 2026-12-20
String dataIso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String? vazioNull(String? s) {
  final t = (s ?? '').trim();
  return t.isEmpty ? null : t;
}

String horaTexto(TimeOfDay t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

TimeOfDay? horaDeTexto(String? s) {
  if (s == null || !s.contains(':')) return null;
  final p = s.split(':');
  final h = int.tryParse(p[0]);
  final m = int.tryParse(p[1]);
  if (h == null || m == null) return null;
  return TimeOfDay(hour: h, minute: m);
}

/// "19:00" -> "19h", "19:30" -> "19h30"
String horaBonita(String? s) {
  if (s == null || s.isEmpty) return '';
  final p = s.split(':');
  if (p.length < 2) return s;
  final h = int.tryParse(p[0]) ?? 0;
  return p[1] == '00' ? '${h}h' : '${h}h${p[1]}';
}

class Categoria {
  final int id;
  final String nome;
  final String cor;
  final int ordem;

  const Categoria({required this.id, required this.nome, required this.cor, this.ordem = 0});

  Color get color => corDeHex(cor);

  factory Categoria.fromMap(Map<String, dynamic> m) => Categoria(
        id: (m['id'] as num).toInt(),
        nome: (m['nome'] ?? '') as String,
        cor: (m['cor'] ?? '#64748B') as String,
        ordem: ((m['ordem'] ?? 0) as num).toInt(),
      );
}

Categoria? catPorId(List<Categoria> lista, int? id) {
  if (id == null) return null;
  for (final c in lista) {
    if (c.id == id) return c;
  }
  return null;
}

class Evento {
  final int id;
  final String titulo;
  final int? categoriaId;
  final DateTime data;
  final String? horaInicio;
  final String? horaFim;
  final String? local;
  final String? descricao;

  /// Culto da programação semanal (aparece em "Eventos da semana")
  final bool ehCulto;

  /// Pastor/liderança confirmou este culto para a semana
  final bool confirmado;

  /// Veio de uma programação recorrente (null = cadastrado à mão)
  final int? recorrenciaId;

  /// Foi editado individualmente; a regra recorrente não sobrescreve mais
  final bool personalizado;

  const Evento({
    required this.id,
    required this.titulo,
    required this.categoriaId,
    required this.data,
    this.horaInicio,
    this.horaFim,
    this.local,
    this.descricao,
    this.ehCulto = false,
    this.confirmado = false,
    this.recorrenciaId,
    this.personalizado = false,
  });

  /// É da nossa congregação (o resto é do campo)? Decide pelo local escrito no evento;
  /// sem local, vale a programação recorrente, que é sempre da congregação.
  bool get daCongregacao {
    final l = (local ?? '').toLowerCase().trim();
    if (l.isEmpty) return recorrenciaId != null;
    return RegExp('jerusal|jerus[áà]l').hasMatch(l) || RegExp(r'^congre(ga)?ç[ãa]o$').hasMatch(l);
  }

  factory Evento.fromMap(Map<String, dynamic> m) {
    final d = DateTime.parse(m['data'] as String);
    return Evento(
      id: (m['id'] as num).toInt(),
      titulo: (m['titulo'] ?? '') as String,
      categoriaId: (m['categoria_id'] as num?)?.toInt(),
      data: DateTime(d.year, d.month, d.day),
      horaInicio: m['hora_inicio'] as String?,
      horaFim: m['hora_fim'] as String?,
      local: m['local'] as String?,
      descricao: m['descricao'] as String?,
      ehCulto: (m['eh_culto'] ?? false) as bool,
      confirmado: (m['confirmado'] ?? false) as bool,
      recorrenciaId: (m['recorrencia_id'] as num?)?.toInt(),
      personalizado: (m['personalizado'] ?? false) as bool,
    );
  }

  /// Data e hora de início (relógio da igreja). Sem horário = início do dia.
  DateTime get inicio {
    final t = horaDeTexto(horaInicio);
    return DateTime(data.year, data.month, data.day, t?.hour ?? 0, t?.minute ?? 0);
  }

  /// Quando o evento termina: hora de fim (se for menor que o início, é no dia seguinte);
  /// sem fim, início + 2h; sem horário, fim do dia.
  DateTime get termino {
    final f = horaDeTexto(horaFim);
    if (f != null) {
      final fim = DateTime(data.year, data.month, data.day, f.hour, f.minute);
      // terminou depois da meia-noite (ex.: 20h às 0h, culto da virada) = dia seguinte
      return fim.isAfter(inicio) ? fim : fim.add(const Duration(days: 1));
    }
    if (horaInicio == null) return DateTime(data.year, data.month, data.day, 23, 59);
    return inicio.add(const Duration(hours: 2));
  }

  /// Já aconteceu (terminou) em relação a [agora] (use agoraIgreja()).
  bool jaPassou(DateTime agora) => termino.isBefore(agora);

  /// Culto semanal da congregação (veio da programação recorrente): aparece no Horário dos Cultos,
  /// em "Eventos da semana" e na agenda, mas não nas listas de eventos.
  bool get cultoLocal => ehCulto && recorrenciaId != null;

  /// Sem horário porque ainda será definido (a descrição começa com "Horário a confirmar")
  bool get horarioAConfirmar => horaInicio == null && (descricao ?? '').startsWith('Horário a confirmar');

  String get horario {
    if (horarioAConfirmar) return 'Horário a confirmar';
    if (horaInicio == null) return 'Dia todo';
    if (horaFim == null) return horaBonita(horaInicio);
    return '${horaBonita(horaInicio)} às ${horaBonita(horaFim)}';
  }
}

const motivosOracao = [
  'Saúde',
  'Família',
  'Casamento',
  'Emprego e finanças',
  'Libertação',
  'Salvação de alguém',
  'Estudos',
  'Vida espiritual',
  'Gratidão',
  'Outro',
];

class PedidoOracao {
  final int id;
  final String? nome;
  final String? telefone;
  final String? motivo;
  final String? porQuem;
  final String pedido;
  final bool publico;
  final bool urgente;
  final String status; // aberto | atendido | nao_atendido
  final String? atendidoPor;
  final DateTime? atendidoEm;
  final String? observacao;
  final int orando;
  final bool aprovadoMural;
  final DateTime criadoEm;

  const PedidoOracao({
    required this.id,
    this.nome,
    this.telefone,
    this.motivo,
    this.porQuem,
    required this.pedido,
    required this.publico,
    this.urgente = false,
    this.status = 'aberto',
    this.atendidoPor,
    this.atendidoEm,
    this.observacao,
    this.orando = 0,
    this.aprovadoMural = false,
    required this.criadoEm,
  });

  bool get aberto => status == 'aberto';
  bool get encerrado => status != 'aberto';
  bool get atendido => status == 'atendido';
  bool get naoAtendido => status == 'nao_atendido';

  /// Texto do status para mostrar na tela
  String get statusTexto => switch (status) {
        'atendido' => 'Oração atendida',
        'nao_atendido' => 'Oração não atendida',
        _ => 'Em aberto',
      };

  String get primeiroNome {
    final n = (nome ?? '').trim();
    if (n.isEmpty) return 'Anônimo';
    return n.split(RegExp(r'\s+')).first;
  }

  factory PedidoOracao.fromMap(Map<String, dynamic> m) => PedidoOracao(
        id: (m['id'] as num).toInt(),
        nome: m['nome'] as String?,
        telefone: m['telefone'] as String?,
        motivo: m['motivo'] as String?,
        porQuem: m['por_quem'] as String?,
        pedido: (m['pedido'] ?? '') as String,
        publico: (m['publico'] ?? false) as bool,
        urgente: (m['urgente'] ?? false) as bool,
        status: (m['status'] ?? 'aberto') as String,
        atendidoPor: m['atendido_por'] as String?,
        atendidoEm: m['atendido_em'] == null ? null : DateTime.parse(m['atendido_em'] as String).toLocal(),
        observacao: m['observacao'] as String?,
        orando: ((m['orando'] ?? 0) as num).toInt(),
        aprovadoMural: (m['aprovado_mural'] ?? false) as bool,
        criadoEm: m['criado_em'] == null ? DateTime.now() : DateTime.parse(m['criado_em'] as String).toLocal(),
      );
}
