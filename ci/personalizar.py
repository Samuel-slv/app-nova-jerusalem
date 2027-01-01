"""Ajusta os arquivos gerados pelo `flutter create` (nome do app, permissões, PWA).
Roda sozinho na publicação automática — não precisa mexer."""
import json
import pathlib
import re

NOME_CURTO = "Nova Jerusalém"
NOME_LONGO = "AD3 CIADSETA · Congregação Nova Jerusalém"
DESCRICAO = "App da Congregação Nova Jerusalém — AD3 CIADSETA"
COR = "#0B2A5B"

# ---------- Android (só se a pasta existir; hoje o projeto é só site) ----------
m = pathlib.Path("android/app/src/main/AndroidManifest.xml")
if m.exists():
    t = m.read_text(encoding="utf-8")
    t = re.sub(r'android:label="[^"]*"', f'android:label="{NOME_CURTO}"', t, count=1)
    if "android.permission.INTERNET" not in t:
        t = re.sub(r"(<manifest[^>]*>)",
                   r'\1\n    <uses-permission android:name="android.permission.INTERNET"/>', t, count=1)
    # não incluir dados do app (sessão de login) no backup automático do Android
    if "android:allowBackup" not in t:
        t = t.replace("<application", '<application\n        android:allowBackup="false"\n        android:fullBackupContent="false"', 1)
    m.write_text(t, encoding="utf-8")

# ---------- Web / PWA ----------
idx = pathlib.Path("web/index.html")
h = idx.read_text(encoding="utf-8")
h = re.sub(r"<title>.*?</title>", f"<title>{NOME_CURTO}</title>", h, flags=re.S)
h = re.sub(r'(<meta name="apple-mobile-web-app-title" content=")[^"]*(")', rf"\g<1>{NOME_CURTO}\2", h)
h = re.sub(r'(<meta name="description" content=")[^"]*(")', rf"\g<1>{DESCRICAO}\2", h)
if 'name="theme-color"' not in h:
    h = h.replace("</head>", f'  <meta name="theme-color" content="{COR}">\n</head>', 1)
h = h.replace('<html>', '<html lang="pt-BR">', 1)
# tela de carregamento enquanto o app abre
if 'id="carregando"' not in h:
    loader = f"""
  <div id="carregando" style="position:fixed;inset:0;display:flex;flex-direction:column;align-items:center;
       justify-content:center;background:{COR};color:#fff;font-family:sans-serif;z-index:-1">
    <img src="icons/Icon-192.png" width="96" height="96" style="border-radius:20px" alt="">
    <p style="margin-top:16px;opacity:.85">Carregando…</p>
  </div>
  <script>window.addEventListener('flutter-first-frame',function(){{var e=document.getElementById('carregando');if(e)e.remove();}});</script>
"""
    h = re.sub(r"(<body[^>]*>)", lambda mm: mm.group(1) + loader, h, count=1)
# Instalação como aplicativo (PWA): guarda o convite de instalação do navegador
# e expõe pwaInfo() / pwaInstalar() para o app (lib/services/pwa_web.dart)
if "pwaInstalar" not in h:
    pwa = """
  <script>
    window.__pwaPrompt = null;
    window.addEventListener('beforeinstallprompt', function (e) { e.preventDefault(); window.__pwaPrompt = e; });
    window.addEventListener('appinstalled', function () { window.__pwaPrompt = null; window.__pwaInstalado = true; });
    window.pwaInfo = function () {
      var ua = navigator.userAgent || '';
      var ios = /iphone|ipad|ipod/i.test(ua) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
      // tablet Android que se apresenta como computador: Linux com tela de toque como entrada principal
      var android = /android/i.test(ua) || (/linux/i.test(ua) && navigator.maxTouchPoints > 0 &&
                    window.matchMedia('(pointer: coarse)').matches);
      var instalado = window.matchMedia('(display-mode: standalone)').matches ||
                      window.navigator.standalone === true || !!window.__pwaInstalado;
      var safari = ios && /safari/i.test(ua) && !/crios|fxios|edgios|opios|gsa/i.test(ua);
      return JSON.stringify({ ios: ios, android: android, movel: ios || android || /mobile/i.test(ua),
                              safari: safari, instalado: instalado, podePrompt: !!window.__pwaPrompt });
    };
    // Recarregar: com internet, apaga a cópia guardada do site para buscar a versão mais nova
    window.pwaRecarregar = async function () {
      try {
        if (navigator.onLine) {
          if (navigator.serviceWorker) {
            var regs = await navigator.serviceWorker.getRegistrations();
            await Promise.all(regs.map(function (r) { return r.unregister(); }));
          }
          if (window.caches) {
            var nomes = await caches.keys();
            await Promise.all(nomes.map(function (n) { return caches.delete(n); }));
          }
        }
      } catch (e) { /* recarrega mesmo assim */ }
      window.location.reload();
    };
    window.pwaInstalar = function () {
      var p = window.__pwaPrompt;
      if (!p) return Promise.resolve('indisponivel');
      window.__pwaPrompt = null;
      p.prompt();
      return p.userChoice.then(function (c) { return c.outcome; }, function () { return 'indisponivel'; });
    };
  </script>
"""
    h = h.replace("</head>", pwa + "</head>", 1)
idx.write_text(h, encoding="utf-8")

man = pathlib.Path("web/manifest.json")
j = json.loads(man.read_text(encoding="utf-8"))
j.update({
    "name": NOME_LONGO,
    "short_name": NOME_CURTO,
    "description": DESCRICAO,
    "background_color": COR,
    "theme_color": COR,
    "display": "standalone",
    "start_url": ".",
    "scope": ".",
    "id": ".",
    "orientation": "any",
    "lang": "pt-BR",
    "categories": ["lifestyle", "social"],
})
man.write_text(json.dumps(j, ensure_ascii=False, indent=2), encoding="utf-8")
print("Personalização aplicada.")
