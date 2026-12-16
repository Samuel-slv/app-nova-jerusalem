import 'package:flutter/material.dart';

import '../../recursos.dart';
import '../../services/auth.dart';
import '../../theme.dart';
import '../../widgets/comum.dart';
import '../agenda_screen.dart';
import '../horarios_screen.dart';
import '../ministerios_screen.dart';
import 'atividades_admin.dart';
import 'categorias_admin.dart';
import 'config_admin.dart';
import 'cultos_semana_admin.dart';
import 'equipe_admin.dart';
import 'mfa_screen.dart';
import 'pedidos_admin.dart';
import 'pix_admin.dart';
import 'recorrencias_admin.dart';

/// Área da Liderança: o centro de gerenciamento do site.
/// Tudo o que é cadastrado aqui aparece sozinho na parte pública (membros só consultam).
class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});
  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  int _alertas = 0; // alertas não lidos (só o administrador principal vê)
  int _alertasPix = 0;

  @override
  void initState() {
    super.initState();
    Auth.isPrincipal.addListener(_contarAlertas);
    _contarAlertas();
  }

  @override
  void dispose() {
    Auth.isPrincipal.removeListener(_contarAlertas);
    super.dispose();
  }

  Future<void> _contarAlertas() async {
    if (!Auth.isPrincipal.value) {
      if (mounted) {
        setState(() {
          _alertas = 0;
          _alertasPix = 0;
        });
      }
      return;
    }
    try {
      final (total, pix) = await AtividadesDb.contarNaoLidos();
      if (mounted) {
        setState(() {
          _alertas = total;
          _alertasPix = pix;
        });
      }
    } catch (e) {
      debugPrint('contarAlertas: $e');
    }
  }

  Future<void> _abrirAtividades() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const AtividadesAdmin()));
    _contarAlertas();
  }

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
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            Container(
              margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Cores.azulEscuro, Cores.azul]),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(children: [
                const Icon(Icons.admin_panel_settings, color: Cores.dourado, size: 34),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Painel de gerenciamento',
                        style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
                    Text('Conectado como ${Auth.emailAtual ?? ''}',
                        style: const TextStyle(color: Colors.white70, fontSize: 13)),
                  ]),
                ),
              ]),
            ),
            // Alerta de PIX não lido: aviso em destaque para o administrador principal
            if (_alertasPix > 0)
              Container(
                margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFDECEA),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFC62828)),
                ),
                child: Row(children: [
                  const Icon(Icons.warning_amber_rounded, color: Color(0xFFC62828)),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text('Atenção: houve alteração (ou tentativa de alteração) nos dados do PIX. Confira.',
                        style: TextStyle(color: Color(0xFF8B1A1A), fontWeight: FontWeight.w600)),
                  ),
                  TextButton(onPressed: _abrirAtividades, child: const Text('Ver')),
                ]),
              ),
            const Secao('Programação'),
            item(Icons.calendar_month, 'Agenda e eventos', 'Novo evento, editar e excluir — aparece na agenda e nos destaques',
                () => abrir(const AgendaScreen(gerenciar: true))),
            item(Icons.church_outlined, 'Cultos da semana', 'Publicar e confirmar a programação da semana',
                () => abrir(const CultosSemanaAdmin())),
            item(Icons.event_repeat, 'Programações recorrentes', 'Agenda automática: semanal, quinzenal, 1º domingo...',
                () => abrir(const RecorrenciasAdmin())),
            item(Icons.access_time, 'Horários dos cultos', 'Quadro fixo de horários da semana',
                () => abrir(const HorariosScreen(gerenciar: true))),
            item(Icons.palette_outlined, 'Tipos de evento e cores', 'Culto geral, ceia, senhoras, jovens...',
                () => abrir(const CategoriasAdmin())),
            if (pixAtivo) ...[
              // PIX desligado por enquanto (lib/recursos.dart)
              const Secao('Ofertas'),
              item(Icons.qr_code_2, 'Ofertas (PIX)', 'QR Code, chave PIX, titular e orientação',
                  () => abrir(const PixAdmin()), cor: const Color(0xFF15803D)),
            ],
            const Secao('Cuidado pastoral'),
            item(Icons.front_hand_outlined, 'Pedidos de oração', 'Abertos e encerrados, contatos e mural',
                () => abrir(const PedidosAdmin()), cor: const Color(0xFFC62828)),
            const Secao('Igreja'),
            item(Icons.groups_outlined, 'Ministérios', 'Cadastrar, editar e excluir',
                () => abrir(const MinisteriosScreen(gerenciar: true))),
            item(Icons.info_outline, 'Dados da igreja', 'Endereço, contatos, redes sociais, dados legais e mural',
                () => abrir(const ConfigAdmin())),
            const Secao('Acesso'),
            // Só o administrador principal vê e gerencia a Lista de acesso (o banco também bloqueia)
            ValueListenableBuilder<bool>(
              valueListenable: Auth.isPrincipal,
              builder: (_, principal, __) => principal
                  ? item(Icons.verified_user_outlined, 'Lista de acesso',
                      'Quem pode entrar nesta área (só o administrador principal)',
                      () => abrir(const EquipeAdmin()), cor: const Color(0xFF8A6A00))
                  : const SizedBox.shrink(),
            ),
            // Registro de atividades, alertas e segurança: só o administrador principal
            ValueListenableBuilder<bool>(
              valueListenable: Auth.isPrincipal,
              builder: (_, principal, __) => !principal
                  ? const SizedBox.shrink()
                  : Card(
                      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                      color: Colors.white,
                      surfaceTintColor: Colors.white,
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: const Color(0xFF8A6A00).withValues(alpha: 0.12),
                          child: const Icon(Icons.manage_search, color: Color(0xFF8A6A00)),
                        ),
                        title: const Text('Atividades e alertas', style: TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: const Text('Quem fez o quê, restaurar itens apagados e tentativas suspeitas'),
                        trailing: _alertas > 0
                            ? Badge(
                                label: Text('$_alertas'),
                                backgroundColor: const Color(0xFFC62828),
                                child: const Icon(Icons.notifications_active_outlined, color: Color(0xFFC62828)),
                              )
                            : const Icon(Icons.chevron_right),
                        onTap: _abrirAtividades,
                      ),
                    ),
            ),
            item(Icons.shield_outlined, 'Minha segurança',
                'Verificação em 2 etapas e sair de todos os aparelhos',
                () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SegurancaContaScreen())),
                cor: const Color(0xFF1B5E20)),
            item(Icons.privacy_tip_outlined, 'Privacidade e termos', 'O que o site informa às pessoas (LGPD)',
                () => Navigator.pushNamed(context, '/privacidade'), cor: Colors.black54),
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
            Center(
              child: TextButton.icon(
                onPressed: () async {
                  if (!await confirmar(
                      context,
                      'Excluir a sua conta? Seu e-mail sai da lista de acesso e o seu login é apagado. '
                      'Isso não pode ser desfeito.',
                      sim: 'Excluir conta')) {
                    return;
                  }
                  final erro = await Auth.excluirMinhaConta();
                  if (!context.mounted) return;
                  if (erro != null) {
                    mostrarMsg(context, erro);
                  } else {
                    mostrarMsg(context, 'Conta excluída.');
                    Navigator.pop(context);
                  }
                },
                icon: const Icon(Icons.person_off_outlined, color: Color(0xFFC62828)),
                label: const Text('Excluir minha conta', style: TextStyle(color: Color(0xFFC62828))),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
