import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Controle de acesso da liderança.
/// Só entra quem tem o e-mail na tabela "admins" (lista de acesso).
class Auth {
  static final isAdmin = ValueNotifier<bool>(false);

  /// Administrador principal: o único que gerencia a Lista de acesso
  static final isPrincipal = ValueNotifier<bool>(false);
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
    } catch (_) {
      isAdmin.value = false;
      isPrincipal.value = false;
    }
  }

  static Future<String?> entrar(String email, String senha) async {
    try {
      await _c.auth.signInWithPassword(email: email.trim().toLowerCase(), password: senha);
    } on AuthException {
      return 'E-mail ou senha incorretos.';
    } catch (e) {
      return 'Não foi possível entrar. Verifique a internet. ($e)';
    }
    await verificar();
    if (!isAdmin.value) {
      await _c.auth.signOut();
      return 'Acesso não liberado. Se você recebeu um código de convite, use "Primeiro acesso".';
    }
    return null;
  }

  /// Primeiro acesso: a pessoa foi incluída na lista e recebeu um código de convite.
  /// Cria a senha (ou entra, se já criou) e ativa o acesso com o código.
  /// O primeiro administrador (cadastrado direto no banco) já vem ativado e não precisa de código.
  static Future<String?> primeiroAcesso(String email, String senha, String codigo) async {
    final e = email.trim().toLowerCase();
    try {
      final r = await _c.auth.signUp(email: e, password: senha);
      if (r.session == null) {
        return 'O Supabase está pedindo confirmação por e-mail. '
            'Peça a quem configurou o app para desligar "Confirm email" no Supabase.';
      }
    } on AuthException catch (err) {
      final m = err.message.toLowerCase();
      if (m.contains('already') || m.contains('registered') || m.contains('exists')) {
        // Já criou a senha antes: tenta entrar com ela para ativar o código
        try {
          await _c.auth.signInWithPassword(email: e, password: senha);
        } on AuthException {
          return 'Este e-mail já tem senha. Use "Entrar" ou digite a senha que você criou.';
        }
      } else if (m.contains('password')) {
        return 'Senha fraca. Use pelo menos 8 caracteres, misturando letras e números.';
      } else {
        return err.message;
      }
    } catch (err) {
      return 'Não foi possível criar o acesso. Verifique a internet.';
    }

    if (codigo.trim().isNotEmpty) {
      try {
        final res = await _c.rpc('ativar_acesso', params: {'p_codigo': codigo.trim()});
        switch (res) {
          case 'codigo_errado':
            await sair();
            return 'Código de convite incorreto.';
          case 'expirado':
            await sair();
            return 'O código venceu. Peça um novo código ao pastor.';
          case 'bloqueado':
            await sair();
            return 'Muitas tentativas erradas. Peça um novo código ao pastor.';
          case 'nao_listado':
            await sair();
            return 'Este e-mail não está na lista de acesso.';
        }
      } catch (_) {
        await sair();
        return 'Não foi possível ativar o acesso. Tente de novo.';
      }
    }
    await verificar();
    if (!isAdmin.value) {
      await sair();
      return 'Acesso ainda não ativado. Digite o código de convite que o pastor enviou.';
    }
    return null;
  }

  static Future<String?> excluirMinhaConta() async {
    try {
      await _c.rpc('excluir_minha_conta');
    } catch (e) {
      final m = '$e';
      if (m.contains('último administrador principal')) {
        return 'Você é o único administrador principal. Torne outra pessoa principal (Lista de acesso) '
            'antes de excluir a sua conta.';
      }
      if (m.contains('último administrador')) {
        return 'Você é o único administrador ativo. Dê acesso a outra pessoa antes de excluir a sua conta.';
      }
      return 'Não foi possível excluir a conta. ($e)';
    }
    await sair();
    return null;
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
  }
}
