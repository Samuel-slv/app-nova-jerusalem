// Instalação como aplicativo (PWA) e tela de carregamento.
// Arquivo separado (e não <script> dentro do index.html) para o site funcionar com a
// Política de Segurança de Conteúdo (CSP) que proíbe scripts embutidos.
// Usado por lib/services/pwa_web.dart: window.pwaInfo() e window.pwaInstalar().
(function () {
  'use strict';

  // Guarda o convite de instalação do navegador (Chrome/Edge/Android)
  window.__pwaPrompt = null;
  window.addEventListener('beforeinstallprompt', function (e) {
    e.preventDefault();
    window.__pwaPrompt = e;
  });
  window.addEventListener('appinstalled', function () {
    window.__pwaPrompt = null;
    window.__pwaInstalado = true;
  });

  window.pwaInfo = function () {
    var ua = navigator.userAgent || '';
    var ios = /iphone|ipad|ipod/i.test(ua) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
    var android = /android/i.test(ua);
    var instalado = window.matchMedia('(display-mode: standalone)').matches ||
                    window.navigator.standalone === true || !!window.__pwaInstalado;
    var safari = ios && /safari/i.test(ua) && !/crios|fxios|edgios|opios|gsa/i.test(ua);
    return JSON.stringify({ ios: ios, android: android, movel: ios || android || /mobile/i.test(ua),
                            safari: safari, instalado: instalado, podePrompt: !!window.__pwaPrompt });
  };

  window.pwaInstalar = function () {
    var p = window.__pwaPrompt;
    if (!p) return Promise.resolve('indisponivel');
    window.__pwaPrompt = null;
    p.prompt();
    return p.userChoice.then(function (c) { return c.outcome; }, function () { return 'indisponivel'; });
  };

  // Tela "Carregando…" (div#carregando no index.html): some quando o app desenha a 1ª tela
  window.addEventListener('flutter-first-frame', function () {
    var e = document.getElementById('carregando');
    if (e) e.remove();
  });
})();
