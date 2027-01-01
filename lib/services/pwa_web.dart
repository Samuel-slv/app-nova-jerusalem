import 'dart:convert';
import 'dart:js_interop';

import 'pwa_info.dart';

export 'pwa_info.dart';

// Funções definidas no index.html (ver ci/personalizar.py)
@JS('pwaInfo')
external JSString _pwaInfo();

@JS('pwaInstalar')
external JSPromise<JSString> _pwaInstalar();

@JS('pwaRecarregar')
external void _pwaRecarregar();

@JS('location.reload')
external void _recarregarSimples();

/// Recarrega a página buscando a versão mais nova do site.
void pwaRecarregar() {
  try {
    _pwaRecarregar();
  } catch (_) {
    _recarregarSimples();
  }
}

PwaInfo? pwaInfo() {
  try {
    final m = jsonDecode(_pwaInfo().toDart) as Map<String, dynamic>;
    bool b(String k) => m[k] == true;
    return PwaInfo(
      ios: b('ios'),
      android: b('android'),
      movel: b('movel'),
      safari: b('safari'),
      instalado: b('instalado'),
      podePrompt: b('podePrompt'),
    );
  } catch (_) {
    return null;
  }
}

/// Abre a janela de instalação do navegador. Retorna 'accepted', 'dismissed' ou 'indisponivel'.
Future<String> pwaInstalar() async {
  try {
    final r = await _pwaInstalar().toDart;
    return r.toDart;
  } catch (_) {
    return 'indisponivel';
  }
}
