import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Controle de acesso da liderança.
/// Só entra quem tem o e-mail na tabela "admins" (lista de acesso).
class Auth {
  static final isAdmin = ValueNotifier<bool>(false);
  static SupabaseClient get _c => Supabase.instance.client;

  static String? get emailAtual => _c.auth.currentUser?.email;

  /// Confere no banco se o usuário logado está na lista de acesso.
  static Future<void> verificar() async {
    if (_c.auth.currentUser == null) {
      isAdmin.value = false;
      return;
    }
    try {
      final r = await _c.rpc('is_admin').timeout(const Duration(seconds: 8));
      isAdmin.value = r == true;
    } catch (_) {
      isAdmin.value = false;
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
      return 'Este e-mail não está na lista de acesso da liderança.';
    }
    return null;
  }

  /// Primeiro acesso: a pessoa já foi incluída na lista e cria a própria senha.
  static Future<String?> primeiroAcesso(String email, String senha) async {
    final e = email.trim().toLowerCase();
    try {
      final autorizado = await _c.rpc('email_autorizado', params: {'p_email': e});
      if (autorizado != true) {
        return 'Este e-mail não está na lista de acesso. Peça ao pastor para incluir você.';
      }
      final r = await _c.auth.signUp(email: e, password: senha);
      if (r.session == null) {
        return 'Conta criada, mas o Supabase está pedindo confirmação por e-mail. '
            'Peça a quem configurou o app para desligar "Confirm email" no Supabase.';
      }
    } on AuthException catch (err) {
      final m = err.message.toLowerCase();
      if (m.contains('already') || m.contains('registered') || m.contains('exists')) {
        return 'Este e-mail já tem senha. Use o botão "Entrar".';
      }
      if (m.contains('password')) return 'A senha precisa ter pelo menos 6 caracteres.';
      return err.message;
    } catch (err) {
      return 'Não foi possível criar o acesso. ($err)';
    }
    await verificar();
    return isAdmin.value ? null : 'Acesso não liberado. Fale com o pastor.';
  }

  static Future<void> sair() async {
    try {
      await _c.auth.signOut();
    } catch (_) {}
    isAdmin.value = false;
  }
}
