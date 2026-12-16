"""Ajusta os arquivos gerados pelo `flutter create` (nome do app, permissões, PWA).
Roda sozinho na publicação automática — não precisa mexer.

  python3 ci/personalizar.py               -> antes do build (ajusta web/index.html e manifest)
  python3 ci/personalizar.py --csp DIR     -> depois do build: confere o DIR/index.html gerado e
                                              completa a CSP do DIR/_headers (ver conferir_csp)
"""
import base64
import hashlib
import json
import pathlib
import re
import sys


def conferir_csp(pasta: str) -> None:
    """Confere o site gerado contra a CSP de ci/_headers (já copiado para <pasta>/_headers).

    - Não pode haver atributos de evento embutidos (onclick=, onload=...): a CSP os bloqueia.
    - <script> embutido (sem src): calcula o hash sha256 e acrescenta em script-src do _headers,
      para não quebrar o site. (Hoje não há nenhum: o index.html do Flutter 3.29 só tem
      <script src="flutter_bootstrap.js" async> e os nossos são arquivos.)
    - Confere que pwa.js, turnstile.js e flutter_bootstrap.js existem.
    """
    base = pathlib.Path(pasta)
    html = (base / "index.html").read_text(encoding="utf-8")
    cab = base / "_headers"
    regras = cab.read_text(encoding="utf-8")
    erros = []
    for arq in ("pwa.js", "turnstile.js", "flutter_bootstrap.js"):
        if not (base / arq).exists():
            erros.append(f"falta {arq} no site gerado")
    if re.search(r"<[^>]+\son[a-z]+\s*=", html, flags=re.I):
        erros.append("index.html tem atributo de evento embutido (on...=); mova para um arquivo .js")
    hashes = []
    for m in re.finditer(r"<script\b([^>]*)>(.*?)</script>", html, flags=re.S | re.I):
        attrs, corpo = m.group(1), m.group(2)
        if re.search(r"\bsrc\s*=", attrs, flags=re.I):
            continue
        if re.search(r"type\s*=\s*[\"']?(application/(ld\+)?json|text/template)", attrs, flags=re.I):
            continue
        h = base64.b64encode(hashlib.sha256(corpo.encode("utf-8")).digest()).decode()
        hashes.append(f"'sha256-{h}'")
    if "Content-Security-Policy:" not in regras:
        erros.append("_headers sem Content-Security-Policy")
    if erros:
        raise SystemExit("ERRO na conferência da CSP:\n - " + "\n - ".join(erros))
    if hashes:
        print("AVISO: index.html tem <script> embutido; liberando só pelo hash:", " ".join(hashes))
        regras = re.sub(r"(script-src 'self')", lambda mm: mm.group(1) + " " + " ".join(hashes), regras, count=1)
        cab.write_text(regras, encoding="utf-8")
    print("CSP conferida: nenhum script embutido sem hash; arquivos próprios presentes.")


if len(sys.argv) >= 3 and sys.argv[1] == "--csp":
    conferir_csp(sys.argv[2])
    sys.exit(0)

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
if not idx.exists():
    raise SystemExit("ERRO: web/index.html não existe. Rode antes: flutter create --platforms=web .")
h = idx.read_text(encoding="utf-8")
h = re.sub(r"<title>.*?</title>", f"<title>{NOME_CURTO}</title>", h, flags=re.S)
h = re.sub(r'(<meta name="apple-mobile-web-app-title" content=")[^"]*(")', rf"\g<1>{NOME_CURTO}\2", h)
h = re.sub(r'(<meta name="description" content=")[^"]*(")', rf"\g<1>{DESCRICAO}\2", h)
if 'name="theme-color"' not in h:
    h = h.replace("</head>", f'  <meta name="theme-color" content="{COR}">\n</head>', 1)
h = h.replace('<html>', '<html lang="pt-BR">', 1)
# tela de carregamento enquanto o app abre (some pelo web/pwa.js no evento flutter-first-frame)
if 'id="carregando"' not in h:
    loader = f"""
  <div id="carregando" style="position:fixed;inset:0;display:flex;flex-direction:column;align-items:center;
       justify-content:center;background:{COR};color:#fff;font-family:sans-serif;z-index:-1">
    <img src="icons/Icon-192.png" width="96" height="96" style="border-radius:20px" alt="">
    <p style="margin-top:16px;opacity:.85">Carregando…</p>
  </div>
"""
    h = re.sub(r"(<body[^>]*>)", lambda mm: mm.group(1) + loader, h, count=1)
# Scripts próprios em ARQUIVOS (web/pwa.js e web/turnstile.js), nunca embutidos no HTML:
# a Política de Segurança de Conteúdo (CSP, ci/_headers) bloqueia <script> embutido.
#  - pwa.js: instalação como aplicativo (pwaInfo/pwaInstalar, lib/services/pwa_web.dart) + tela de carregamento
#  - turnstile.js: "não sou robô" sob demanda (obterTokenTurnstile, lib/services/turnstile_web.dart)
for arq in ("pwa.js", "turnstile.js"):
    if not pathlib.Path("web", arq).exists():
        raise SystemExit(f"ERRO: web/{arq} não existe (deve vir do repositório)")
if 'src="pwa.js"' not in h:
    h = h.replace("</head>", '  <script src="pwa.js"></script>\n</head>', 1)
if 'src="turnstile.js"' not in h:
    h = h.replace("</head>", '  <script src="turnstile.js" defer></script>\n</head>', 1)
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
