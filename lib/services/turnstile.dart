/// Cloudflare Turnstile ("não sou robô") para o login e o pedido de oração.
///
///   final token = await obterTokenTurnstile();   // String? (null = sem verificação)
///
/// Retorna null quando Config.turnstileSiteKey está vazio (Turnstile desligado), fora do navegador
/// ou se der algum erro — quem chama decide o que fazer (o servidor é quem exige o token).
/// No site usa web/turnstile.js (turnstile_web.dart); em outras plataformas, turnstile_stub.dart.
export 'turnstile_stub.dart' if (dart.library.js_interop) 'turnstile_web.dart';
