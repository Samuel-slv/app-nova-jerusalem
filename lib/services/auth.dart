import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'turnstile.dart';

/// Situação do acesso de quem está logado (vem do banco: função meu_acesso()).
class MeuAcesso {
  final bool naLista;
  final bool ativado;
  final bool principal;
  final bool dono;

  /// A liderança exige a verificação em 2 etapas (configuração do administrador principal)
  final bool precisaMfa;

  /// A pessoa já cadastrou o autenticador
  final bool temFatorMfa;

  /// Nível do login atual: 'aal1' (só senha) ou 'aal2' (senha + código do autenticador)
  final String aal;

  /// O banco já libera a Área da Liderança (is_admin)
  final bool liberado;

  const MeuAcesso({
    required this.naLista,
    required this.ativado,
    required this.principal,
    required this.dono,
    required this.precisaMfa,
    required this.temFatorMfa,
    required this.aal,
    required this.liberado,
  });

  bool get aal2 => aal == 'aal2';

  factory MeuAcesso.de(Map<String, dynamic> m) {
    bool b(String k) => m[k] == true;
    return MeuAcesso(
      naLista: b('na_lista'),
      ativado: b('ativado'),
      principal: b('principal'),
      dono: b('dono'),
      precisaMfa: b('precisa_mfa'),
      temFatorMfa: b('tem_fator_mfa'),
      aal: (m['aal'] as String?) ?? 'aal1',
      liberado: b('liberado'),
    );
  }
}

/// O que falta depois de digitar e-mail e senha
enum PassoAcesso { painel, codigoMfa, cadastrarMfa, oferecerMfa, semAcesso, erro }

/// Dados para cadastrar o autenticador (QR Code)
class CadastroMfa {
  final String fatorId;
  final String uri;
  final String segredo;
  const CadastroMfa({required this.fatorId, required this.uri, required this.segredo});
}

/// Controle de acesso da liderança.
/// Só entra quem está na Lista de acesso, ativou com o código de convite (o acesso fica ligado
/// à CONTA, não ao e-mail) e, quando exigido, confirmou o código do autenticador.
class Auth {
  static final isAdmin = ValueNotifier<bool>(false);

  /// Administrador principal: o único que gerencia a Lista de acesso
  static final isPrincipal = ValueNotifier<bool>(false);

  /// Dono do sistema: ninguém o remove pelo app
  static final isDono = ValueNotifier<bool>(false);

  /// Última leitura de meu_acesso()
  static MeuAcesso? acesso;

  static SupabaseClient get _c => Supabase.instance.client;

  static String? get emailAtual => _c.auth.currentUser?.email;

  static bool get logado => _c.auth.currentUser != null;

  static const _tempo = Duration(seconds: 10);

  /// Nível do login atual lido do próprio token ('aal1' ou 'aal2').
  static String get aalDoToken {
    final t = _c.auth.currentSession?.accessToken;
    if (t == null) return 'aal1';
    try {
      final partes = t.split('.');
      if (partes.length < 2) return 'aal1';
      final m = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(partes[1]))));
      if (m is Map && m['aal'] is String) return m['aal'] as String;
    } catch (_) {}
    return 'aal1';
  }

  static void limpar() {
    acesso = null;
    isAdmin.value = false;
    isPrincipal.value = false;
    isDono.value = false;
  }

  /// Pergunta ao banco como está o acesso de quem está logado.
  static Future<MeuAcesso?> meuAcesso() async {
    if (_c.auth.currentUser == null) return null;
    try {
      final r = await _c.rpc('meu_acesso').timeout(_tempo);
      if (r is Map) return MeuAcesso.de(Map<String, dynamic>.from(r));
      return null;
    } on PostgrestException catch (e) {
      // Banco ainda sem a função nova (atualização pela metade): usa as funções antigas
      if (e.code == 'PGRST202' || e.code == '42883') {
        final adm = await _c.rpc('is_admin').timeout(_tempo) == true;
        final pri = adm && await _c.rpc('is_principal').timeout(_tempo) == true;
        return MeuAcesso(
          naLista: adm,
          ativado: adm,
          principal: pri,
          dono: false,
          precisaMfa: false,
          temFatorMfa: false,
          aal: aalDoToken,
          liberado: adm,
        );
      }
      rethrow;
    }
  }

  /// Confere no banco se o usuário logado está liberado.
  static Future<void> verificar() async {
    if (_c.auth.currentUser == null) {
      limpar();
      return;
    }
    try {
      final a = await meuAcesso();
      acesso = a;
      isAdmin.value = a?.liberado == true;
      isPrincipal.value = isAdmin.value && a?.principal == true;
      isDono.value = isAdmin.value && a?.dono == true;
    } catch (_) {
      limpar();
    }
  }

  /// Depois do login: decide a próxima tela.
  static Future<PassoAcesso> proximoPasso() async {
    if (_c.auth.currentUser == null) return PassoAcesso.semAcesso;
    MeuAcesso? a;
    try {
      a = await meuAcesso();
    } catch (_) {
      limpar();
      return PassoAcesso.erro;
    }
    acesso = a;
    isAdmin.value = a?.liberado == true;
    isPrincipal.value = isAdmin.value && a?.principal == true;
    isDono.value = isAdmin.value && a?.dono == true;
    if (a == null || !a.ativado) return PassoAcesso.semAcesso;
    if (a.temFatorMfa && !a.aal2) return PassoAcesso.codigoMfa;
    if (!a.temFatorMfa && a.precisaMfa) return PassoAcesso.cadastrarMfa;
    if (!a.liberado) return PassoAcesso.semAcesso;
    if (!a.temFatorMfa) return PassoAcesso.oferecerMfa;
    return PassoAcesso.painel;
  }

  /// Regra da senha nova: 12+ caracteres, com letras e números. Devolve o erro ou null.
  static String? validarSenhaNova(String senha) {
    if (senha.length < 12) return 'A senha precisa ter pelo menos 12 caracteres.';
    if (!RegExp(r'[A-Za-zÀ-ÿ]').hasMatch(senha) || !RegExp(r'[0-9]').hasMatch(senha)) {
      return 'A senha precisa ter letras e números.';
    }
    return null;
  }

  static String _erroDeAuth(AuthException e, {String padrao = 'Não foi possível concluir. Tente de novo.'}) {
    final m = e.message.toLowerCase();
    if (m.contains('captcha')) return 'Não foi possível confirmar que você não é um robô. Tente de novo.';
    if (e.statusCode == '429' || m.contains('rate') || m.contains('too many')) {
      return 'Muitas tentativas seguidas. Espere alguns minutos e tente de novo.';
    }
    if (m.contains('invalid login') || m.contains('invalid credentials')) return 'E-mail ou senha incorretos.';
    if (m.contains('weak') || (m.contains('password') && (m.contains('least') || m.contains('characters')))) {
      return 'Senha fraca. Use pelo menos 12 caracteres, com letras e números.';
    }
    return padrao;
  }

  /// "Entrar": e-mail e senha. Depois chame [proximoPasso].
  static Future<String?> entrar(String email, String senha) async {
    try {
      final token = await obterTokenTurnstile();
      await _c.auth.signInWithPassword(
          email: email.trim().toLowerCase(), password: senha, captchaToken: token);
    } on AuthException catch (e) {
      return _erroDeAuth(e, padrao: 'E-mail ou senha incorretos.');
    } catch (_) {
      return 'Não foi possível entrar. Verifique a internet e tente de novo.';
    }
    return null;
  }

  /// Primeiro acesso: a pessoa foi incluída na lista e recebeu um código de convite.
  /// Cria a senha (ou entra, se já criou) e ativa o acesso com o código. Depois chame [proximoPasso].
  static Future<String?> primeiroAcesso(String email, String senha, String codigo) async {
    final e = email.trim().toLowerCase();
    try {
      final r = await _c.auth.signUp(email: e, password: senha, captchaToken: await obterTokenTurnstile());
      if (r.session == null) {
        return 'O Supabase está pedindo confirmação por e-mail. Abra o e-mail que chegou, '
            'confirme e depois volte aqui em "Primeiro acesso".';
      }
    } on AuthException catch (err) {
      final m = err.message.toLowerCase();
      if (m.contains('already') || m.contains('registered') || m.contains('exists')) {
        // Já criou a senha antes: entra com ela para ativar o código
        try {
          await _c.auth.signInWithPassword(email: e, password: senha, captchaToken: await obterTokenTurnstile());
        } on AuthException catch (err2) {
          final m2 = err2.message.toLowerCase();
          if (m2.contains('invalid login') || m2.contains('invalid credentials')) {
            return 'Este e-mail já tem senha. Digite a senha que você criou '
                '(ou use "Esqueci minha senha" na aba Entrar).';
          }
          return _erroDeAuth(err2);
        }
      } else {
        return _erroDeAuth(err, padrao: 'Não foi possível criar o acesso. Tente de novo.');
      }
    } catch (_) {
      return 'Não foi possível criar o acesso. Verifique a internet.';
    }

    // Já está liberado (ex.: entrou de novo pelo Primeiro acesso)? Nada a ativar.
    final atual = await _lerAcessoSemErro();
    if (atual != null && atual.ativado) return null;

    if (codigo.trim().isEmpty) {
      await sair();
      return 'Sua senha foi criada. Agora volte em "Primeiro acesso" com o mesmo e-mail e senha e '
          'digite o código de convite que o administrador principal enviou.\n'
          'Primeiro administrador do app: peça a quem cuida do banco de dados para liberar o seu acesso '
          'e depois use "Entrar".';
    }
    try {
      final res = await _c.rpc('ativar_acesso', params: {'p_codigo': codigo.trim()}).timeout(_tempo);
      if (res != 'ok') {
        await sair();
        return 'Código de convite inválido, vencido ou bloqueado. Confira o e-mail e o código. '
            'Se não der certo, peça um código novo ao administrador principal.';
      }
    } catch (_) {
      await sair();
      return 'Não foi possível ativar o acesso. Verifique a internet e tente de novo.';
    }
    return null;
  }

  static Future<MeuAcesso?> _lerAcessoSemErro() async {
    try {
      return await meuAcesso();
    } catch (_) {
      return null;
    }
  }

  // ------------------------------------------------------------ verificação em 2 etapas (TOTP)

  /// Autenticadores (TOTP) já confirmados desta conta
  static Future<List<Factor>> fatoresVerificados() async {
    final r = await _c.auth.mfa.listFactors();
    return r.all
        .where((f) => f.factorType == FactorType.totp && f.status == FactorStatus.verified)
        .toList();
  }

  /// Começa o cadastro do autenticador: devolve o QR Code (uri otpauth://) e o segredo.
  static Future<CadastroMfa> iniciarCadastroMfa() async {
    // Cadastros que ficaram pela metade atrapalham um novo: remove
    final lista = await _c.auth.mfa.listFactors();
    for (final f in lista.all) {
      if (f.status != FactorStatus.verified) {
        try {
          await _c.auth.mfa.unenroll(f.id);
        } catch (_) {}
      }
    }
    final r = await _c.auth.mfa.enroll(issuer: 'Nova Jerusalém', friendlyName: 'Nova Jerusalém');
    final TOTPEnrollment? totp = r.totp;
    if (totp == null) throw Exception('cadastro sem QR Code');
    return CadastroMfa(fatorId: r.id, uri: totp.uri, segredo: totp.secret);
  }

  static String _limparCodigo(String codigo) => codigo.replaceAll(RegExp(r'[^0-9]'), '');

  static Future<String?> _desafiarEVerificar(String fatorId, String codigo) async {
    final c = _limparCodigo(codigo);
    if (c.length != 6) return 'Digite os 6 números que aparecem no app autenticador.';
    try {
      final desafio = await _c.auth.mfa.challenge(factorId: fatorId);
      await _c.auth.mfa.verify(factorId: fatorId, challengeId: desafio.id, code: c);
    } on AuthException catch (e) {
      final m = e.message.toLowerCase();
      if (e.statusCode == '429' || m.contains('rate') || m.contains('too many')) {
        return 'Muitas tentativas seguidas. Espere alguns minutos e tente de novo.';
      }
      return 'Código incorreto ou vencido. Digite o código que aparece agora no app autenticador '
          '(confira se a hora do celular está certa).';
    } catch (_) {
      return 'Não foi possível conferir o código. Verifique a internet e tente de novo.';
    }
    await verificar();
    return null;
  }

  /// Confirma o cadastro do autenticador com o primeiro código.
  static Future<String?> confirmarCadastroMfa(String fatorId, String codigo) =>
      _desafiarEVerificar(fatorId, codigo);

  /// Login: confirma o código do autenticador já cadastrado.
  static Future<String?> verificarCodigoMfa(String codigo) async {
    List<Factor> fatores;
    try {
      fatores = await fatoresVerificados();
    } catch (_) {
      return 'Não foi possível conferir o código. Verifique a internet e tente de novo.';
    }
    if (fatores.isEmpty) return 'Nenhum autenticador cadastrado nesta conta.';
    return _desafiarEVerificar(fatores.first.id, codigo);
  }

  /// Para trocar a senha com autenticador cadastrado, o Supabase pede o login completo (aal2).
  static Future<bool> precisaCodigoParaTrocarSenha() async {
    if (aalDoToken == 'aal2') return false;
    try {
      return (await fatoresVerificados()).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  // ------------------------------------------------------------ lista de acesso / configuração

  /// Liga ou desliga "exigir verificação em 2 etapas" (só principal com aal2).
  static Future<String?> definirExigirMfa(bool exigir) async {
    try {
      await _c.rpc('definir_exigir_mfa', params: {'p_exigir': exigir}).timeout(_tempo);
    } catch (e) {
      if ('$e'.contains('verificação em 2 etapas')) {
        return 'Só o administrador principal, entrando com o código do autenticador, pode mudar isso.';
      }
      return 'Não foi possível salvar. Verifique a internet e tente de novo.';
    }
    await verificar();
    return null;
  }

  // ------------------------------------------------------------ conta

  static Future<String?> excluirMinhaConta() async {
    try {
      await _c.rpc('excluir_minha_conta');
    } catch (e) {
      final m = '$e';
      if (m.contains('dono do sistema')) {
        return 'Você é o dono do sistema. A sua conta só pode ser excluída por quem cuida do banco de dados.';
      }
      if (m.contains('último administrador principal')) {
        return 'Você é o único administrador principal. Torne outra pessoa principal (Lista de acesso) '
            'antes de excluir a sua conta.';
      }
      if (m.contains('último administrador')) {
        return 'Você é o único administrador ativo. Dê acesso a outra pessoa antes de excluir a sua conta.';
      }
      return 'Não foi possível excluir a conta. Verifique a internet e tente de novo.';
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
      await _c.auth.resetPasswordForEmail(email.trim().toLowerCase(),
          redirectTo: volta, captchaToken: await obterTokenTurnstile());
      return null;
    } on AuthException catch (e) {
      final m = e.message.toLowerCase();
      if (m.contains('not authorized')) {
        return 'O envio de e-mails ainda não está liberado para este endereço. '
            'Fale com o administrador principal.';
      }
      return _erroDeAuth(e, padrao: 'Não foi possível enviar o e-mail. Tente de novo mais tarde.');
    } catch (e) {
      return 'Não foi possível enviar o e-mail. Verifique a internet.';
    }
  }

  /// Chegou pelo link do e-mail de redefinição?
  static bool get veioDoLinkDeRedefinicao =>
      Uri.base.queryParameters['redefinir'] == '1' && Uri.base.queryParameters.containsKey('code');

  /// Salva a senha nova e desconecta os OUTROS aparelhos (este continua).
  static Future<String?> salvarNovaSenha(String senha) async {
    final regra = validarSenhaNova(senha);
    if (regra != null) return regra;
    try {
      await _c.auth.updateUser(UserAttributes(password: senha));
    } on AuthException catch (e) {
      final m = e.message.toLowerCase();
      if (m.contains('different') || m.contains('same')) return 'A senha nova precisa ser diferente da antiga.';
      if (m.contains('aal2') || m.contains('aal')) {
        return 'Confirme o código do autenticador antes de trocar a senha.';
      }
      if (m.contains('session') || m.contains('jwt') || m.contains('expired')) {
        return 'O link venceu. Peça um novo em "Esqueci minha senha".';
      }
      return _erroDeAuth(e, padrao: 'Não foi possível salvar a senha. Tente de novo.');
    } catch (e) {
      return 'Não foi possível salvar a senha. Verifique a internet.';
    }
    try {
      await _c.auth.signOut(scope: SignOutScope.others);
    } catch (_) {}
    await verificar();
    return null;
  }

  /// Sai só deste aparelho.
  static Future<void> sair() async {
    try {
      await _c.auth.signOut(scope: SignOutScope.local);
    } catch (_) {}
    limpar();
  }

  /// Sai de todos os aparelhos (celulares e computadores) onde esta conta estiver conectada.
  static Future<String?> sairDeTodosOsAparelhos() async {
    try {
      await _c.auth.signOut(scope: SignOutScope.global);
    } catch (_) {
      // mesmo se a internet falhar, sai deste aparelho
      await sair();
      return 'Você saiu deste aparelho, mas não foi possível avisar os outros. '
          'Entre de novo com internet e repita.';
    }
    limpar();
    return null;
  }
}
