-- =====================================================================
--  TESTES — auditoria, PIX, exclusão acidental, restauração, Storage, monitoramento (agente C)
--  Banco de teste: banco.sql + seguranca_config (stub ou 02_a) + 01_c_auditoria.sql + 04_c_admin.sql
--  (e, na integração, os demais arquivos de supabase/seguranca/).
--  Uso: psql ... -v ON_ERROR_STOP=1 -f supabase/testes/admin_teste.sql
--  Falha com RAISE EXCEPTION 'FALHA: ...'; cada verificação que passa imprime 'OK: ...'.
--  Dados 100% fictícios.
-- =====================================================================
\set ON_ERROR_STOP 1
set client_min_messages = notice;

-- ---------- utilitários do teste ----------
create or replace function pg_temp.ok(p boolean, p_msg text) returns void language plpgsql as $$
begin
  if p is distinct from true then raise exception 'FALHA: %', p_msg; end if;
  raise notice 'OK: %', p_msg;
end $$;

-- executa p_sql e exige erro cuja mensagem contenha p_trecho (ou qualquer erro, se p_trecho for null)
create or replace function pg_temp.erro(p_sql text, p_trecho text, p_msg text) returns void language plpgsql as $$
begin
  begin
    execute p_sql;
  exception when others then
    if p_trecho is null or sqlerrm ilike '%' || p_trecho || '%' then
      raise notice 'OK: % (erro: %)', p_msg, sqlerrm;
      return;
    end if;
    raise exception 'FALHA: % — erro inesperado: %', p_msg, sqlerrm;
  end;
  raise exception 'FALHA: % — deveria ter dado erro', p_msg;
end $$;

-- monta o token (JWT) de uma pessoa: email, sub, session_id, aal, amr
create or replace function pg_temp.entrar(p_email text, p_amr jsonb default null, p_aal text default 'aal2')
returns void language plpgsql as $$
declare u uuid; s uuid;
begin
  select id into u from auth.users where email = p_email;
  select id into s from auth.sessions where user_id = u order by created_at desc limit 1;
  perform set_config('request.jwt.claims', jsonb_build_object(
    'email', p_email, 'sub', u, 'session_id', s, 'aal', p_aal, 'role', 'authenticated',
    'amr', coalesce(p_amr, jsonb_build_array(jsonb_build_object(
             'method', 'password', 'timestamp', extract(epoch from now())::bigint)))
  )::text, false);
end $$;


-- ---------- preparação (como dono do banco) ----------
reset role;
select set_config('request.jwt.claims', '', false);
insert into auth.users (id, email) values
  ('c0000000-0000-0000-0000-000000000001', 'pastor@teste.com'),
  ('c0000000-0000-0000-0000-000000000002', 'lider2@teste.com'),
  ('c0000000-0000-0000-0000-000000000003', 'estranho@teste.com')
on conflict do nothing;
insert into auth.sessions (id, user_id, aal) values
  ('d0000000-0000-0000-0000-000000000001', 'c0000000-0000-0000-0000-000000000001', 'aal2'),
  ('d0000000-0000-0000-0000-000000000002', 'c0000000-0000-0000-0000-000000000002', 'aal2'),
  ('d0000000-0000-0000-0000-000000000003', 'c0000000-0000-0000-0000-000000000003', 'aal1')
on conflict do nothing;
insert into auth.mfa_factors (user_id) values ('c0000000-0000-0000-0000-000000000001'),
                                              ('c0000000-0000-0000-0000-000000000002');
set app.sistema = '1';   -- (só a preparação) evita registrar a ativação do 2º admin no teste
-- pastor@teste.com (seed) = principal; lider2 = liderança comum. (O 02_a desativa linhas sem conta
-- ligada; aqui as contas já existem, então reativa e liga ao ID logo abaixo.)
insert into public.admins (email, nome, ativado, principal) values ('pastor@teste.com', 'Pastor', true, true)
on conflict (email) do update set ativado = true, principal = true;
insert into public.admins (email, nome, ativado, principal) values ('lider2@teste.com', 'Líder Dois', true, false)
on conflict (email) do update set ativado = true, principal = false;
-- Se o agente A já ligou admins ao ID da conta (admins.user_id), preenche
do $$
begin
  if exists (select 1 from information_schema.columns
              where table_schema = 'public' and table_name = 'admins' and column_name = 'user_id') then
    execute $q$update public.admins a set user_id = u.id from auth.users u where lower(u.email) = lower(a.email)$q$;
  end if;
end $$;
reset app.sistema;
insert into public.pedidos_oracao (nome, telefone, pedido, consentiu) values
  ('Fulano Ficticio', '11900000001', 'Pedido ficticio um', true),
  ('Beltrana Ficticia', '11900000002', 'Pedido ficticio dois', true),
  ('Ciclano Ficticio', '11900000003', 'Pedido ficticio tres', true);
insert into public.eventos (titulo, data) values ('Evento ficticio A', current_date + 3), ('Evento ficticio B', current_date + 4);
update public.configuracoes set pix_chave = 'chave-antiga@teste.com', pix_favorecido = 'Igreja Ficticia' where id = 1;
update public.seguranca_config set exigir_mfa = false where id = 1;

select pg_temp.entrar('pastor@teste.com'); set role authenticated;
select pg_temp.ok(public.is_principal(), 'pastor@teste.com é administrador principal');
reset role;
select pg_temp.entrar('lider2@teste.com'); set role authenticated;
select pg_temp.ok(public.is_admin() and not public.is_principal(), 'lider2 é liderança comum (não principal)');
reset role;

-- =====================================================================
-- PIX
-- =====================================================================
select pg_temp.entrar('lider2@teste.com'); set role authenticated;
update public.configuracoes set pix_chave = 'chave-do-golpista@teste.com', pix_favorecido = 'Golpista' where id = 1;
update public.configuracoes set endereco = 'Rua Ficticia, 10' where id = 1;
reset role;
select pg_temp.ok((select pix_chave from public.configuracoes) = 'chave-antiga@teste.com',
                  'líder comum NÃO altera a chave PIX (update direto ignorado)');
select pg_temp.ok((select endereco from public.configuracoes) = 'Rua Ficticia, 10',
                  'líder comum continua alterando os outros dados da igreja');
select pg_temp.ok(exists (select 1 from public.eventos_seguranca where tipo = 'pix_bloqueado' and email = 'lider2@teste.com'),
                  'tentativa de alterar o PIX registrada em eventos_seguranca');
select pg_temp.ok(exists (select 1 from public.alertas where tipo = 'pix' and mensagem like 'Tentativa BLOQUEADA%lider2@teste.com%'),
                  'alerta ao principal sobre a tentativa bloqueada');

select pg_temp.entrar('pastor@teste.com'); set role authenticated;
update public.configuracoes set pix_chave = 'chave-nova@teste.com' where id = 1;
select pg_temp.erro($$update public.configuracoes set pix_qr_url = 'https://site-falso.example/qr.png' where id = 1$$,
                    'QR Code inválida', 'QR Code de endereço externo rejeitado');
select pg_temp.erro($$update public.configuracoes set pix_qr_url = 'https://nljoactpuhkaknzoeoqj.supabase.co/storage/v1/object/public/publico/outra/1.png' where id = 1$$,
                    'QR Code inválida', 'QR Code fora da pasta pix/ rejeitado');
select pg_temp.erro($$update public.configuracoes set pix_qr_path = '../segredo.png' where id = 1$$,
                    'Caminho da imagem', 'pix_qr_path inválido rejeitado');
select pg_temp.erro($$update public.configuracoes set pix_qr_path = 'pix/abc.svg' where id = 1$$,
                    'Caminho da imagem', 'pix_qr_path com extensão/nome inválido rejeitado');
update public.configuracoes
   set pix_qr_url = 'https://nljoactpuhkaknzoeoqj.supabase.co/storage/v1/object/public/publico/pix/1765900000000.png',
       pix_qr_path = 'pix/1765900000000.png' where id = 1;
select pg_temp.erro($$delete from public.configuracoes where id = 1$$, null, 'DELETE em configuracoes bloqueado (principal)');
reset role;
select pg_temp.ok((select pix_chave from public.configuracoes) = 'chave-nova@teste.com', 'principal altera a chave PIX');
select pg_temp.ok(exists (select 1 from public.auditoria where tabela = 'configuracoes' and operacao = 'PIX'
                            and antes ->> 'pix_chave' = 'chave-antiga@teste.com'
                            and depois ->> 'pix_chave' = 'chave-nova@teste.com'
                            and quem_email = 'pastor@teste.com'),
                  'auditoria do PIX com antes/depois e autor');
select pg_temp.ok(exists (select 1 from public.alertas where tipo = 'pix'
                            and mensagem like 'Chave PIX alterada por pastor@teste.com em %: chave-antiga@teste.com → chave-nova@teste.com'),
                  'alerta "Chave PIX alterada por ... antes → depois"');
select pg_temp.ok((select pix_qr_path from public.configuracoes) = 'pix/1765900000000.png', 'QR Code do Storage do projeto aceito');
select pg_temp.erro($$delete from public.configuracoes where id = 1$$, 'não podem ser apagados', 'DELETE em configuracoes bloqueado até no SQL Editor');
select pg_temp.erro($$truncate public.configuracoes$$, null, 'TRUNCATE em configuracoes bloqueado');

-- Confirmação adicional: exigir_mfa = true → só com verificação TOTP recente (amr)
update public.seguranca_config set exigir_mfa = true where id = 1;
select pg_temp.entrar('pastor@teste.com'); set role authenticated;
select pg_temp.erro($$update public.configuracoes set pix_chave = 'sem-totp@teste.com' where id = 1$$,
                    'autenticador', 'exigir_mfa=true: sem TOTP recente no token, PIX bloqueado');
reset role;
select pg_temp.entrar('pastor@teste.com', jsonb_build_array(
  jsonb_build_object('method', 'totp', 'timestamp', extract(epoch from now() - interval '20 minutes')::bigint),
  jsonb_build_object('method', 'password', 'timestamp', extract(epoch from now() - interval '1 hour')::bigint)));
set role authenticated;
select pg_temp.erro($$update public.configuracoes set pix_chave = 'totp-velho@teste.com' where id = 1$$,
                    'autenticador', 'exigir_mfa=true: TOTP de 20 min atrás não vale');
reset role;
select pg_temp.entrar('pastor@teste.com', jsonb_build_array(
  jsonb_build_object('method', 'totp', 'timestamp', extract(epoch from now() - interval '1 minute')::bigint),
  jsonb_build_object('method', 'password', 'timestamp', extract(epoch from now() - interval '1 hour')::bigint)));
set role authenticated;
update public.configuracoes set pix_chave = 'com-totp@teste.com' where id = 1;
update public.configuracoes set sobre = 'Texto ficticio' where id = 1;
reset role;
select pg_temp.ok((select pix_chave from public.configuracoes) = 'com-totp@teste.com',
                  'exigir_mfa=true: com TOTP recente (amr) o principal altera o PIX');
select pg_temp.entrar('lider2@teste.com'); set role authenticated;
update public.configuracoes set sobre = 'Texto ficticio 2' where id = 1;
reset role;
select pg_temp.ok((select sobre from public.configuracoes) = 'Texto ficticio 2',
                  'exigir_mfa=true: dados que não são PIX continuam sem TOTP');
update public.seguranca_config set exigir_mfa = false where id = 1;

-- =====================================================================
-- EXCLUSÃO EM MASSA, AUDITORIA DE EXCLUSÃO E RESTAURAÇÃO
-- =====================================================================
select pg_temp.entrar('lider2@teste.com'); set role authenticated;
select pg_temp.erro($$delete from public.pedidos_oracao where id > 0$$, 'um item de cada vez', 'delete em massa de pedidos bloqueado');
select pg_temp.erro($$delete from public.eventos where id > 0$$, 'um item de cada vez', 'delete em massa de eventos bloqueado');
select pg_temp.erro($$delete from public.categorias where id > 0$$, 'um item de cada vez', 'delete em massa de categorias bloqueado');
delete from public.pedidos_oracao where nome = 'Beltrana Ficticia';
delete from public.eventos where titulo = 'Evento ficticio B';
update public.pedidos_oracao set status = 'atendido' where nome = 'Fulano Ficticio';
reset role;
select pg_temp.ok((select count(*) from public.pedidos_oracao) = 2, 'delete de 1 pedido permitido');
select pg_temp.ok(exists (select 1 from public.auditoria where tabela = 'pedidos_oracao' and operacao = 'DELETE'
                            and antes ->> 'pedido' = 'Pedido ficticio dois' and antes ->> 'telefone' = '11900000002'
                            and quem_email = 'lider2@teste.com'),
                  'exclusão de pedido auditada com a linha completa');
select pg_temp.ok(exists (select 1 from public.auditoria where tabela = 'eventos' and operacao = 'DELETE'
                            and antes ->> 'titulo' = 'Evento ficticio B'),
                  'exclusão de evento auditada com a linha completa');
select pg_temp.ok(exists (select 1 from public.auditoria where tabela = 'pedidos_oracao' and operacao = 'UPDATE'
                            and antes ->> 'status' = 'aberto' and depois ->> 'status' = 'atendido'
                            and not (depois ? 'pedido')),
                  'mudança de status de pedido auditada (sem copiar o texto do pedido)');

-- restauração: só o principal
select id as aud_pedido from public.auditoria where tabela = 'pedidos_oracao' and operacao = 'DELETE' order by id desc limit 1 \gset
select id as aud_evento from public.auditoria where tabela = 'eventos' and operacao = 'DELETE' order by id desc limit 1 \gset
select pg_temp.entrar('lider2@teste.com'); set role authenticated;
select pg_temp.erro(format('select public.restaurar_da_auditoria(%s)', :aud_pedido), 'principal', 'líder comum não restaura');
reset role;
select pg_temp.entrar('pastor@teste.com'); set role authenticated;
select public.restaurar_da_auditoria(:aud_pedido);
select public.restaurar_da_auditoria(:aud_evento);
select pg_temp.erro(format('select public.restaurar_da_auditoria(%s)', :aud_pedido), 'já foi restaurado', 'não restaura duas vezes');
reset role;
select pg_temp.ok(exists (select 1 from public.pedidos_oracao where nome = 'Beltrana Ficticia' and pedido = 'Pedido ficticio dois'
                            and telefone = '11900000002'
                            and id = (select (antes ->> 'id')::bigint from public.auditoria where id = :aud_pedido)
                            and criado_em = (select (antes ->> 'criado_em')::timestamptz from public.auditoria where id = :aud_pedido)),
                  'pedido restaurado com o mesmo id e dados');
select pg_temp.ok(exists (select 1 from public.eventos where titulo = 'Evento ficticio B'), 'evento restaurado');
select pg_temp.ok((select count(*) from pg_trigger where tgrelid = 'public.pedidos_oracao'::regclass and not tgisinternal and tgenabled = 'D') = 0,
                  'gatilhos dos pedidos religados após a restauração');
-- envio anônimo continua funcionando depois da restauração
set role anon;
insert into public.pedidos_oracao (nome, telefone, pedido, consentiu) values ('Anonimo Ficticio', '11900000009', 'Pedido ficticio anonimo', true);
reset role;
select pg_temp.ok(exists (select 1 from public.pedidos_oracao where nome = 'Anonimo Ficticio' and status = 'aberto'),
                  'envio anônimo de pedido continua funcionando');

-- limpeza de pedidos antigos (rotina interna que apaga vários) continua funcionando
insert into public.pedidos_oracao (nome, telefone, pedido, consentiu) values
  ('Antigo Um', '11900000011', 'Pedido ficticio antigo 1', true),
  ('Antigo Dois', '11900000012', 'Pedido ficticio antigo 2', true);
-- (preparação: envelhece os pedidos direto, sem os gatilhos que protegem datas/status)
alter table public.pedidos_oracao disable trigger user;
update public.pedidos_oracao set status = 'atendido', atendido_em = now() - interval '10 years',
       criado_em = now() - interval '10 years' where nome like 'Antigo %';
alter table public.pedidos_oracao enable trigger user;
select pg_temp.entrar('lider2@teste.com'); set role authenticated;
select pg_temp.ok(public.limpar_pedidos_antigos() >= 2, 'limpar_pedidos_antigos apaga vários (app.sistema) com o bloqueio ativo');
reset role;
select pg_temp.ok(not exists (select 1 from public.auditoria where tabela = 'pedidos_oracao' and operacao = 'DELETE_SISTEMA'
                                and antes ? 'pedido'),
                  'limpeza automática não copia o texto dos pedidos para a auditoria');

-- =====================================================================
-- RECORRÊNCIAS continuam funcionando com o bloqueio ativo
-- =====================================================================
select pg_temp.entrar('lider2@teste.com'); set role authenticated;
insert into public.programacoes_recorrentes (titulo, dia_semana, frequencia, hora_inicio, data_inicio)
values ('Culto Ficticio Semanal', 0, 'semanal', '19:00', current_date);
reset role;
select id as regra from public.programacoes_recorrentes where titulo = 'Culto Ficticio Semanal' \gset
select pg_temp.ok((select count(*) from public.eventos where recorrencia_id = :regra) >= 15,
                  'regra semanal gera os eventos futuros');
select pg_temp.ok(not exists (select 1 from public.auditoria where tabela = 'eventos' and depois ->> 'recorrencia_id' = :'regra'),
                  'eventos gerados automaticamente não são registrados um a um');
select pg_temp.ok(exists (select 1 from public.auditoria where tabela = 'programacoes_recorrentes' and operacao = 'INSERT'
                            and registro = :'regra'), 'criação da regra auditada');
select pg_temp.entrar('lider2@teste.com'); set role authenticated;
update public.programacoes_recorrentes set hora_inicio = '18:30' where id = :regra;
reset role;
select pg_temp.ok((select bool_and(hora_inicio = '18:30') from public.eventos where recorrencia_id = :regra and data >= current_date),
                  'mudar a regra atualiza os eventos futuros');
select pg_temp.entrar('lider2@teste.com'); set role authenticated;
update public.programacoes_recorrentes set dia_semana = 3 where id = :regra;   -- muda o dia: apaga vários e recria
reset role;
select pg_temp.ok((select count(*) from public.eventos where recorrencia_id = :regra and extract(dow from data) = 0 and data >= current_date) = 0
                  and (select count(*) from public.eventos where recorrencia_id = :regra and extract(dow from data) = 3) >= 15,
                  'mudar o dia da regra troca os eventos futuros (apagar vários pelo gatilho continua liberado)');
select pg_temp.entrar('lider2@teste.com'); set role authenticated;
delete from public.programacoes_recorrentes where id = :regra;
reset role;
select pg_temp.ok((select count(*) from public.eventos where recorrencia_id = :regra or (titulo = 'Culto Ficticio Semanal' and data >= current_date)) = 0,
                  'excluir a regra apaga os eventos futuros');
select pg_temp.ok(exists (select 1 from public.auditoria where tabela = 'programacoes_recorrentes' and operacao = 'DELETE'
                            and registro = :'regra'), 'exclusão da regra auditada');
-- geração manual / agendamento diário
select pg_temp.entrar('lider2@teste.com'); set role authenticated;
insert into public.programacoes_recorrentes (titulo, dia_semana, frequencia, semana_do_mes, hora_inicio, data_inicio)
values ('Culto da Familia Ficticio', 0, 'mensal', 2, '18:00', current_date);
select public.gerar_eventos_recorrentes(120);
reset role;
select id as regra2 from public.programacoes_recorrentes where titulo = 'Culto da Familia Ficticio' \gset
select pg_temp.ok((select count(*) from public.eventos where recorrencia_id = :regra2) >= 3, 'regra mensal (2º domingo) gera eventos');

-- encerrar_recorrencia_a_partir ("excluir esta e as próximas")
select min(data) + 28 as corte from public.eventos where recorrencia_id = :regra2 \gset
select (select count(*) from public.eventos where recorrencia_id = :regra2 and data < :'corte') as antes_corte \gset
select pg_temp.entrar('lider2@teste.com'); set role authenticated;
select pg_temp.erro(format('delete from public.eventos where recorrencia_id = %s and data >= %L', :regra2, :'corte'),
                    'um item de cada vez', 'apagar "esta e as próximas" direto pela tabela é bloqueado');
select pg_temp.ok(public.encerrar_recorrencia_a_partir(:regra2, :'corte') >= 1, 'encerrar_recorrencia_a_partir apaga as próximas');
reset role;
select pg_temp.ok((select count(*) from public.eventos where recorrencia_id = :regra2 and data >= :'corte') = 0
                  and (select count(*) from public.eventos where recorrencia_id = :regra2) = :antes_corte
                  and (select data_fim from public.programacoes_recorrentes where id = :regra2) = :'corte'::date - 1,
                  'regra encerrada na véspera; datas anteriores ficam');
select pg_temp.ok(exists (select 1 from public.auditoria where operacao = 'ENCERRAR_A_PARTIR' and registro = :'regra2'
                            and jsonb_array_length(antes -> 'eventos_apagados') >= 1),
                  'encerramento auditado com os eventos apagados');
select pg_temp.entrar('lider2@teste.com'); set role authenticated;
select public.encerrar_recorrencia_a_partir(:regra2, current_date - 1);
reset role;
select pg_temp.ok(not exists (select 1 from public.programacoes_recorrentes where id = :regra2),
                  'encerrar a partir do início remove a regra inteira');
set role anon;
select pg_temp.erro(format('select public.encerrar_recorrencia_a_partir(%s, current_date)', :regra2), 'permission denied',
                    'anon não chama encerrar_recorrencia_a_partir');
reset role;

-- =====================================================================
-- AUDITORIA: imutável, só o principal lê; funções de registro fechadas
-- =====================================================================
select pg_temp.entrar('lider2@teste.com'); set role authenticated;
select pg_temp.ok((select count(*) from public.auditoria) = 0, 'líder comum não lê a auditoria');
select pg_temp.ok((select count(*) from public.eventos_seguranca) = 0, 'líder comum não lê eventos de segurança');
select pg_temp.ok((select count(*) from public.alertas) = 0, 'líder comum não lê alertas');
select pg_temp.erro($$select public.registrar_auditoria('x', 'y', '1', null, null)$$, 'permission denied',
                    'líder comum não grava auditoria falsa');
select pg_temp.erro($$select public.criar_alerta('x', 'falso')$$, 'permission denied', 'líder comum não cria alerta falso');
select public.registrar_evento_seguranca('teste_app', 'lider2@teste.com', '{"motivo":"teste"}');
select pg_temp.erro($$select public.resumo_seguranca()$$, 'principal', 'líder comum não vê o resumo de segurança');
reset role;
select pg_temp.ok(exists (select 1 from public.eventos_seguranca where tipo = 'teste_app' and detalhe ->> '_quem' = 'lider2@teste.com'),
                  'app logado registra evento de segurança (com o autor do token)');

select pg_temp.entrar('pastor@teste.com'); set role authenticated;
select pg_temp.ok((select count(*) from public.auditoria) > 5, 'principal lê a auditoria');
select pg_temp.ok((select count(*) from public.eventos_seguranca) >= 1, 'principal lê eventos de segurança');
select pg_temp.erro($$update public.auditoria set quem_email = 'outro@teste.com'$$, 'permission denied', 'principal não altera a auditoria');
select pg_temp.erro($$delete from public.auditoria$$, 'permission denied', 'principal não apaga a auditoria');
select pg_temp.erro($$delete from public.eventos_seguranca$$, 'permission denied', 'principal não apaga eventos de segurança');
select pg_temp.erro($$delete from public.alertas$$, 'permission denied', 'principal não apaga alertas');
select pg_temp.erro($$update public.alertas set mensagem = 'trocada'$$, 'permission denied', 'principal não altera o texto do alerta');
update public.alertas set lido = true where tipo = 'pix';
select pg_temp.ok((select count(*) from public.alertas where tipo = 'pix' and not lido) = 0, 'principal marca alerta como lido');
select pg_temp.ok((public.resumo_seguranca() ->> 'total_24h')::int >= 2
                  and (public.resumo_seguranca() -> 'eventos_24h' ->> 'pix_bloqueado')::int >= 1,
                  'resumo_seguranca traz contagens por tipo');
reset role;
select pg_temp.erro($$delete from public.auditoria where id = 1$$, 'não pode ser alterado', 'auditoria imutável até no SQL Editor');
select pg_temp.erro($$truncate public.auditoria$$, 'não pode ser alterado', 'TRUNCATE da auditoria bloqueado');
select pg_temp.ok((public.limpar_auditoria() ->> 'auditoria')::int = 0, 'limpeza de retenção (2 anos) roda');

-- anon: nada disso
set role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', false);
select pg_temp.erro($$select count(*) from public.auditoria$$, 'permission denied', 'anon não lê auditoria');
select pg_temp.erro($$select count(*) from public.eventos_seguranca$$, 'permission denied', 'anon não lê eventos de segurança');
select pg_temp.erro($$select count(*) from public.alertas$$, 'permission denied', 'anon não lê alertas');
select pg_temp.erro($$select public.registrar_auditoria('x', 'y', '1', null, null)$$, 'permission denied', 'anon não chama registrar_auditoria');
select pg_temp.erro($$select public.registrar_evento_seguranca('x', null, null)$$, 'permission denied', 'anon não chama registrar_evento_seguranca');
select pg_temp.erro($$select public.criar_alerta('x', 'y')$$, 'permission denied', 'anon não chama criar_alerta');
select pg_temp.erro($$select public.resumo_seguranca()$$, 'permission denied', 'anon não chama resumo_seguranca');
select pg_temp.erro($$select public.restaurar_da_auditoria(1)$$, 'permission denied', 'anon não chama restaurar_da_auditoria');
do $$ begin  -- sem permissão (05_d) ou nenhuma linha pela RLS: os dois resultados servem
  update public.configuracoes set pix_chave = 'anon@teste.com' where id = 1;
exception when insufficient_privilege then null;
end $$;
reset role;
select pg_temp.ok((select pix_chave from public.configuracoes) = 'com-totp@teste.com', 'anon não altera o PIX');

-- =====================================================================
-- ADMINS auditado sem o código do convite
-- =====================================================================
select pg_temp.entrar('pastor@teste.com'); set role authenticated;
select public.gerar_convite('convidado@teste.com', 'Convidado Ficticio') is not null as convite \gset
reset role;
select pg_temp.ok(exists (select 1 from public.auditoria where tabela = 'admins' and registro = 'convidado@teste.com')
                  and not exists (select 1 from public.auditoria where tabela = 'admins'
                                   and (coalesce(antes, '{}') ? 'convite_hash' or coalesce(depois, '{}') ? 'convite_hash')),
                  'convite auditado sem gravar convite_hash');

-- =====================================================================
-- STORAGE: pasta pix/ só o principal; sem listagem pública
-- =====================================================================
select pg_temp.entrar('lider2@teste.com'); set role authenticated;
select pg_temp.erro($$insert into storage.objects (bucket_id, name) values ('publico', 'pix/1765900000001.png')$$,
                    'row-level security', 'líder comum não envia arquivo na pasta pix/');
insert into storage.objects (bucket_id, name) values ('publico', 'fotos/1765900000002.png');
reset role;
select pg_temp.entrar('pastor@teste.com'); set role authenticated;
insert into storage.objects (bucket_id, name) values ('publico', 'pix/1765900000003.png');
select pg_temp.erro($$insert into storage.objects (bucket_id, name) values ('publico', 'pix/nome-livre.html')$$,
                    'row-level security', 'principal também não envia nome/extensão livre em pix/');
reset role;
select pg_temp.entrar('lider2@teste.com'); set role authenticated;
delete from storage.objects where name = 'pix/1765900000003.png';
select pg_temp.erro($$update storage.objects set name = 'pix/1765900000004.png' where name = 'fotos/1765900000002.png'$$,
                    'row-level security', 'líder comum não move arquivo para pix/');
reset role;
select pg_temp.ok(exists (select 1 from storage.objects where name = 'pix/1765900000003.png'), 'líder comum não apaga arquivo de pix/');
set role anon;
select pg_temp.ok((select count(*) from storage.objects) = 0, 'visitante não lista os arquivos do bucket');
reset role;
select pg_temp.entrar('pastor@teste.com'); set role authenticated;
delete from storage.objects where name = 'pix/1765900000003.png';
reset role;
select pg_temp.ok(not exists (select 1 from storage.objects where name = 'pix/1765900000003.png'), 'principal apaga arquivo de pix/');

select set_config('request.jwt.claims', '', false);
do $$ begin raise notice 'OK: TODOS OS TESTES DO AGENTE C PASSARAM'; end $$;
