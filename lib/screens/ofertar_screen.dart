import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../services/db.dart';
import '../theme.dart';
import '../util/pix.dart';
import '../widgets/comum.dart';

/// Ofertar (público, somente leitura): a pessoa escolhe o PIX do grupo e vê o QR Code e a chave.
/// O cadastro fica em Área da Liderança > Ofertas (PIX). Cada PIX abre e fecha sozinho no horário:
/// quem decide é o banco, e a tela confere de novo a cada 20 segundos.
class OfertarScreen extends StatefulWidget {
  const OfertarScreen({super.key});
  @override
  State<OfertarScreen> createState() => _OfertarScreenState();
}

class _OfertarScreenState extends State<OfertarScreen> {
  List<Pix>? _pix;
  Object? _erro;
  Pix? _escolhido;
  Timer? _relogio;

  static const _orientacaoPadrao =
      'Abra o aplicativo do seu banco, escolha a opção PIX e escaneie o QR Code. '
      'Se preferir, copie a chave PIX e cole na opção "Pix com chave". '
      'Antes de confirmar, confira se o nome do titular está correto.';

  @override
  void initState() {
    super.initState();
    _carregar();
    _relogio = Timer.periodic(const Duration(seconds: 20), (_) => _carregar());
  }

  @override
  void dispose() {
    _relogio?.cancel();
    super.dispose();
  }

  Future<void> _carregar() async {
    try {
      final l = await Db.pixPublico();
      if (!mounted) return;
      setState(() {
        _pix = l;
        _erro = null;
      });
    } catch (e) {
      // sem internet: não deixa na tela um PIX que já pode ter fechado
      if (mounted) setState(() => _erro = e);
    }
  }

  void _copiar(String texto, String msg) {
    Clipboard.setData(ClipboardData(text: texto));
    mostrarMsg(context, msg);
  }

  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('Ofertar')), body: _corpo());

  Widget _corpo() {
    if (_erro != null) {
      return ErroView(
          mensagem: '$_erro',
          onTentar: () {
            setState(() => _erro = null);
            _carregar();
          });
    }
    final todos = _pix;
    if (todos == null) return const Carregando();
    if (todos.isEmpty) {
      return const Vazio(texto: 'Nenhum PIX aberto no momento.', icone: Icons.qr_code_2);
    }
    final abertos = todos.where((p) => p.aberto).toList();
    final fechados = todos.where((p) => !p.aberto).toList();
    // Com vários abertos, a pessoa escolhe; se o escolhido fechar, avisa em vez de trocar de grupo sozinho.
    Pix? atual;
    for (final p in abertos) {
      if (p.id == _escolhido?.id) atual = p;
    }
    final fechou = _escolhido != null && atual == null;
    if (_escolhido == null && abertos.length == 1) atual = abertos.first;

    return Centralizado(
      max: 480,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const ExcludeSemantics(child: Icon(Icons.volunteer_activism, size: 44, color: Cores.dourado)),
          const SizedBox(height: 8),
          const Text(
            '"Cada um contribua segundo propôs no seu coração; não com tristeza, ou por necessidade; '
            'porque Deus ama ao que dá com alegria."',
            textAlign: TextAlign.center,
            style: TextStyle(fontStyle: FontStyle.italic, fontSize: 15),
          ),
          const SizedBox(height: 4),
          const Text('2 Coríntios 9:7', textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)),
          const SizedBox(height: 20),
          if (fechou)
            Container(
              padding: const EdgeInsets.all(14),
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(color: const Color(0xFFFFF3D6), borderRadius: BorderRadius.circular(12)),
              child: Text('O PIX "${_escolhido!.nome}" fechou.${abertos.isEmpty ? '' : ' Se quiser, escolha outro abaixo.'}',
                  textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
          if (abertos.length > 1 || (fechou && abertos.isNotEmpty)) ...[
            const Text('Para quem é a oferta?',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
              for (final p in abertos)
                ChoiceChip(
                  label: Text(p.nome),
                  selected: p.id == atual?.id,
                  selectedColor: Cores.principal,
                  checkmarkColor: Colors.white,
                  labelStyle: TextStyle(
                      fontSize: 15, color: p.id == atual?.id ? Colors.white : Cores.principal, fontWeight: FontWeight.w600),
                  onSelected: (_) => setState(() => _escolhido = p),
                ),
            ]),
            const SizedBox(height: 14),
          ],
          if (atual != null) ..._cartao(atual) else if (abertos.isEmpty)
            const Vazio(texto: 'Nenhum PIX aberto no momento.', icone: Icons.lock_clock),
          if (fechados.isNotEmpty) ...[
            const SizedBox(height: 18),
            const Text('Fechados agora', style: TextStyle(fontWeight: FontWeight.w700, color: Colors.black54)),
            const SizedBox(height: 6),
            for (final p in fechados)
              Card(
                color: const Color(0xFFECEEF2),
                elevation: 0,
                child: ListTile(
                  leading: const Icon(Icons.lock_clock, color: Colors.black45),
                  title: Text(p.nome),
                  subtitle: Text('Abre ${p.quando}'),
                ),
              ),
          ],
        ],
      ),
    );
  }

  List<Widget> _cartao(Pix p) => [
        Card(
          color: Colors.white,
          surfaceTintColor: Colors.white,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(children: [
              Text('Oferta · ${p.nome}',
                  textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              if (p.modo != 'sempre')
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('Aberto até ${horaCurta(p.horaFim)}',
                      style: const TextStyle(color: Color(0xFF15803D), fontWeight: FontWeight.w600)),
                ),
              const SizedBox(height: 16),
              Semantics(
                label: 'QR Code PIX ${p.nome}. Se não puder escanear, use o botão Copiar chave PIX abaixo.',
                image: true,
                child: ExcludeSemantics(child: QrImageView(data: p.copiaECola, size: 220, backgroundColor: Colors.white)),
              ),
              const SizedBox(height: 6),
              const Text('Escaneie com o app do seu banco', style: TextStyle(color: Colors.black54, fontSize: 12.5)),
              const Divider(height: 32),
              const Text('Chave PIX', style: TextStyle(color: Colors.black54)),
              const SizedBox(height: 2),
              SelectableText(p.chave,
                  textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: () => _copiar(p.chave, 'Chave PIX copiada! Cole no app do seu banco.'),
                icon: const Icon(Icons.copy),
                label: const Text('Copiar chave PIX'),
              ),
              TextButton.icon(
                onPressed: () => _copiar(p.copiaECola, 'Código PIX Copia e Cola copiado!'),
                icon: const Icon(Icons.content_paste, size: 18),
                label: const Text('Copiar código PIX "Copia e Cola"'),
              ),
              const SizedBox(height: 8),
              if (p.titular.isNotEmpty) Text('Titular: ${p.titular}', textAlign: TextAlign.center),
              if (p.banco.isNotEmpty) Text('Banco: ${p.banco}', textAlign: TextAlign.center),
            ]),
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFEFF4FB),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Cores.principal.withValues(alpha: 0.25)),
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.info_outline, color: Cores.principal),
            const SizedBox(width: 10),
            Expanded(
                child: Text(p.mensagem.isEmpty ? _orientacaoPadrao : p.mensagem,
                    style: const TextStyle(fontSize: 14, height: 1.4))),
          ]),
        ),
      ];
}
