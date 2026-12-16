# Cloudflare (Pages + Turnstile)

O site oficial é publicado pelo **Cloudflare Pages** (`https://nova-jerusalem.pages.dev`) a partir do ramo
`site` do GitHub. A ligação é feita pelo painel do Cloudflare (integração com o GitHub), **sem chaves no GitHub**.

## 1. Conta
- [ ] My Profile → Authentication: **Two-Factor Authentication ON** (chave de segurança/passkey ou app
      autenticador). **Backup codes** baixados e guardados junto com os do GitHub.
- [ ] E-mail da conta com MFA (o e-mail recupera a conta).
- [ ] Manage Account → **Members**: só quem precisa (dono + segundo membro de confiança), com MFA.
      Para quem só acompanha: papel de leitura ("Administrator Read Only" / "Pages" leitura).
- [ ] Manage Account → **Audit Log**: olhar 1x por mês.

## 2. Tokens de API (o wrangler saiu da publicação)
- [ ] My Profile → **API Tokens**: **revogue** o token usado antes pelo GitHub (`CLOUDFLARE_API_TOKEN`) e
      qualquer outro sem uso.
- [ ] No GitHub, apague os segredos `CLOUDFLARE_API_TOKEN` e `CLOUDFLARE_ACCOUNT_ID` (ver `github.md`).

## 3. Projeto do Pages
Workers & Pages → projeto → **Settings**:
- [ ] Builds & deployments → **Production branch: `site`**, *Build command*: vazio, *Build output directory*: `/`.
- [ ] **Preview deployments / Preview branch control: None** (desligar prévias). Com prévias ligadas, cada
      push em `main`, `seguranca` etc. gera uma cópia pública em `<algo>.nova-jerusalem.pages.dev` — às vezes
      com os arquivos crus do repositório. Se precisar de prévia, use *Custom branches* só com um ramo de teste e
      proteja com **Cloudflare Access** (Settings → General → "Enable access policy").
- [ ] Apague implantações (deployments) de prévia antigas na aba *Deployments*.
- [ ] Os cabeçalhos de segurança (CSP etc.) vêm do arquivo `_headers` que o robô coloca no site
      (`ci/_headers`). Para conferir: abra o site, F12 → Network → documento → *Response Headers*.
- [ ] Custom domain (se um dia usar domínio próprio): ativar "Always Use HTTPS" e HSTS, e acrescentar o domínio
      no Supabase (URL Configuration) e no Turnstile.

## 4. Turnstile
- [ ] Turnstile → widget "Nova Jerusalém": **Hostnames** = só `nova-jerusalem.pages.dev`; modo **Managed**.
- [ ] A **Secret Key** fica só no Supabase (Attack Protection) e no segredo da Edge Function. A **Site Key**
      (pública) vai em `lib/config.dart`.
- [ ] Se a Secret Key vazar: *Rotate secret key* no widget e atualize no Supabase/Edge Function.

## 5. CSP — como testar uma mudança sem quebrar o site
1. Num ramo de teste com prévia protegida, troque no `ci/_headers` `Content-Security-Policy:` por
   `Content-Security-Policy-Report-Only:`.
2. Abra a prévia, use todas as telas (agenda, Bíblia, ofertar/QR, pedidos, login, liderança) e veja o
   console (F12): cada bloqueio aparece como "Refused to ...".
3. Ajuste a política e volte para `Content-Security-Policy:`.
