import 'package:flutter/material.dart';

import '../../services/auth.dart';
import '../../theme.dart';
import '../../widgets/comum.dart';
import '../agenda_screen.dart';
import '../horarios_screen.dart';
import '../ministerios_screen.dart';
import 'categorias_admin.dart';
import 'config_admin.dart';
import 'equipe_admin.dart';
import 'pedidos_admin.dart';

class AdminScreen extends StatelessWidget {
  const AdminScreen({super.key});

  @override
  Widget build(BuildContext context) {
    void abrir(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));

    Widget item(IconData i, String t, String s, VoidCallback onTap, {Color? cor}) => Card(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          color: Colors.white,
          surfaceTintColor: Colors.white,
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: (cor ?? Cores.azul).withValues(alpha: 0.12),
              child: Icon(i, color: cor ?? Cores.azul),
            ),
            title: Text(t, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(s),
            trailing: const Icon(Icons.chevron_right),
            onTap: onTap,
          ),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Área da Liderança')),
      body: Centralizado(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 12),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text('Conectado como ${Auth.emailAtual ?? ''}', style: const TextStyle(color: Colors.black54)),
            ),
            item(Icons.front_hand_outlined, 'Pedidos de oração', 'Públicos e privados, contatos e atendimento',
                () => abrir(const PedidosAdmin()), cor: Colors.red),
            item(Icons.calendar_month, 'Agenda do Campo', 'Marcar cultos e eventos no calendário',
                () => abrir(const AgendaScreen())),
            item(Icons.palette_outlined, 'Tipos de evento e cores', 'Culto geral, ceia, senhoras, jovens...',
                () => abrir(const CategoriasAdmin())),
            item(Icons.access_time, 'Horário dos cultos', 'Cultos fixos da semana', () => abrir(const HorariosScreen())),
            item(Icons.groups_outlined, 'Ministérios', 'Cadastrar e editar ministérios',
                () => abrir(const MinisteriosScreen())),
            item(Icons.church_outlined, 'Dados da igreja e PIX', 'Endereço, contatos, redes sociais e chave PIX',
                () => abrir(const ConfigAdmin())),
            item(Icons.verified_user_outlined, 'Lista de acesso', 'Quem pode entrar nesta área',
                () => abrir(const EquipeAdmin()), cor: Cores.dourado),
            const SizedBox(height: 16),
            Center(
              child: TextButton.icon(
                onPressed: () async {
                  await Auth.sair();
                  if (context.mounted) Navigator.pop(context);
                },
                icon: const Icon(Icons.logout),
                label: const Text('Sair da área da liderança'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
