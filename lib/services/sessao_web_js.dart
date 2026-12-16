import 'dart:js_interop';

import 'package:supabase_flutter/supabase_flutter.dart';

// Armazenamentos do navegador (window.sessionStorage / window.localStorage)
@JS('sessionStorage')
external _Armazenamento get _sessaoDaAba;

@JS('localStorage')
external _Armazenamento get _permanente;

extension type _Armazenamento._(JSObject _) implements JSObject {
  external JSString? getItem(JSString chave);
  external void setItem(JSString chave, JSString valor);
  external void removeItem(JSString chave);
  external JSNumber get length;
  external JSString? key(JSNumber indice);
}

const _chave = 'nj-sessao-lideranca';

/// Guarda a sessão do Supabase no sessionStorage: some ao fechar a aba (ou o app instalado).
/// Recarregar a página na mesma aba continua logado.
class _SessaoDaAba extends LocalStorage {
  _SessaoDaAba();

  @override
  Future<void> initialize() async {
    // Versões antigas do app guardavam a sessão no localStorage (não expirava ao fechar).
    // Apaga essas cópias: chaves "sb-<projeto>-auth-token".
    try {
      final apagar = <String>[];
      final total = _permanente.length.toDartInt;
      for (var i = 0; i < total; i++) {
        final k = _permanente.key(i.toJS)?.toDart;
        if (k != null && k.startsWith('sb-') && k.endsWith('-auth-token')) apagar.add(k);
      }
      for (final k in apagar) {
        _permanente.removeItem(k.toJS);
      }
    } catch (_) {}
  }

  @override
  Future<bool> hasAccessToken() async {
    try {
      return _sessaoDaAba.getItem(_chave.toJS) != null;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<String?> accessToken() async {
    try {
      return _sessaoDaAba.getItem(_chave.toJS)?.toDart;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> removePersistedSession() async {
    try {
      _sessaoDaAba.removeItem(_chave.toJS);
    } catch (_) {}
  }

  @override
  Future<void> persistSession(String persistSessionString) async {
    try {
      _sessaoDaAba.setItem(_chave.toJS, persistSessionString.toJS);
    } catch (_) {}
  }
}

/// No site: sessão só nesta aba.
LocalStorage? armazenamentoDaSessao() => _SessaoDaAba();
