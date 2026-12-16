-- =====================================================================
--  TESTES — autenticação da liderança (agente A). Dados 100% fictícios.
--  Rodar num banco de TESTE já montado (banco.sql + seguranca/*.sql) com:
--    psql ... -v ON_ERROR_STOP=1 -f supabase/testes/autenticacao_teste.sql
--  Falha com RAISE EXCEPTION ('FALHA: ...'); imprime 'OK: ...' quando passa.
--  Reaplica supabase/seguranca/02_a_autenticacao.sql (\ir) para testar a migração.
-- =====================================================================
\set ON_ERROR_STOP 1
set client_min_messages = notice;
reset role;
select set_config('request.jwt.claims', '', false);

-- ---------- utilitários ----------
create or replace function pg_temp.ok(p boolean, p_msg text) returns void language plpgsql as $$
begin
  if p is distinct from true then raise exception 'FALHA: %', p_msg; end if;
  raise notice 'OK: %', p_msg;
end $$;
-- simula o token do usuário (sub, e-mail, sessão, nível de verificação)
create or replace function pg_temp.como(p_uid text, p_email text, p_sessao text, p_aal text default 'aal1')
returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', p_uid, 'email', p_email,
    'session_id', p_sessao, 'aal', p_aal, 'role', 'authenticated')::text, false);
$$;
-- espera um erro
create or replace function pg_temp.falha(p_sql text, p_msg text, p_trecho text default null) returns void
language plpgsql as $$
begin
  begin
    execute p_sql;
  exception when others then
    if p_trecho is not null and position(p_trecho in sqlerrm) = 0 then
      raise exception 'FALHA: % (erro inesperado: %)', p_msg, sqlerrm;
    end if;
    raise notice 'OK: % (bloqueado: %)', p_msg, sqlerrm;
    return;
  end;
  raise exception 'FALHA: % (não foi bloqueado)', p_msg;
end $$;
do $$ begin execute format('grant usage on schema %s to authenticated, anon', pg_my_temp_schema()::regnamespace); end $$;

-- ---------- cenário ANTES da migração (como estava em produção) ----------
alter table public.admins disable trigger proteger_ultimo_admin;
delete from public.admins;
alter table public.admins enable trigger proteger_ultimo_admin;
delete from auth.users where email like '%@teste.com';
update public.seguranca_config set exigir_mfa = false, migracao_user_id_feita = false where id = 1;

insert into auth.users (id, email) values
  ('11111111-1111-1111-1111-111111111111', 'pastor@teste.com'),
  ('22222222-2222-2222-2222-222222222222', 'ana@teste.com'),
  ('66666666-6666-6666-6666-666666666666', 'bia@teste.com');
insert into auth.sessions (id, user_id) values
  ('a1111111-0000-0000-0000-000000000001', '11111111-1111-1111-1111-111111111111'),
  ('a2222222-0000-0000-0000-000000000002', '22222222-2222-2222-2222-222222222222'),
  ('a6666666-0000-0000-0000-000000000006', '66666666-6666-6666-6666-666666666666');
-- produção: 2 admins com conta (aqui: pastor principal, ana comum, bia comum)
insert into public.admins (email, nome, ativado, principal) values
  ('pastor@teste.com', 'Pastor', true, true),
  ('ana@teste.com', 'Ana', true, false),
  ('bia@teste.com', 'Bia', true, false),
  ('orfao@teste.com', 'Órfão', true, true),                 -- ativado SEM conta (porta aberta)
  ('SEU-EMAIL-AQUI@gmail.com', 'Pastor', true, true);       -- seed de exemplo
insert into public.admins (email, ativado, convite_hash, convite_expira) values
  ('velho@teste.com', false, encode(sha256(convert_to('ABCD1234', 'UTF8')), 'hex'), now() + interval '7 days');

\ir ../seguranca/02_a_autenticacao.sql

select pg_temp.ok((select user_id from public.admins where email = 'pastor@teste.com')
                  = '11111111-1111-1111-1111-111111111111', 'migração liga o pastor à conta certa');
select pg_temp.ok((select user_id from public.admins where email = 'ana@teste.com')
                  = '22222222-2222-2222-2222-222222222222', 'migração liga a ana à conta certa');
select pg_temp.ok((select not ativado and not principal and user_id is null from public.admins
                    where email = 'orfao@teste.com'), 'linha ativada sem conta foi desativada');
select pg_temp.ok(exists (select 1 from public.eventos_seguranca
                           where tipo = 'admin_desativado_sem_conta' and email = 'orfao@teste.com'),
                  'desativação registrada como evento de segurança');
select pg_temp.ok(not exists (select 1 from public.admins where email like 'seu-email-aqui%'),
                  'e-mail de exemplo removido da lista');
select pg_temp.ok((select convite_hash is null from public.admins where email = 'velho@teste.com'),
                  'convite antigo (hash sem sal) invalidado');
select pg_temp.ok(not exists (select 1 from public.admins where email <> lower(email)), 'e-mails minúsculos');
-- reaplicar não liga mais nada pelo e-mail (só na 1ª vez)
insert into auth.users (id, email) values ('77777777-7777-7777-7777-777777777777', 'tardio@teste.com');
insert into public.admins (email, ativado) values ('tardio@teste.com', true);
\ir ../seguranca/02_a_autenticacao.sql
select pg_temp.ok((select not ativado and user_id is null from public.admins where email = 'tardio@teste.com'),
                  'reaplicar o SQL não dá acesso pelo e-mail (só desativa)');
select pg_temp.falha($$insert into public.admins (email) values ('X@Y.com'); update public.admins set email = 'Z@Y.COM' where email = 'x@y.com'; alter table public.admins disable trigger admins_normaliza_email; insert into public.admins (email) values ('MAIUSC@teste.com')$$,
                     'e-mail com maiúsculas é recusado pela regra do banco', 'admins_email_minusculo');
select pg_temp.ok((select count(*) = 0 from public.admins where email in ('x@y.com', 'z@y.com', 'MAIUSC@teste.com')),
                  'tentativa com maiúsculas desfeita');
-- o pastor vira DONO (definido pelo banco, não pelo app)
update public.admins set dono = true where email = 'pastor@teste.com';

-- ---------- quem é admin agora ----------
set role authenticated;
select pg_temp.como('11111111-1111-1111-1111-111111111111', 'pastor@teste.com', 'a1111111-0000-0000-0000-000000000001');
select pg_temp.ok(public.is_admin() and public.is_principal(), 'pastor (conta ligada, sessão válida) é admin e principal');
select pg_temp.como('22222222-2222-2222-2222-222222222222', 'ana@teste.com', 'a2222222-0000-0000-0000-000000000002');
select pg_temp.ok(public.is_admin() and not public.is_principal(), 'ana é admin comum');
reset role;

-- 1) tomada por linha órfã: alguém cria conta com o e-mail da linha órfã
insert into auth.users (id, email) values ('99999999-9999-9999-9999-999999999999', 'orfao@teste.com');
insert into auth.sessions (id, user_id) values ('a9999999-0000-0000-0000-000000000009', '99999999-9999-9999-9999-999999999999');
set role authenticated;
select pg_temp.como('99999999-9999-9999-9999-999999999999', 'orfao@teste.com', 'a9999999-0000-0000-0000-000000000009');
select pg_temp.ok(not public.is_admin(), 'conta nova com e-mail de linha órfã NÃO é admin');
select pg_temp.ok(public.ativar_acesso('') = 'invalido', 'linha órfã: ativar sem código é recusado');
select pg_temp.ok(not public.is_admin(), 'linha órfã continua sem acesso');
-- 2) cadastro com o e-mail de um admin ativo, sem convite (outra conta, outro sub)
select pg_temp.como('99999999-9999-9999-9999-999999999999', 'ana@teste.com', 'a9999999-0000-0000-0000-000000000009');
select pg_temp.ok(not public.is_admin(), 'e-mail de admin no token com outra conta NÃO é admin');
select pg_temp.ok(public.ativar_acesso('') = 'invalido', 'ativar sem convite devolve invalido');
-- 4) troca de e-mail no token (e-mail do principal) com outro sub
select pg_temp.como('99999999-9999-9999-9999-999999999999', 'pastor@teste.com', 'a9999999-0000-0000-0000-000000000009', 'aal2');
select pg_temp.ok(not public.is_admin() and not public.is_principal(), 'e-mail do principal no token com outro sub NÃO é admin');
-- sub do pastor sem sessão válida (token forjado/antigo)
select pg_temp.como('11111111-1111-1111-1111-111111111111', 'pastor@teste.com', 'a9999999-0000-0000-0000-000000000009');
select pg_temp.ok(not public.is_admin(), 'sessão de outra pessoa no token não vale');
select pg_temp.como('11111111-1111-1111-1111-111111111111', 'pastor@teste.com', 'nao-e-uuid');
select pg_temp.ok(not public.is_admin(), 'session_id inválido no token não vale');
reset role;

-- 3) conta apagada e recriada com o mesmo e-mail
delete from auth.users where id = '66666666-6666-6666-6666-666666666666';
select pg_temp.ok((select not ativado and user_id is null from public.admins where email = 'bia@teste.com'),
                  'conta apagada: linha desligada e desativada');
insert into auth.users (id, email) values ('68888888-8888-8888-8888-888888888888', 'bia@teste.com');
insert into auth.sessions (id, user_id) values ('a6888888-0000-0000-0000-000000000068', '68888888-8888-8888-8888-888888888888');
set role authenticated;
select pg_temp.como('68888888-8888-8888-8888-888888888888', 'bia@teste.com', 'a6888888-0000-0000-0000-000000000068');
select pg_temp.ok(not public.is_admin(), 'conta recriada com o mesmo e-mail NÃO é admin');
select pg_temp.ok(public.ativar_acesso('') = 'invalido', 'conta recriada precisa de convite novo');
reset role;

-- 5) sessão revogada (sair de todos os aparelhos / troca de senha)
insert into auth.sessions (id, user_id) values ('a1111111-0000-0000-0000-0000000000ff', '11111111-1111-1111-1111-111111111111');
set role authenticated;
select pg_temp.como('11111111-1111-1111-1111-111111111111', 'pastor@teste.com', 'a1111111-0000-0000-0000-0000000000ff');
select pg_temp.ok(public.is_admin(), 'sessão extra do pastor vale');
reset role;
delete from auth.sessions where id = 'a1111111-0000-0000-0000-0000000000ff';
set role authenticated;
select pg_temp.ok(not public.is_admin() and not public.is_principal(), 'sessão revogada perde o acesso na hora');
reset role;

-- 6) verificação em 2 etapas
update public.seguranca_config set exigir_mfa = true where id = 1;
set role authenticated;
select pg_temp.como('22222222-2222-2222-2222-222222222222', 'ana@teste.com', 'a2222222-0000-0000-0000-000000000002', 'aal1');
select pg_temp.ok(not public.is_admin(), 'exigir_mfa ligado + aal1 = sem acesso');
select pg_temp.ok((public.meu_acesso() ->> 'precisa_mfa')::boolean and (public.meu_acesso() ->> 'ativado')::boolean
                  and not (public.meu_acesso() ->> 'liberado')::boolean, 'meu_acesso mostra que precisa do autenticador');
select pg_temp.como('22222222-2222-2222-2222-222222222222', 'ana@teste.com', 'a2222222-0000-0000-0000-000000000002', 'aal2');
select pg_temp.ok(public.is_admin(), 'exigir_mfa ligado + aal2 = acesso');
reset role;
update public.seguranca_config set exigir_mfa = false where id = 1;
-- quem já cadastrou o autenticador precisa de aal2 mesmo sem exigir_mfa
insert into auth.mfa_factors (user_id, status) values ('11111111-1111-1111-1111-111111111111', 'verified');
insert into auth.mfa_factors (user_id, status) values ('22222222-2222-2222-2222-222222222222', 'unverified');
set role authenticated;
select pg_temp.como('11111111-1111-1111-1111-111111111111', 'pastor@teste.com', 'a1111111-0000-0000-0000-000000000001', 'aal1');
select pg_temp.ok(not public.is_admin(), 'com autenticador cadastrado, aal1 não basta');
select pg_temp.ok((public.meu_acesso() ->> 'tem_fator_mfa')::boolean and (public.meu_acesso() ->> 'dono')::boolean,
                  'meu_acesso: pastor tem autenticador e é dono');
select pg_temp.como('22222222-2222-2222-2222-222222222222', 'ana@teste.com', 'a2222222-0000-0000-0000-000000000002', 'aal1');
select pg_temp.ok(public.is_admin(), 'fator NÃO verificado não muda nada (aal1 ainda vale sem exigir_mfa)');
-- ligar exigir_mfa: só principal com aal2
select pg_temp.falha($$select public.definir_exigir_mfa(true)$$, 'admin comum não liga exigir_mfa', 'só o administrador principal');
select pg_temp.como('11111111-1111-1111-1111-111111111111', 'pastor@teste.com', 'a1111111-0000-0000-0000-000000000001', 'aal1');
select pg_temp.falha($$select public.definir_exigir_mfa(true)$$, 'principal com aal1 não liga exigir_mfa', 'só o administrador principal');
reset role;
select coalesce(max(id), 0) as aud0 from public.auditoria \gset
set role authenticated;
select pg_temp.como('11111111-1111-1111-1111-111111111111', 'pastor@teste.com', 'a1111111-0000-0000-0000-000000000001', 'aal2');
select public.definir_exigir_mfa(true);
select public.definir_exigir_mfa(false);
reset role;
select pg_temp.ok((select count(*) = 2 from public.auditoria where tabela = 'seguranca_config' and id > :aud0),
                  'principal com aal2 liga/desliga exigir_mfa e fica na auditoria');
select pg_temp.falha($$set role anon; select public.meu_acesso()$$, 'anon não chama meu_acesso', 'permission denied');
reset role;
set role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', false);
select pg_temp.ok(not public.is_admin() and not public.is_principal(), 'visitante (anon) não é admin');
reset role;

-- 7) convites
set role authenticated;
select pg_temp.como('11111111-1111-1111-1111-111111111111', 'pastor@teste.com', 'a1111111-0000-0000-0000-000000000001', 'aal2');
select public.gerar_convite('Maria@Teste.com ', 'Maria') as cod_maria \gset
select public.gerar_convite('carla@teste.com', 'Carla') as cod_carla \gset
select pg_temp.ok(:'cod_maria' ~ '^[A-HJKMNP-Z2-9]{4}-[A-HJKMNP-Z2-9]{4}-[A-HJKMNP-Z2-9]{4}$',
                  'código com 12 caracteres sem ambiguidade (' || :'cod_maria' || ')');
reset role;
select pg_temp.ok((select bool_and(convite_hash like '$2%') and count(distinct convite_hash) = 2
                     from public.admins where email in ('maria@teste.com', 'carla@teste.com')),
                  'código guardado com hash + sal (bcrypt)');
select pg_temp.ok(position('for update' in pg_get_functiondef('public.ativar_acesso(text)'::regprocedure)) > 0,
                  'ativar_acesso trava a linha (for update) contra tentativas em paralelo');
insert into auth.users (id, email) values
  ('33333333-3333-3333-3333-333333333333', 'maria@teste.com'),
  ('44444444-4444-4444-4444-444444444444', 'carla@teste.com'),
  ('55555555-5555-5555-5555-555555555555', 'fulano@teste.com');
insert into auth.sessions (id, user_id) values
  ('a3333333-0000-0000-0000-000000000003', '33333333-3333-3333-3333-333333333333'),
  ('a4444444-0000-0000-0000-000000000004', '44444444-4444-4444-4444-444444444444'),
  ('a5555555-0000-0000-0000-000000000005', '55555555-5555-5555-5555-555555555555');
set role authenticated;
-- maria: meu_acesso não revela que ela está na lista antes de ativar
select pg_temp.como('33333333-3333-3333-3333-333333333333', 'maria@teste.com', 'a3333333-0000-0000-0000-000000000003');
select pg_temp.ok(not (public.meu_acesso() ->> 'na_lista')::boolean, 'meu_acesso não revela convite pendente');
select pg_temp.ok(public.ativar_acesso('ZZZZ-ZZZZ-ZZZZ') = 'invalido', 'código errado = invalido');
select pg_temp.ok(not public.is_admin(), 'código errado não dá acesso');
-- fulano (fora da lista) recebe exatamente a mesma resposta
select pg_temp.como('55555555-5555-5555-5555-555555555555', 'fulano@teste.com', 'a5555555-0000-0000-0000-000000000005');
select pg_temp.ok(public.ativar_acesso('ZZZZ-ZZZZ-ZZZZ') = 'invalido', 'fora da lista = mesma resposta (invalido)');
select public.excluir_minha_conta();
-- token com o e-mail da maria e o sub do fulano (apagado) não ativa o convite dela
select pg_temp.como('55555555-5555-5555-5555-555555555555', 'maria@teste.com', 'a5555555-0000-0000-0000-000000000005');
select pg_temp.ok(public.ativar_acesso(:'cod_maria') = 'invalido', 'e-mail do token não basta: vale o e-mail da conta');
-- maria com o código certo (minúsculo e sem traços também vale)
select pg_temp.como('33333333-3333-3333-3333-333333333333', 'maria@teste.com', 'a3333333-0000-0000-0000-000000000003');
select pg_temp.ok(public.ativar_acesso(lower(replace(:'cod_maria', '-', ''))) = 'ok', 'código certo ativa o acesso');
select pg_temp.ok(public.is_admin() and not public.is_principal(), 'maria virou admin comum');
select pg_temp.ok(public.ativar_acesso(:'cod_maria') = 'ok', 'chamar de novo continua ok');
reset role;
select pg_temp.ok((select user_id = '33333333-3333-3333-3333-333333333333' and convite_hash is null and tentativas = 0
                     from public.admins where email = 'maria@teste.com'), 'ativação grava o user_id da conta');
-- carla: 5 erros bloqueiam, nem o código certo funciona depois
set role authenticated;
select pg_temp.como('44444444-4444-4444-4444-444444444444', 'carla@teste.com', 'a4444444-0000-0000-0000-000000000004');
select public.ativar_acesso('AAAA-AAAA-AAAA'), public.ativar_acesso('AAAA-AAAA-AAAB'), public.ativar_acesso('AAAA-AAAA-AAAC'),
       public.ativar_acesso('AAAA-AAAA-AAAD'), public.ativar_acesso('AAAA-AAAA-AAAE') \g /dev/null
select pg_temp.ok(public.ativar_acesso(:'cod_carla') = 'invalido', 'bloqueado após 5 erros (mesma resposta invalido)');
select pg_temp.ok(not public.is_admin(), 'convite bloqueado não dá acesso');
-- quem tem conta com o e-mail do convite não consegue apagar o convite
select public.excluir_minha_conta();
reset role;
select pg_temp.ok((select tentativas = 5 from public.admins where email = 'carla@teste.com'),
                  'excluir_minha_conta não apaga o convite de outro (só por user_id)');
select pg_temp.ok(exists (select 1 from public.alertas where tipo = 'convite_bloqueado'), 'alerta de convite bloqueado criado');
select pg_temp.ok((select count(*) >= 5 from public.eventos_seguranca where tipo = 'convite_codigo_errado'),
                  'códigos errados registrados como eventos de segurança');

-- 8) admin comum não vira principal / não mexe na lista
set role authenticated;
select pg_temp.como('22222222-2222-2222-2222-222222222222', 'ana@teste.com', 'a2222222-0000-0000-0000-000000000002', 'aal1');
select pg_temp.falha($$select public.definir_principal('ana@teste.com', true)$$, 'admin comum não se torna principal', 'só o administrador principal');
select pg_temp.falha($$select public.gerar_convite('x@teste.com')$$, 'admin comum não gera convite', 'só o administrador principal');
select pg_temp.falha($$select * from public.equipe_lista()$$, 'admin comum não vê a lista', 'só o administrador principal');
select pg_temp.falha($$update public.admins set principal = true where email = 'ana@teste.com'$$, 'update direto na lista bloqueado', 'permission denied');
select pg_temp.falha($$insert into public.admins (email, ativado, principal) values ('eu@teste.com', true, true)$$, 'insert direto na lista bloqueado', 'permission denied');
select pg_temp.ok((select count(*) from public.admins) = 0, 'admin comum não lê a lista direto');

-- 9) ninguém remove o dono; 10) último principal protegido
select pg_temp.como('11111111-1111-1111-1111-111111111111', 'pastor@teste.com', 'a1111111-0000-0000-0000-000000000001', 'aal2');
select public.definir_principal('ana@teste.com', true);
select pg_temp.ok((select dono and principal and tem_mfa and conta_ligada and tem_conta from public.equipe_lista() where email = 'pastor@teste.com'),
                  'equipe_lista mostra dono, conta ligada e autenticador');
select pg_temp.ok((select tem_conta and not conta_ligada and not ativado from public.equipe_lista() where email = 'bia@teste.com'),
                  'equipe_lista mostra "conta já existe" sem estar ligada');
select pg_temp.ok((select convite_bloqueado from public.equipe_lista() where email = 'carla@teste.com'),
                  'equipe_lista mostra convite bloqueado');
select pg_temp.falha($$select public.definir_principal('carla@teste.com', true)$$,
                     'convite pendente não vira principal', 'ativar o acesso');
select pg_temp.como('22222222-2222-2222-2222-222222222222', 'ana@teste.com', 'a2222222-0000-0000-0000-000000000002', 'aal1');
select pg_temp.ok(public.is_principal(), 'ana agora é principal');
select pg_temp.falha($$delete from public.admins where email = 'pastor@teste.com'$$, 'principal não remove o dono', 'dono');
select pg_temp.falha($$select public.definir_principal('pastor@teste.com', false)$$, 'principal não rebaixa o dono', 'dono');
select public.definir_principal('ana@teste.com', false);
select pg_temp.ok(not public.is_principal(), 'principal comum pode deixar de ser principal');
select pg_temp.como('11111111-1111-1111-1111-111111111111', 'pastor@teste.com', 'a1111111-0000-0000-0000-000000000001', 'aal2');
select pg_temp.falha($$select public.excluir_minha_conta()$$, 'o dono não exclui a própria linha pelo app', 'dono');
delete from public.admins where email = 'maria@teste.com';
select pg_temp.ok(not exists (select 1 from public.admins where email = 'maria@teste.com'), 'principal remove admin comum');
reset role;
select set_config('request.jwt.claims', '', false);   -- SQL Editor: sem token
-- sem dono, o último principal continua protegido
update public.admins set dono = false where email = 'pastor@teste.com';
set role authenticated;
select pg_temp.como('11111111-1111-1111-1111-111111111111', 'pastor@teste.com', 'a1111111-0000-0000-0000-000000000001', 'aal2');
select pg_temp.falha($$select public.definir_principal('pastor@teste.com', false)$$, 'último principal não se rebaixa', 'último administrador principal');
reset role;
select set_config('request.jwt.claims', '', false);
select pg_temp.falha($$delete from public.admins where email = 'pastor@teste.com'$$, 'último principal não é apagado nem pelo banco', 'último administrador');
update public.admins set dono = true where email = 'pastor@teste.com';
select pg_temp.falha($$delete from public.admins where email = 'pastor@teste.com'$$, 'dono só sai depois de desmarcado no banco', 'dono');
-- a ana exclui a própria conta (admin comum): sai da lista
set role authenticated;
select pg_temp.como('22222222-2222-2222-2222-222222222222', 'ana@teste.com', 'a2222222-0000-0000-0000-000000000002', 'aal1');
select public.excluir_minha_conta();
reset role;
select pg_temp.ok(not exists (select 1 from public.admins where email = 'ana@teste.com')
                  and not exists (select 1 from auth.users where id = '22222222-2222-2222-2222-222222222222'),
                  'excluir_minha_conta apaga a linha e a conta (por user_id)');
select set_config('request.jwt.claims', '', false);
do $$ begin raise notice 'OK: TODOS OS TESTES DE AUTENTICAÇÃO PASSARAM'; end $$;
