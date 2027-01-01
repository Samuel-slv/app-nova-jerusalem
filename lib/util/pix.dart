import 'package:intl/intl.dart';

/// Um PIX da igreja: Geral, Família, Jovens, Missões... (tabela pix_chaves)
class Pix {
  final int id;
  final String nome;
  final String tipo;
  final String chave; // vazia quando está fechado para o visitante
  final String titular;
  final String banco;
  final String cidade;
  final String mensagem;
  final bool ativo;
  final bool aberto;
  final String modo; // sempre | data | semanal
  final DateTime? data;
  final List<int> dias; // 0 = domingo
  final String? horaInicio; // HH:mm
  final String? horaFim;
  final String? alteradoPor;
  final DateTime? alteradoEm;

  const Pix({
    required this.id,
    required this.nome,
    this.tipo = 'aleatoria',
    this.chave = '',
    this.titular = '',
    this.banco = '',
    this.cidade = '',
    this.mensagem = '',
    this.ativo = true,
    this.aberto = false,
    this.modo = 'sempre',
    this.data,
    this.dias = const [],
    this.horaInicio,
    this.horaFim,
    this.alteradoPor,
    this.alteradoEm,
  });

  static Pix fromMap(Map<String, dynamic> m) {
    String t(String k) => (m[k] ?? '').toString().trim();
    String? hora(String k) => t(k).length < 5 ? null : t(k).substring(0, 5);
    return Pix(
      id: (m['id'] as num).toInt(),
      nome: t('nome'),
      tipo: t('tipo').isEmpty ? 'aleatoria' : t('tipo'),
      chave: t('chave'),
      titular: t('titular'),
      banco: t('banco'),
      cidade: t('cidade'),
      mensagem: t('mensagem'),
      ativo: (m['ativo'] ?? true) as bool,
      aberto: (m['aberto'] ?? false) as bool,
      modo: t('modo').isEmpty ? 'sempre' : t('modo'),
      data: DateTime.tryParse(t('data')),
      dias: [for (final d in (m['dias'] as List? ?? const [])) (d as num).toInt()]..sort(),
      horaInicio: hora('hora_inicio'),
      horaFim: hora('hora_fim'),
      alteradoPor: t('alterado_por').isEmpty ? null : t('alterado_por'),
      alteradoEm: DateTime.tryParse(t('alterado_em'))?.toLocal(),
    );
  }

  String get copiaECola => gerarPixCopiaECola(
      chave: chave, tipo: tipo, nome: titular.isEmpty ? 'IGREJA' : titular, cidade: cidade.isEmpty ? 'BRASIL' : cidade);

  /// "Domingo, das 19h às 21h30" · "03/01/2027, das 19h às 21h30" · "Sempre aberto"
  String get quando {
    if (modo == 'sempre') return 'Sempre aberto';
    const nomes = ['domingo', 'segunda', 'terça', 'quarta', 'quinta', 'sexta', 'sábado'];
    final dia = modo == 'data'
        ? (data == null ? '' : '${nomes[data!.weekday % 7]}, ${DateFormat('dd/MM/yyyy').format(data!)}')
        : dias.length == 7
            ? 'todos os dias'
            : dias.map((d) => '${d == 0 || d == 6 ? 'todo' : 'toda'} ${nomes[d]}').join(', ');
    return '$dia, das ${horaCurta(horaInicio)} às ${horaCurta(horaFim)}';
  }

  /// PIX de um dia só que já passou (o fim pode ser depois da meia-noite)
  bool encerrado(DateTime agora) {
    if (modo != 'data' || data == null || horaInicio == null || horaFim == null) return false;
    final h = horaFim!.split(':').map(int.parse).toList();
    final viraODia = horaFim!.compareTo(horaInicio!) < 0;
    return !agora.isBefore(DateTime(data!.year, data!.month, data!.day + (viraODia ? 1 : 0), h[0], h[1]));
  }
}

/// "19:00" -> "19h"; "21:30" -> "21h30"
String horaCurta(String? h) {
  if (h == null) return '';
  final p = h.split(':');
  return '${int.parse(p[0])}h${p[1] == '00' ? '' : p[1]}';
}

/// null = chave certa; senão, o que corrigir. Uma chave errada manda a oferta para outra pessoa.
String? erroChavePix(String chave, String tipo) {
  final k = normalizarChavePix(chave, tipo);
  if (chave.trim().isEmpty) return 'Cole a chave PIX';
  switch (tipo) {
    case 'aleatoria':
      return RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$').hasMatch(k)
          ? null
          : 'Chave aleatória incompleta. Copie do app do banco e cole aqui';
    case 'cpf':
      return _digitosCertos(k, 11, 11) ? null : 'CPF inválido. Confira os números';
    case 'cnpj':
      return _digitosCertos(k, 14, 9) ? null : 'CNPJ inválido. Confira os números';
    case 'telefone':
      return RegExp(r'^\+55[1-9][0-9]9[0-9]{8}$').hasMatch(k) ? null : 'Use o celular com DDD. Ex.: (63) 99999-9999';
    case 'email':
      return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(k) ? null : 'E-mail inválido';
  }
  return 'Escolha o tipo da chave';
}

/// Confere os dois dígitos finais do CPF (pesos 2 a 11) e do CNPJ (pesos 2 a 9)
bool _digitosCertos(String k, int tamanho, int pesoMax) {
  if (k.length != tamanho || !RegExp(r'^[0-9A-Z]+[0-9]{2}$').hasMatch(k) || k.split('').toSet().length == 1) return false;
  for (var n = tamanho - 2; n < tamanho; n++) {
    var soma = 0;
    for (var i = n - 1, peso = 2; i >= 0; i--) {
      soma += (k.codeUnitAt(i) - 48) * peso;
      peso = peso == pesoMax ? 2 : peso + 1;
    }
    final resto = soma % 11;
    if (k.codeUnitAt(n) - 48 != (resto < 2 ? 0 : 11 - resto)) return false;
  }
  return true;
}

// ---------------------------------------------------------------------------
// Gera o código "PIX Copia e Cola" (BR Code estático, sem valor definido)
// ---------------------------------------------------------------------------
/// tipo: cpf | cnpj | telefone | email | aleatoria
String normalizarChavePix(String chave, String tipo) {
  final k = chave.trim();
  final dig = k.replaceAll(RegExp(r'[^0-9]'), '');
  switch (tipo) {
    case 'cpf':
      return dig;
    case 'cnpj': // o CNPJ novo pode ter letras
      return k.toUpperCase().replaceAll(RegExp(r'[^0-9A-Z]'), '');
    case 'telefone':
      return dig.startsWith('55') && dig.length >= 12 ? '+$dig' : '+55$dig';
    case 'email':
      return k.toLowerCase();
    default:
      return k.toLowerCase();
  }
}

String gerarPixCopiaECola(
    {required String chave, required String tipo, required String nome, required String cidade}) {
  String campo(String id, String valor) => '$id${valor.length.toString().padLeft(2, '0')}$valor';

  final k = normalizarChavePix(chave, tipo);
  final conta = campo('00', 'br.gov.bcb.pix') + campo('01', k);
  final semCrc = campo('00', '01') +
      campo('26', conta) +
      campo('52', '0000') +
      campo('53', '986') +
      campo('58', 'BR') +
      campo('59', _limpar(nome, 25)) +
      campo('60', _limpar(cidade, 15)) +
      campo('62', campo('05', '***')) +
      '6304';
  return semCrc + _crc16(semCrc);
}

String _limpar(String s, int max) {
  const de = 'ÁÀÂÃÄáàâãäÉÈÊËéèêëÍÌÎÏíìîïÓÒÔÕÖóòôõöÚÙÛÜúùûüÇçÑñ';
  const para = 'AAAAAaaaaaEEEEeeeeIIIIiiiiOOOOOoooooUUUUuuuuCcNn';
  final b = StringBuffer();
  for (final ch in s.split('')) {
    final i = de.indexOf(ch);
    b.write(i >= 0 ? para[i] : ch);
  }
  var r = b.toString().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9 ]'), '').trim();
  if (r.length > max) r = r.substring(0, max).trim();
  return r.isEmpty ? 'NA' : r;
}

String _crc16(String s) {
  var crc = 0xFFFF;
  for (final b in s.codeUnits) {
    crc ^= b << 8;
    for (var i = 0; i < 8; i++) {
      if ((crc & 0x8000) != 0) {
        crc = ((crc << 1) ^ 0x1021) & 0xFFFF;
      } else {
        crc = (crc << 1) & 0xFFFF;
      }
    }
  }
  return crc.toRadixString(16).toUpperCase().padLeft(4, '0');
}
