// Cloudflare Turnstile (verificação "não sou robô"), carregado só quando é preciso.
// Contrato usado pelo app (lib/services/turnstile_web.dart):
//   window.obterTokenTurnstile(siteKey) -> Promise<string>  (token de uso único, ~5 min de validade)
// O widget fica escondido; só aparece (num cartão no rodapé) se o Cloudflare pedir interação.
// O token é conferido no SERVIDOR (Supabase Auth / Edge Function) — aqui só obtemos o token.
(function () {
  'use strict';

  var URL_API = 'https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit&onload=__turnstileCarregado';
  var carregando = null;

  function carregarApi() {
    if (window.turnstile && typeof window.turnstile.render === 'function') return Promise.resolve(window.turnstile);
    if (carregando) return carregando;
    carregando = new Promise(function (resolve, reject) {
      var limite = setTimeout(function () {
        carregando = null;
        reject(new Error('turnstile: tempo esgotado ao carregar'));
      }, 20000);
      window.__turnstileCarregado = function () {
        clearTimeout(limite);
        resolve(window.turnstile);
      };
      var s = document.createElement('script');
      s.src = URL_API;
      s.async = true;
      s.defer = true;
      s.onerror = function () {
        clearTimeout(limite);
        carregando = null;
        reject(new Error('turnstile: não foi possível carregar'));
      };
      document.head.appendChild(s);
    });
    return carregando;
  }

  function criarCaixa() {
    var caixa = document.createElement('div');
    caixa.setAttribute('aria-live', 'polite');
    caixa.style.position = 'fixed';
    caixa.style.left = '50%';
    caixa.style.bottom = '16px';
    caixa.style.transform = 'translateX(-50%)';
    caixa.style.zIndex = '2147483647';
    document.body.appendChild(caixa);
    return caixa;
  }

  window.obterTokenTurnstile = function (siteKey) {
    if (!siteKey) return Promise.reject(new Error('turnstile: chave do site vazia'));
    return carregarApi().then(function (ts) {
      return new Promise(function (resolve, reject) {
        var caixa = criarCaixa();
        var id = null;
        var terminou = false;
        function fim(erro, token) {
          if (terminou) return;
          terminou = true;
          clearTimeout(limite);
          try { if (id !== null) ts.remove(id); } catch (e) { /* ignora */ }
          if (caixa.parentNode) caixa.parentNode.removeChild(caixa);
          if (erro) reject(erro); else resolve(token);
        }
        var limite = setTimeout(function () { fim(new Error('turnstile: tempo esgotado')); }, 120000);
        try {
          id = ts.render(caixa, {
            sitekey: siteKey,
            appearance: 'interaction-only',  // invisível, a não ser que precise de um clique
            language: 'pt-br',
            retry: 'auto',
            'refresh-expired': 'never',
            callback: function (token) { fim(null, token); },
            'error-callback': function (codigo) { fim(new Error('turnstile: erro ' + codigo)); return true; },
            'expired-callback': function () { fim(new Error('turnstile: expirou')); },
            'timeout-callback': function () { fim(new Error('turnstile: tempo esgotado')); }
          });
        } catch (e) {
          fim(e);
        }
      });
    });
  };
})();
