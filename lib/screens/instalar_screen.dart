import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/pwa.dart';
import '../theme.dart';
import '../widgets/comum.dart';

/// Ensina a colocar o site na tela do celular, tablet ou computador e avisa que ainda não há aplicativo nas lojas.
class InstalarScreen extends StatefulWidget {
  const InstalarScreen({super.key});
  @override
  State<InstalarScreen> createState() => _InstalarScreenState();
}

class _InstalarScreenState extends State<InstalarScreen> {
  static const _iphone = [
    'Abra o site no Safari.',
    'Toque em Compartilhar (o quadrado com a seta para cima). Se ele não aparecer, toque antes nos três pontinhos •••.',
    'Role as opções e toque em "Adicionar à Tela de Início".',
    'Toque em "Adicionar".',
  ];
  static const _android = [
    'Abra o site no Chrome.',
    'Toque no menu ⋮ (três pontinhos, no canto de cima).',
    'Toque em "Instalar app" ou "Adicionar à tela inicial".',
    'Confirme.',
  ];

  static const _computador = [
    'Abra o site no Chrome ou no Edge.',
    'Clique no ícone de instalar, no fim da barra de endereço. Se não aparecer, abra o menu dos três pontinhos.',
    'Clique em "Instalar".',
  ];

  Future<void> _instalar() async {
    final r = await pwaInstalar();
    if (!mounted) return;
    setState(() {});
    if (r == 'accepted') mostrarMsg(context, 'Pronto! O ícone da Nova Jerusalém foi adicionado.');
    if (r == 'indisponivel') mostrarMsg(context, 'Não abriu a instalação. Siga os passos abaixo.');
  }

  Widget _passos(String titulo, IconData icone, List<String> passos) => Card(
        margin: const EdgeInsets.only(bottom: 14),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(icone, color: Cores.principal),
              const SizedBox(width: 10),
              Text(titulo, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            ]),
            const SizedBox(height: 12),
            for (final (i, p) in passos.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  CircleAvatar(
                    radius: 13,
                    backgroundColor: Cores.principal,
                    child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontSize: 13)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(p, style: const TextStyle(fontSize: 16, height: 1.4))),
                ]),
              ),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final info = kIsWeb ? pwaInfo() : null;
    final iphone = _passos('No iPhone ou iPad', Icons.phone_iphone, _iphone);
    final android = _passos('No celular ou tablet Android', Icons.phone_android, _android);
    final computador = _passos('No computador', Icons.computer, _computador);
    return Scaffold(
      appBar: AppBar(title: const Text('Instalar o site na tela')),
      body: Centralizado(
        max: 560,
        child: ListView(padding: const EdgeInsets.all(20), children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF3D6),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Cores.dourado),
            ),
            child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.info_outline, color: Color(0xFF8A6A00)),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                    'Ainda não temos aplicativo na App Store nem na Play Store. '
                    'Mas você pode colocar o site na tela do celular, do tablet ou do computador: o ícone fica junto dos outros aplicativos.',
                    style: TextStyle(fontSize: 16, height: 1.4)),
              ),
            ]),
          ),
          const SizedBox(height: 18),
          if (info?.instalado ?? false)
            const Padding(
              padding: EdgeInsets.only(bottom: 18),
              child: Text('Neste aparelho o site já está instalado. ✓',
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            )
          else if (info?.podePrompt ?? false)
            Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: FilledButton.icon(
                  onPressed: _instalar,
                  icon: const Icon(Icons.install_mobile),
                  label: const Text('Instalar neste aparelho')),
            ),
          // primeiro o aparelho de quem está vendo; no outro, a pessoa pode ensinar alguém
          if (info?.android ?? false) ...[android, iphone] else ...[iphone, android],
          computador,
          OutlinedButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: Uri.base.origin));
                mostrarMsg(context, 'Endereço copiado! Cole no WhatsApp.');
              },
              icon: const Icon(Icons.copy, size: 18),
              label: const Text('Copiar o endereço do site')),
        ]),
      ),
    );
  }
}
