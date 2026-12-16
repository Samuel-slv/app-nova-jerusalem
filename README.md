# App AD3 CIADSETA · Congregação Nova Jerusalém

Site instalável (PWA) feito em Flutter, com banco no Supabase.

**Endereço oficial:** https://nova-jerusalem.pages.dev (Cloudflare Pages, publica sozinho a partir do ramo `site`).
O endereço antigo (https://samuel-slv.github.io/app-nova-jerusalem/, GitHub Pages) só redireciona para o oficial.

## Telas
- Horário dos Cultos
- Agenda do Campo (calendário colorido por tipo: Culto Geral, Santa Ceia, Senhoras, Senhores, Jovens, Quartenal, Crianças…)
- Pedidos de Oração (público no mural ou privado; urgente; atendimento pela liderança)
- Bíblia (Almeida Revista e Corrigida 1911)
- Ofertar (PIX com QR Code e Copia e Cola)
- Ministérios
- Fale Conosco
- Área da Liderança (cadeado no topo): só e-mails da lista de acesso, ativados com código de convite
- Política de Privacidade, Termos de Uso e Exclusão de dados (`/#/privacidade`, `/#/termos`, `/#/exclusao-de-dados`)

## Onde mexer
| Arquivo | O que é |
|---|---|
| `lib/config.dart` | chaves do Supabase e nomes |
| `lib/theme.dart` | cores |
| `assets/` | logo, ícone e foto de fundo (`fundo.jpg`) |
| `supabase/banco.sql` | banco de dados (rodar no SQL Editor do Supabase) |
| `.github/workflows/publicar.yml` | testa a segurança do banco, gera e publica o site sozinho |
| `.github/workflows/backup.yml` | backup diário cifrado do banco + teste de restauração |
| `supabase/seguranca/` | correções de segurança (rodam depois do `banco.sql`) |
| `supabase/testes/` | testes automáticos de segurança do banco |
| `docs/infra/` | checklists de configuração (Supabase, GitHub, Cloudflare), backup e monitoramento |

O passo a passo completo está no guia que veio junto.

## Segurança
Não há servidor próprio: a proteção dos dados está nas **regras do banco** (RLS, permissões e funções em
`supabase/banco.sql` + `supabase/seguranca/`). A chave `anon` em `lib/config.dart` é pública por natureza.

- **Testes automáticos**: a cada mudança, o robô monta um banco de teste (dados fictícios) e roda
  `supabase/testes/rodar_testes.sh`, incluindo os 10 cenários obrigatórios
  (`cenarios_obrigatorios_teste.sql`: visitante, membro, líder comum e PIX, convite, spam, datas forjadas,
  exclusão em massa, sessão revogada, arquivos). **Se algum teste falhar, nada é publicado.**
  Para rodar no seu computador (Postgres local de teste, nunca o Supabase real):
  `PGHOST=localhost PGPORT=5432 PGUSER=postgres PGPASSWORD=... bash supabase/testes/rodar_testes.sh`
- **Site**: cabeçalhos de segurança com CSP em `ci/_headers` (sem scripts embutidos; os scripts próprios
  ficam em `web/pwa.js` e `web/turnstile.js`); verificação anti-robô Turnstile (`Config.turnstileSiteKey`).
- **Publicação**: robô com permissões mínimas por etapa, ações fixadas por SHA, sem tokens do Cloudflare;
  bibliotecas com versões travadas (`pubspec.lock`) e atualizações semanais pelo Dependabot.
- **Backup**: diário, cifrado (AES-256), com teste de restauração — ative seguindo `docs/infra/backup.md`.
- **Configurações fora do código** (fazer uma vez e conferir): `docs/infra/checklist-supabase.md`,
  `docs/infra/github.md`, `docs/infra/cloudflare.md`; o que acompanhar: `docs/infra/monitoramento.md`.
- Nunca coloque no projeto: a chave `service_role`, a senha do banco, a chave secreta do Turnstile.
  Encontrou um problema de segurança? Avise o administrador principal em particular (não abra issue pública).
