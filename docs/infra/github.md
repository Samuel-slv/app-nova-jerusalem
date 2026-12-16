# GitHub — proteger a "chave mestra"

Quem controla a conta do GitHub controla o site: um push na `main` publica uma versão nova para todos.
Por isso a conta e o repositório precisam destas proteções (M7).

## 1. Conta (faça primeiro)
- [ ] Settings → **Password and authentication**:
  - [ ] **Passkey** (ou chave de segurança física) cadastrada — é o método mais resistente a golpe (phishing).
  - [ ] **Two-factor authentication: ON** com app autenticador (TOTP) como segundo método. **Não use SMS.**
  - [ ] **Recovery codes**: baixe, imprima e guarde em local seguro (com o pastor). Sem eles, perder o celular =
        perder a conta.
- [ ] Settings → **Sessions**: encerre sessões que não reconhece. Settings → **Applications / Developer settings**:
      revogue apps OAuth e *personal access tokens* que não usa.
- [ ] Settings → **SSH and GPG keys**: apague chaves antigas. E-mail da conta com MFA também (o e-mail recupera a conta).

## 2. Segundo membro (continuidade)
- [ ] Convide **uma segunda pessoa de confiança** da liderança como colaboradora (Settings → Collaborators),
      com passkey/2FA ligados, para não depender de uma única conta.
- [ ] Recomendado: mover o repositório para uma **Organization** grátis ("AD3 Nova Jerusalém") e ligar
      *Organization → Settings → Authentication security → Require two-factor authentication*.
      Os dois ficam como *Owner*.

## 3. Regras dos ramos (Settings → Rules → Rulesets → New branch ruleset)

### Ruleset "main" (Target: `main`, Enforcement: **Active**)
- [ ] **Restrict deletions**
- [ ] **Block force pushes**
- [ ] **Require a pull request before merging** (Required approvals: 0 se só houver uma pessoa; 1 quando houver
      o segundo membro). Assim toda mudança passa pelos testes antes de entrar.
- [ ] **Require status checks to pass**: adicione `Testes de segurança do banco` e `Gerar site (web app)`
      (aparecem depois da 1ª execução do robô) + "Require branches to be up to date".
- [ ] Bypass list: **vazia** (nem o administrador pula os testes).

### Ruleset "site" (Target: `site`)
O robô publica com um commit novo por cima (sem force push), então o ramo pode ser travado:
- [ ] **Restrict deletions**
- [ ] **Block force pushes**
- [ ] Opcional: **Restrict updates** com *Bypass list* = app **GitHub Actions** (se o painel oferecer). Assim só
      o robô publica. Se a opção não aparecer, deixe sem — só quem tem permissão de escrita (vocês) consegue enviar.

### Ruleset de tags (opcional)
- [ ] Target: tags `versao-*` → Restrict deletions / updates.

## 4. Actions (Settings → Actions → General)
- [ ] **Actions permissions**: "Allow ... and select non-... actions" → marque *Allow actions created by GitHub*
      e permita só: `subosito/flutter-action@*`, `softprops/action-gh-release@*`.
- [ ] **Require actions to be pinned to a full-length commit SHA**: ON (se disponível). O `publicar.yml` e o
      `backup.yml` já usam SHA completo; o Dependabot atualiza.
- [ ] **Fork pull request workflows**: "Require approval for all outside collaborators".
- [ ] **Workflow permissions: Read repository contents and packages permissions** (padrão só leitura;
      cada etapa do robô pede só o que precisa) e **desmarque** "Allow GitHub Actions to create and approve pull requests".
- [ ] Settings → **Environments → github-pages**: *Deployment branches* = só `main`.

## 5. Segredos (Settings → Secrets and variables → Actions)
- [ ] Devem existir **somente**: `SUPABASE_DB_URL` e `BACKUP_SENHA` (backup, ver `backup.md`).
- [ ] **Apague** `CLOUDFLARE_API_TOKEN` e `CLOUDFLARE_ACCOUNT_ID` (a publicação não usa mais o wrangler) e
      revogue esse token no Cloudflare (ver `cloudflare.md`).
- [ ] Nunca coloque a `service_role` do Supabase aqui.

## 6. Avisos de segurança (Settings → Code security)
- [ ] **Dependabot alerts** e **Dependabot security updates**: ON (o `.github/dependabot.yml` abre atualizações semanais).
- [ ] **Secret scanning** e **Push protection**: ON.
- [ ] **Private vulnerability reporting**: ON.
- [ ] Notificações: Settings (da conta) → Notifications → *Actions: failed workflows* e *Dependabot alerts* por e-mail.

## 7. Rotina
- Toda segunda: revisar os pedidos do Dependabot (só aceitar com os testes verdes).
- Todo mês: Settings → Security log da conta (logins e mudanças estranhas); conferir *Artifacts* do backup.
