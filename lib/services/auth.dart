import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';

/// Controle de acesso da liderança.
/// Só entra quem está na tabela "admins" (lista de acesso): o administrador principal com o e-mail,
/// os outros com o nome de usuário.
class Auth {
  static final isAdmin = ValueNotifier<bool>(false);

  /// Administrador principal: o único que gerencia a Lista de acesso
  static final isPrincipal = ValueNotifier<bool>(false);

  /// Abas liberadas para quem entrou. null = o banco ainda não tem permissões por aba (pode todas).
  static final permissoes = ValueNotifier<Set<String>?>(null);

  /// Pode mexer nesta aba? Áreas: agenda, horarios, pix, ministerios, igreja, pedidos (o banco confere também)
  static bool pode(String area) => isPrincipal.value || (permissoes.value?.contains(area) ?? true);

  /// Busca as permissões de novo (o principal pode ter mudado); sem internet, mantém as que já tinha.
  static Future<void> atualizarPermissoes() async {
    try {
      final r = await _c.rpc('minhas_permissoes').timeout(const Duration(seconds: 8));
      permissoes.value = Set<String>.from(r as List);
    } on PostgrestException catch (e) {
      if (e.code == 'PGRST202') permissoes.value = null;
    } catch (_) {}
  }

  /// Apaga o login que as versões antigas do site deixavam guardado no aparelho
  static Future<void> esquecerLoginAntigo() async {
    try {
      final g = SharedPreferencesLocalStorage(
          persistSessionKey: 'sb-${Uri.parse(Config.supabaseUrl).host.split('.').first}-auth-token');
      await g.initialize();
      await g.removePersistedSession();
    } catch (_) {}
  }

  static SupabaseClient get _c => Supabase.instance.client;

  static String? get emailAtual => _c.auth.currentUser?.email;

  /// Confere no banco se o usuário logado está na lista de acesso.
  static Future<void> verificar() async {
    if (_c.auth.currentUser == null) {
      isAdmin.value = false;
      isPrincipal.value = false;
      return;
    }
    try {
      final r = await _c.rpc('is_admin').timeout(const Duration(seconds: 8));
      isAdmin.value = r == true;
      final p = isAdmin.value ? await _c.rpc('is_principal').timeout(const Duration(seconds: 8)) : false;
      isPrincipal.value = p == true;
      if (isAdmin.value) {
        permissoes.value = const {}; // até o banco responder, nada além do que for confirmado
        await atualizarPermissoes();
      }
    } catch (_) {
      isAdmin.value = false;
      isPrincipal.value = false;
    }
  }

  /// Endereço interno de quem entra com nome de usuário (nunca recebe e-mail; igual ao do banco)
  static const _dominioUsuario = '@usuario.novajerusalem.invalid';

  /// Nome mostrado na tela: o usuário (carol.cruz) ou o e-mail do administrador principal
  static String? get nomeAtual => emailAtual?.replaceAll(_dominioUsuario, '');

  /// Dono: o administrador principal que entra com e-mail. Só ele dá ou tira o nível de principal.
  static bool get ehDono => isPrincipal.value && !(emailAtual ?? _dominioUsuario).endsWith(_dominioUsuario);

  /// "Carol  Cruz" -> "carol.cruz" (igual a normalizar_usuario no banco)
  static String normalizarUsuario(String s) {
    const de = 'áàâãäéèêëíìîïóòôõöúùûüçñ', para = 'aaaaaeeeeiiiiooooouuuucn';
    final t = s.toLowerCase().split('').map((c) {
      final i = de.indexOf(c);
      return i < 0 ? c : para[i];
    }).join();
    return t.replaceAll(RegExp('[^a-z0-9]+'), '.').replaceAll(RegExp(r'^\.+|\.+$'), '');
  }

  /// Devolvido por [entrar] quando a pessoa ainda está com a senha inicial: falta criar a dela.
  static const precisaCriarSenha = 'precisa_criar_senha';

  /// Entra com e-mail (administrador principal) ou nome de usuário (os outros).
  static Future<String?> entrar(String login, String senha) async {
    final l = login.trim();
    final email = l.contains('@') ? l.toLowerCase() : '${normalizarUsuario(l)}$_dominioUsuario';
    try {
      await _c.auth.signInWithPassword(email: email, password: senha);
    } on AuthRetryableFetchException {
      return 'Não foi possível entrar. Verifique a internet.';
    } on AuthException catch (e) {
      if (e.statusCode == '429') return 'Muitas tentativas seguidas. Espere alguns minutos e tente de novo.';
      return 'Usuário ou senha incorretos.';
    } catch (e) {
      return 'Não foi possível entrar. Verifique a internet.';
    }
    if (!l.contains('@')) {
      try {
        final s = await _c.rpc('minha_situacao');
        if (s == 'trocar_senha') return precisaCriarSenha;
        if (s == 'desligado') {
          await sair();
          return 'O seu acesso está desligado no momento. Fale com o administrador pelo WhatsApp.';
        }
        if (s == 'senha_vencida') {
          await sair();
          return 'A senha inicial venceu. Peça uma nova ao administrador pelo WhatsApp.';
        }
      } catch (_) {
        await sair();
        return 'Não foi possível entrar. Tente de novo.';
      }
    }
    await verificar();
    if (!isAdmin.value) {
      await sair();
      return 'Acesso não liberado. Fale com o administrador pelo WhatsApp.';
    }
    return null;
  }

  /// Primeiro login com a senha inicial: cria a senha da pessoa e libera o painel (o banco confere tudo).
  static Future<String?> criarMinhaSenha(String senha) async {
    try {
      switch (await _c.rpc('criar_minha_senha', params: {'p_senha': senha})) {
        case 'ok':
          break;
        case 'fraca':
          return 'Senha fácil demais. Use pelo menos 8 caracteres, misturando letras e números.';
        case 'senha_vencida':
          return 'A senha inicial venceu. Peça uma nova ao administrador pelo WhatsApp.';
        default:
          return 'Não foi possível criar a senha. Volte e entre de novo.';
      }
    } catch (_) {
      return 'Não foi possível salvar a senha. Verifique a internet.';
    }
    await verificar();
    return isAdmin.value ? null : 'Senha criada. Volte e entre com ela.';
  }

  /// "Esqueci minha senha": o Supabase manda um e-mail com o link para criar uma senha nova.
  /// O link volta para este mesmo site com ?redefinir=1 (endereço liberado no Supabase).
  static Future<String?> enviarRedefinicao(String email) async {
    final base = Uri.base;
    final volta = Uri(scheme: base.scheme, host: base.host, port: base.hasPort ? base.port : null,
            path: base.path, queryParameters: {'redefinir': '1'})
        .toString();
    try {
      await _c.auth.resetPasswordForEmail(email.trim().toLowerCase(), redirectTo: volta);
      return null;
    } on AuthException catch (e) {
      final m = e.message.toLowerCase();
      if (m.contains('rate') || m.contains('limit') || e.statusCode == '429') {
        return 'Muitos pedidos seguidos. Espere alguns minutos e tente de novo.';
      }
      if (m.contains('not authorized')) {
        return 'O envio de e-mails ainda não está liberado para este endereço. '
            'Fale com o administrador principal.';
      }
      return 'Não foi possível enviar o e-mail. (${e.message})';
    } catch (e) {
      return 'Não foi possível enviar o e-mail. Verifique a internet.';
    }
  }

  /// Chegou pelo link do e-mail de redefinição?
  static bool get veioDoLinkDeRedefinicao =>
      Uri.base.queryParameters['redefinir'] == '1' && Uri.base.queryParameters.containsKey('code');

  static Future<String?> salvarNovaSenha(String senha) async {
    try {
      await _c.auth.updateUser(UserAttributes(password: senha));
    } on AuthException catch (e) {
      final m = e.message.toLowerCase();
      if (m.contains('different') || m.contains('same')) return 'A senha nova precisa ser diferente da antiga.';
      if (m.contains('weak') || m.contains('password')) {
        return 'Senha fraca. Use pelo menos 8 caracteres, misturando letras e números.';
      }
      if (m.contains('session') || m.contains('jwt') || m.contains('expired')) {
        return 'O link venceu. Peça um novo em "Esqueci minha senha".';
      }
      return e.message;
    } catch (e) {
      return 'Não foi possível salvar a senha. Verifique a internet.';
    }
    await verificar();
    return null;
  }

  static Future<void> sair() async {
    try {
      await _c.auth.signOut();
    } catch (_) {}
    isAdmin.value = false;
    isPrincipal.value = false;
    permissoes.value = const {};
  }
}
