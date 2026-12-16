# Monitoramento — onde olhar e o que procurar

## Supabase
**Logs** (menu *Logs* / *Logs & Analytics*):
- **Auth** (`auth_logs`): logins, falhas de senha, cadastros, pedidos de "esqueci a senha", MFA.
  Procure: muitas falhas seguidas para o mesmo e-mail, cadastros com e-mails da liderança, logins de madrugada,
  trocas de senha/e-mail que ninguém pediu.
- **API / Edge** (`edge_logs`): requisições ao banco pela internet. Filtre por status **401/403** (tentativas
  barradas pelas regras), **429** (limite atingido) e por `DELETE`/`PATCH` fora do normal.
- **Postgres** (`postgres_logs`): erros do banco, como "permission denied" e as mensagens dos gatilhos de
  segurança (exclusão em massa bloqueada, limites de pedidos).
- **Edge Functions**: chamadas da função de envio de pedidos (se ativada).

Exemplo no *Logs Explorer* (últimas falhas de login):
```sql
select timestamp, event_message
from auth_logs
where event_message like '%invalid%' or event_message like '%failed%'
order by timestamp desc
limit 100
```

**Avisos do painel**
- *Advisors → Security Advisor*: rode depois de cada atualização do `banco.sql`; nada pode ficar vermelho.
- *Reports* e *Usage*: picos de requisições/armazenamento (spam no formulário aparece aqui).
- Organization → *Billing/Usage*: e-mail quando chegar perto dos limites do plano grátis.
- Project Settings → *Notifications/Alerts* (se disponível no plano): alertas por e-mail de uso e incidentes.

## Dentro do app (área da liderança)
- Tela **Atividades** (só o administrador principal): trilha de auditoria (quem mudou PIX, lista de acesso,
  pedidos, programações), eventos de segurança (convites errados, bloqueios) e **alertas** não lidos.
  Olhe toda semana e sempre que chegar um alerta.

## GitHub
- *Actions*: execuções vermelhas de **Gerar site** (testes de segurança falharam = nada foi publicado) e de
  **Backup do banco** (backup ou restauração falhou).
- *Security*: alertas do Dependabot e de segredos expostos.
- Conta → *Settings → Security log*: logins e mudanças de configuração.

## Cloudflare
- Pages → *Deployments*: só deve haver implantações vindas do ramo `site` (robô).
- Manage Account → *Audit Log*: mudanças no projeto, membros, tokens.
- Turnstile → *Analytics*: aumento de desafios resolvidos/falhos = robôs tentando.

## Rotina sugerida
| Quando | O quê |
|---|---|
| Toda semana | Tela Atividades/alertas; Actions (backup verde); pedidos do Dependabot |
| Todo mês | Auth logs (falhas/cadastros); baixar 1 backup para guardar offline; Audit Log do Cloudflare e Security log do GitHub |
| A cada atualização do banco | `supabase/testes/rodar_testes.sh` verde no robô; Security Advisor |
| Em incidente | Roteiro em `docs/lgpd/` (agente B): revogar sessões, trocar senhas, avisar titulares se preciso |
