# Backup do banco (Supabase) — passo a passo

O plano grátis do Supabase não oferece backup para baixar nem "voltar no tempo" (PITR). Por isso o robô
`.github/workflows/backup.yml` faz, **todo dia às 03:37 (Brasília)**:

1. `pg_dump` dos schemas `public` (dados da igreja, agenda, pedidos, lista de acesso), `auth` (contas da
   liderança) e `storage` (registro dos arquivos);
2. **cifra com AES-256** (gpg, senha `BACKUP_SENHA`) antes de o arquivo sair da máquina do robô;
3. guarda o arquivo cifrado por **14 dias** em *Actions → (execução) → Artifacts*;
4. **testa a restauração**: outro robô baixa, decifra, restaura num Postgres vazio e confere se as tabelas
   voltaram (categorias, configurações, lista de acesso e contas com pelo menos 1 linha).

A URL do banco e a senha nunca aparecem nos registros (logs). Os registros mostram só tamanhos e contagens.

## O que fica de fora (de propósito)
| Fica de fora | Por quê | Depois de uma restauração |
|---|---|---|
| Sessões e tokens (`auth.sessions`, `auth.refresh_tokens`, `one_time_tokens`, `flow_state`) | dariam acesso às contas se o backup vazasse | todos entram de novo com e-mail e senha |
| Segredos de MFA (`auth.mfa_factors`, desafios) | são a 2ª etapa do login; não devem ficar em backup | cada líder cadastra o MFA de novo |
| Registro interno do Auth (`audit_log_entries`) | volume e dados de IP | — |
| **Arquivos** do Storage (a imagem do QR do PIX) | o `pg_dump` guarda só o registro, não o arquivo | guarde uma cópia da imagem do QR no computador e envie de novo |

As contas (`auth.users`) **entram**: assim a liderança mantém e-mail e senha e a ligação com a lista de acesso
(`admins.user_id`). As senhas estão só como hash (bcrypt), e o arquivo inteiro está cifrado.

## 1. Pegar a connection string no Supabase
1. Supabase → seu projeto → botão **Connect** (no topo).
2. Escolha **Session pooler** (não use "Direct connection": ela só funciona por IPv6 e o GitHub não tem IPv6;
   não use o "Transaction pooler", porta 6543, que não serve para `pg_dump`).
3. Copie a URI. Ela tem este formato:
   `postgresql://postgres.<id-do-projeto>:[YOUR-PASSWORD]@aws-0-<regiao>.pooler.supabase.com:5432/postgres`
4. Troque `[YOUR-PASSWORD]` pela senha do banco (Project Settings → Database → *Database password*; se não
   souber, use **Reset database password** — o app não usa essa senha, só o backup).
5. Acrescente `?sslmode=require` no final.

> Essa URL dá acesso total ao banco. Ela vai **somente** no segredo do GitHub (passo 3). Não mande por
> WhatsApp/e-mail, não cole em arquivos do projeto.

## 2. Criar a senha do backup (`BACKUP_SENHA`)
- Gere uma senha **aleatória e longa** (pelo menos 32 caracteres): no gerenciador de senhas, ou no
  terminal `openssl rand -base64 32`.
- **Guarde em dois lugares seguros** (gerenciador de senhas + uma cópia em papel guardada com o pastor).
  **Sem essa senha nenhum backup pode ser aberto** — nem por nós.
- Se o repositório for público, qualquer pessoa logada no GitHub consegue baixar os *Artifacts*: é a cifra com
  esta senha que protege os dados. Nunca use senha curta ou repetida.

## 3. Criar os segredos no GitHub
GitHub → repositório → **Settings → Secrets and variables → Actions → New repository secret**:
| Nome | Valor |
|---|---|
| `SUPABASE_DB_URL` | a URI do passo 1 (com a senha e `?sslmode=require`) |
| `BACKUP_SENHA` | a senha do passo 2 |

Sem os dois segredos o robô só mostra o aviso "Backup desligado" e termina sem erro.

## 4. Testar agora
GitHub → **Actions → Backup do banco → Run workflow**. Os três passos devem ficar verdes:
*Conferir segredos → Backup cifrado → Teste de restauração*. No último aparecem as contagens, por exemplo
`public.categorias linhas: 8` e `OK: backup restaurável`.

Se falhar em "Versão do Postgres do Supabase": a URL está errada, sem senha, ou não é o *Session pooler*.

## 5. Guardar cópias por mais tempo (recomendado, 1x por mês)
Os arquivos do GitHub somem em 14 dias. Uma vez por mês: Actions → última execução verde → **Artifacts** →
baixe `backup-AAAA-MM-DD-...zip` e guarde num pendrive/HD (o arquivo já está cifrado).

## 6. Como restaurar
Precisa de um computador com PostgreSQL 17 (ou a versão do servidor) instalado (`pg_restore`, `psql`) e `gpg`.

```bash
# 1) abrir o arquivo (pede a BACKUP_SENHA)
unzip backup-AAAA-MM-DD-*.zip
sha256sum -c banco.dump.gpg.sha256
gpg --decrypt --output banco.dump banco.dump.gpg

# 2) ver o que tem dentro
pg_restore --list banco.dump | less
```

### a) Recuperar só alguns dados (ex.: pedidos apagados por engano)
Primeiro veja se a tela **Atividades** (auditoria) do app já permite restaurar o item. Se não:
```bash
pg_restore --data-only --schema=public --table=pedidos_oracao --file=pedidos.sql banco.dump
# abra pedidos.sql, deixe só as linhas que quer recuperar, e rode no Supabase (SQL Editor) ou:
psql "$SUPABASE_DB_URL" -v ON_ERROR_STOP=1 -c "set session_replication_role = replica" -f pedidos.sql
```
(`session_replication_role = replica` desliga os gatilhos só nessa conexão, para os dados voltarem como eram.)

### b) Desastre: recriar tudo num projeto Supabase novo
1. Crie o projeto novo no Supabase. Em Authentication, repita as configurações de `docs/infra/checklist-supabase.md`.
2. SQL Editor → rode o `supabase/banco.sql` inteiro (cria tabelas, regras e funções).
3. Esvazie as tabelas que o `banco.sql` preenche sozinho (para não duplicar):
   `truncate public.categorias, public.configuracoes restart identity cascade;`
4. Gere e aplique os dados (contas primeiro, depois o resto):
   ```bash
   pg_restore --data-only --schema=auth --table=users --table=identities --file=contas.sql banco.dump
   pg_restore --data-only --schema=public --file=dados.sql banco.dump
   psql "$NOVA_URL" -v ON_ERROR_STOP=1 -c "set session_replication_role = replica" -f contas.sql
   psql "$NOVA_URL" -v ON_ERROR_STOP=1 -c "set session_replication_role = replica" -f dados.sql
   ```
   (`$NOVA_URL` = Session pooler do projeto novo.)
5. Envie de novo a imagem do QR do PIX (tela PIX do app) e confira a lista de acesso.
6. Troque `supabaseUrl`/`supabaseAnonKey` em `lib/config.dart`, publique, e atualize o segredo `SUPABASE_DB_URL`.
7. Cada líder entra de novo e cadastra o MFA.

## Se a URL ou a senha vazarem
- URL do banco: Supabase → Project Settings → Database → **Reset database password**; atualize o segredo.
- `BACKUP_SENHA`: crie outra, atualize o segredo e apague os *Artifacts* antigos (Actions → execução → Artifacts → lixeira).
