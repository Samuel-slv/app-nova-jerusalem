import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config.dart';
import 'comum.dart';

/// O banco ainda não tem as funções desta tela?
bool faltaInstalar(Object e) => RegExp('PGRST20[0-5]|42P01').hasMatch('$e');

/// Passo único no Supabase: copia o comando certo e abre a página onde colar.
/// [arquivo] fica em supabase/migracoes; [pronto] é a frase que o Supabase mostra no fim.
Future<void> mostrarInstalacao(BuildContext context, String arquivo, String pronto) async {
  final sql = await rootBundle.loadString('supabase/migracoes/$arquivo');
  final projeto = Uri.parse(Config.supabaseUrl).host.split('.').first;
  if (!context.mounted) return;
  await showDialog(
    context: context,
    builder: (ctx) {
      var copiado = false;
      return StatefulBuilder(
        builder: (ctx, atualizar) => AlertDialog(
          title: const Text('Falta um passo no Supabase'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('Rode o comando mais novo para liberar esta opção. Faça no computador, se puder.'),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: sql));
                  atualizar(() => copiado = true);
                },
                icon: Icon(copiado ? Icons.check : Icons.copy),
                label: Text(copiado ? '1. Comando copiado' : '1. Copiar o comando'),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: copiado
                    ? () => abrirLink(ctx, 'https://supabase.com/dashboard/project/$projeto/sql/new')
                    : null,
                icon: const Icon(Icons.open_in_new),
                label: const Text('2. Abrir o Supabase'),
              ),
              const SizedBox(height: 14),
              Text('3. Cole na área em branco (Ctrl+V).\n'
                  '4. Clique em Run. Se abrir um aviso, confirme.\n'
                  '5. Espere aparecer "$pronto"\n'
                  '6. Volte aqui e tente de novo.'),
            ]),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fechar'))],
        ),
      );
    },
  );
}

/// Tela de "falta um passo" para quem está no painel
class FaltaInstalar extends StatelessWidget {
  final String arquivo;
  final String pronto;
  final VoidCallback tentarDeNovo;
  const FaltaInstalar(this.arquivo, this.pronto, this.tentarDeNovo, {super.key});

  @override
  Widget build(BuildContext context) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Vazio(texto: 'Falta um passo no Supabase para usar esta parte.', icone: Icons.build_outlined),
          FilledButton(onPressed: () => mostrarInstalacao(context, arquivo, pronto), child: const Text('Ver como fazer')),
          TextButton(onPressed: tentarDeNovo, child: const Text('Já fiz, tentar de novo')),
        ]),
      );
}
