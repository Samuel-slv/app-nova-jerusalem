/// Instalação do site como aplicativo (PWA).
/// No site usa o navegador (pwa_web.dart); em outras plataformas não faz nada (pwa_stub.dart).
export 'pwa_stub.dart' if (dart.library.js_interop) 'pwa_web.dart';
