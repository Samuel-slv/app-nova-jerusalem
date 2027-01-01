import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../../services/agenda_2027.dart';
import '../../services/db.dart';
import '../../theme.dart';
import '../../widgets/comum.dart';

/// Cartão do painel: coloca a agenda 2027 inteira no app com um toque. Some depois de carregada.
class CartaoAgenda2027 extends StatefulWidget {
  const CartaoAgenda2027({super.key});
  @override
  State<CartaoAgenda2027> createState() => _CartaoAgenda2027State();
}

class _CartaoAgenda2027State extends State<CartaoAgenda2027> {
  bool _mostrar = false;
  bool _carregando = false;
  String? _resultado;
  String? _erro;

  @override
  void initState() {
    super.initState();
    Agenda2027.pendente(Db.c).then((p) {
      if (mounted) setState(() => _mostrar = p);
    }).catchError((_) {});
  }

  Future<void> _carregar() async {
    if (!await confirmar(
        context,
        'Colocar a agenda 2027 no app? Entram o calendário geral AD3, os cultos da congregação e o Horário dos '
        'Cultos. Saem os três cultos lançados à mão em 01, 06 e 08 de janeiro, porque a agenda já traz esses cultos.',
        sim: 'Colocar agenda')) {
      return;
    }
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      final dados = jsonDecode(await rootBundle.loadString('assets/agenda_2027.json')) as Map<String, dynamic>;
      final (geral, locais) = await Agenda2027.carregar(Db.c, dados);
      if (mounted) {
        setState(() => _resultado = 'Pronto! Entraram $geral itens do calendário geral e $locais cultos da congregação.');
      }
    } catch (e) {
      if (mounted) setState(() => _erro = 'Não terminou. Toque de novo para continuar de onde parou.\n$e');
    }
    if (mounted) setState(() => _carregando = false);
  }

  @override
  Widget build(BuildContext context) {
    if (!_mostrar) return const SizedBox.shrink();
    final pronto = _resultado != null;
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      color: pronto ? const Color(0xFFE6F4EA) : const Color(0xFFFFF4D6),
      surfaceTintColor: Colors.transparent,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(pronto ? Icons.check_circle : Icons.event_available,
                color: pronto ? const Color(0xFF15803D) : Cores.principal, size: 28),
            const SizedBox(width: 10),
            Expanded(
              child: Text(pronto ? _resultado! : 'A agenda 2027 ainda não está no app',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
          ]),
          if (_erro != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_erro!, style: const TextStyle(color: Color(0xFFB91C1C))),
            ),
          if (!pronto) ...[
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: _carregando ? null : _carregar,
              icon: _carregando
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.download_done),
              label: Text(_carregando ? 'Colocando a agenda…' : 'Colocar agenda 2027'),
            ),
          ],
        ]),
      ),
    );
  }
}
