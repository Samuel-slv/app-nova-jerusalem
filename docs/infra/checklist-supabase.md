# Checklist do painel do Supabase (segurança)

Configurações que **não ficam no código** e precisam ser feitas no painel (https://supabase.com/dashboard →
projeto `nljoactpuhkaknzoeoqj`). Os nomes dos menus mudam um pouco com o tempo; procure pelo nome da opção.
Marque cada item e anote a data.

> **Ordem importa**: os itens 6 (Turnstile) e 9 (MFA obrigatório) só depois que a versão do app com
> Turnstile/MFA estiver publicada — senão ninguém consegue entrar.

## Authentication → Sign In / Providers → Email
- [ ] **Confirm email: ON** (a conta só vale depois de clicar no link do e-mail). Exige SMTP próprio (item 5).
- [ ] **Secure password change: ON** (trocar a senha exige login recente / reautenticação).
- [ ] **Secure email change: ON** (troca de e-mail confirmada nos dois endereços).
- [ ] **Minimum password length: 12** e **Password requirements: "Letters and digits"** (ou mais forte).
- [ ] Prevent use of leaked passwords: ON (se o plano permitir).
- [ ] **Email OTP expiration: 900 s** ou menos.
- [ ] Phone, e demais provedores (Google, Apple…): **OFF** (o app não usa).

## Link mágico / OTP (o app NÃO usa)
O app só usa e-mail + senha. O Supabase não tem uma chave separada para "link mágico" no provedor de e-mail;
para reduzir o risco (B11):
- [ ] Authentication → Emails → Templates: **Magic Link** com texto neutro, sem incentivo a clicar
      (os modelos em português estão em `supabase/emails/`).
- [ ] Authentication → Rate Limits: "Rate limit for sending emails" e "token verifications" no mínimo prático.
- [ ] Se o painel oferecer opção de desligar login por OTP/Magic Link, **desligue**.

## Sessão e token
- [ ] **JWT expiry (Access token expiry): 900 s** (15 min). Fica em Project Settings → JWT Keys (ou
      Authentication → Sessions). Com isso, um token roubado vale no máximo 15 min — e a sessão revogada
      perde o acesso na hora pelas regras do banco (`is_admin()` confere `auth.sessions`).
- [ ] Authentication → Sessions: "Detect and revoke potentially compromised refresh tokens": ON;
      "Refresh token reuse interval": 10 s; se o plano permitir, "Time-box user sessions": 12 h e
      "Inactivity timeout": 1 h.

## Turnstile (anti-robô) — item 6
1. Cloudflare → Turnstile → **Add widget**: nome "Nova Jerusalém", domínio `nova-jerusalem.pages.dev`,
   modo **Managed**. Copie a **Site Key** (pública) e a **Secret Key** (secreta).
2. Coloque a Site Key em `lib/config.dart` → `turnstileSiteKey` e publique o app.
3. **Depois** de publicado: Supabase → Authentication → **Attack Protection → Enable Captcha protection: ON**,
   provider **Cloudflare Turnstile**, cole a **Secret Key**. A partir daí login, cadastro e "esqueci a senha"
   exigem o token (o app envia).
4. A mesma Secret Key vai como segredo da Edge Function de pedidos (ver `docs/lgpd/` / agente B), nunca no app.

## SMTP próprio — item 5
- [ ] Authentication → Emails → **SMTP Settings → Enable custom SMTP**: remetente da igreja (ex.: Brevo,
      Resend, Zoho), com SPF/DKIM do domínio configurados no provedor.
- [ ] Depois do SMTP: **Confirm email: ON** (item acima) e Rate Limits de e-mail ajustados (ex.: 30/h).
- [ ] Modelos de e-mail em português: `supabase/emails/LEIA-ME.md`.

## URLs permitidas (allow-list) — só o endereço oficial
- [ ] Authentication → **URL Configuration → Site URL**: `https://nova-jerusalem.pages.dev`
- [ ] **Redirect URLs**: apenas `https://nova-jerusalem.pages.dev/**`.
      **Remova** `https://samuel-slv.github.io/**` (o GitHub Pages agora só redireciona), `localhost` e
      qualquer `*.pages.dev` de prévia.

## MFA (verificação em duas etapas) — item 9
- [ ] Authentication → **Multi-Factor → TOTP (App Authenticator): Enabled**. Máximo de fatores: 2–3.
- [ ] Cada pessoa da liderança cadastra o MFA no app (Google Authenticator, Microsoft Authenticator, 1Password…).
- [ ] Quando **todos** tiverem cadastrado, o administrador principal liga a exigência:
      `update public.seguranca_config set exigir_mfa = true where id = 1;` (SQL Editor) ou pela tela do app.

## Banco / API
- [ ] Project Settings → Database → **Enforce SSL: ON**; senha do banco forte e guardada (usada só no backup).
- [ ] Project Settings → Data API → **Exposed schemas: só `public`** (e `graphql_public` só se usar GraphQL).
- [ ] Se não usa GraphQL: Database → Extensions → **pg_graphql: desligar** (menos superfície exposta).
- [ ] Database → Extensions → **pg_cron: ligado** (geração de recorrências e limpeza LGPD automáticas).
- [ ] Nunca colocar a chave `service_role` no app, no GitHub ou em mensagens.
- [ ] Depois de cada atualização do `banco.sql`: **Advisors → Security Advisor** sem itens críticos.

## Conta do Supabase
- [ ] Account → Security: **MFA ligado** na conta de quem administra o painel; códigos de recuperação guardados.
- [ ] Organization → Members: só quem precisa; papel mínimo ("Developer"/"Read-only" para quem só consulta).

## Avisos e logs
Ver `docs/infra/monitoramento.md`.
