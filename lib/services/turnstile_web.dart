import 'dart:js_interop';

import '../config.dart';

// Definida em web/turnstile.js (carregado pelo index.html; ver ci/personalizar.py)
@JS('obterTokenTurnstile')
external JSPromise<JSString> _obterTokenTurnstile(JSString siteKey);

/// Pede um token novo ao Cloudflare Turnstile (uso único). Null se desligado ou em caso de erro.
Future<String?> obterTokenTurnstile() async {
  const chave = Config.turnstileSiteKey;
  if (chave.isEmpty) return null;
  try {
    final r = await _obterTokenTurnstile(chave.toJS).toDart.timeout(const Duration(seconds: 130));
    final token = r.toDart;
    return token.isEmpty ? null : token;
  } catch (_) {
    return null;
  }
}
