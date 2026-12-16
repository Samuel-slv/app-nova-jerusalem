# Roteiro de incidente de segurança com dados pessoais

> **RASCUNHO PARA REVISÃO JURÍDICA.** Este roteiro não substitui orientação de advogado e não declara conformidade com a LGPD.
> Base: LGPD art. 48 e Resolução CD/ANPD nº 15/2024 (Regulamento de Comunicação de Incidente de Segurança). Confirme os prazos atuais no site da ANPD.

## 1. Quem decide
- **Responsável pela decisão:** o administrador principal (pastor/presidente) junto com o encarregado de dados (nome e contato em "Dados da igreja" no app; se ainda "a informar", o administrador principal assume).
- **Quem executa a parte técnica:** quem tem acesso ao painel do Supabase, à Cloudflare e ao GitHub (anote os nomes aqui: ______).

## 2. Primeiras horas: conter
1. **Tirar acessos:** na Área da Liderança > Lista de acesso, remova quem não deveria ter acesso. No Supabase > Authentication > Users, apague/bloqueie contas suspeitas (encerra as sessões; o banco confere a sessão a cada pedido).
2. **Trocar chaves e senhas:**
   - Supabase > Project Settings > API: gere nova chave de serviço (service_role) e, se houver suspeita, nova chave JWT (todos saem). Atualize os segredos das Edge Functions e do GitHub Actions.
   - Senha do banco (Supabase > Database), senhas e MFA das contas do Supabase, Cloudflare, GitHub e do e-mail principal.
   - `TURNSTILE_SECRET` (Cloudflare > Turnstile) se houver suspeita de vazamento.
3. **Se o site foi alterado:** volte o ramo de publicação para o último commit confiável e republique.
4. **Preservar provas:** não apague registros. Exporte a tabela `auditoria`, `eventos_seguranca` e os logs do Supabase/Cloudflare do período.

## 3. Avaliar (até 2 dias)
- Quais dados? (pedidos de oração = **dados sensíveis**: saúde, religião; telefones; e-mails da liderança)
- Quantas pessoas? Desde quando? Os dados saíram (vazamento) ou só foram alterados/apagados?
- Pode causar **risco ou dano relevante** (discriminação, constrangimento, golpe pelo WhatsApp)? Dados sensíveis tendem a indicar que sim.

## 4. Comunicar
- **ANPD:** se houver risco ou dano relevante, comunicar em até **3 dias úteis** a partir de quando a igreja soube que o incidente afetou dados pessoais, pelo formulário de comunicação de incidente no site da ANPD (gov.br/anpd). Informações que faltarem podem ser complementadas depois, dentro do prazo do regulamento. (Agentes de pequeno porte podem ter prazos diferenciados: confirmar com o jurídico.)
- **Titulares:** no mesmo prazo, em linguagem simples, pelo WhatsApp/telefone informado no pedido (quando houver) e por aviso no app/site.

### Modelo de mensagem ao titular
> Olá, aqui é a [igreja]. No dia [data] identificamos [o que aconteceu, em uma frase]. Os dados envolvidos podem incluir [nome / telefone / texto do pedido de oração]. Já [o que foi feito: bloqueamos o acesso, trocamos as senhas...]. Recomendamos [ex.: desconfiar de mensagens pedindo dinheiro em nome da igreja]. Dúvidas ou pedidos: [contato do encarregado]. Pedimos desculpas pelo ocorrido.

## 5. Registrar (sempre, mesmo sem comunicar)
Guarde por no mínimo 5 anos (Res. 15/2024): data em que soube, data do incidente, descrição, dados e pessoas afetadas, avaliação de risco, medidas tomadas, se comunicou ANPD/titulares (e quando) ou por que não comunicou.

| Data que soube | Descrição | Dados/pessoas | Risco | Medidas | Comunicado? quando |
|---|---|---|---|---|---|
| | | | | | |

## 6. Depois
Revise o que falhou, ajuste permissões/configurações e atualize este roteiro.
