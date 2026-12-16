-- =====================================================================
--  TESTES — pedidos de oração, mural e LGPD (agente B). Dados 100% fictícios.
--  Uso: banco local = banco.sql + (stubs/arquivos 01_c, 02_a) + seguranca/03_b_pedidos.sql
--    psql ... -v ON_ERROR_STOP=1 -f supabase/testes/pedidos_teste.sql
--  Falha com RAISE EXCEPTION; imprime 'OK: ...' quando passa. Roda dentro de uma transação
--  que é desfeita no fim (não deixa sujeira).
-- =====================================================================
\set ON_ERROR_STOP 1
begin;

-- ---------- preparação ----------
reset role;
select set_config('app.sistema', '1', false); delete from public.pedidos_oracao; select set_config('app.sistema', '', false);
update public.pedidos_config set limite_telefone_hora = 3, limite_origem_hora = 10, limite_global_10min = 120,
       meses_guardar_abertos = 6, meses_guardar_encerrados = 12 where id = 1;
update public.seguranca_config set exigir_captcha_pedidos = false where id = 1;
update public.configuracoes set mural_aprovacao = false where id = 1;   -- mesmo desligado, aprovação é obrigatória

-- Contas fictícias: pastor (admin pelo seed de teste) e um usuário comum
insert into auth.users (id, email) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'pastor@teste.com'),
  ('aaaaaaaa-0000-0000-0000-000000000002', 'comum@teste.com')
on conflict do nothing;
insert into auth.sessions (id, user_id, aal) values
  ('bbbbbbbb-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', 'aal2'),
  ('bbbbbbbb-0000-0000-0000-000000000002', 'aaaaaaaa-0000-0000-0000-000000000002', 'aal2')
on conflict do nothing;
-- Se o agente A já ligou admins ao ID da conta, liga o pastor (sem depender de como is_admin é feito)
do $$
begin
  if exists (select 1 from information_schema.columns
             where table_schema = 'public' and table_name = 'admins' and column_name = 'user_id') then
    -- o banco.sql não cria mais administrador (o seed de exemplo foi removido): o teste cria o seu
    execute $q$insert into public.admins (email, nome, ativado, principal, user_id)
               values ('pastor@teste.com', 'Pastor Teste', true, true, 'aaaaaaaa-0000-0000-0000-000000000001')
               on conflict (email) do update set user_id = excluded.user_id, ativado = true$q$;
  else
    insert into public.admins (email, nome, ativado, principal) values ('pastor@teste.com', 'Pastor Teste', true, true)
    on conflict (email) do update set ativado = true;
  end if;
end $$;

-- Emula a proteção do agente C: DELETE de mais de 1 linha só com app.sistema/app.gerando = '1'
create or replace function pg_temp.guarda_exclusao() returns trigger language plpgsql as $$
begin
  if (select count(*) from velhos) > 1
     and coalesce(current_setting('app.sistema', true), '') <> '1'
     and coalesce(current_setting('app.gerando', true), '') <> '1' then
    raise exception 'exclusão em massa bloqueada (emulação do contrato C)';
  end if;
  return null;
end $$;
create trigger t_guarda_exclusao after delete on public.pedidos_oracao
  referencing old table as velhos for each statement execute function pg_temp.guarda_exclusao();

-- Atalhos de papel
create or replace function pg_temp.como_admin() returns void language sql as $$
  select set_config('request.jwt.claims', '{"email":"pastor@teste.com","sub":"aaaaaaaa-0000-0000-0000-000000000001","session_id":"bbbbbbbb-0000-0000-0000-000000000001","aal":"aal2","role":"authenticated"}', false);
$$;
create or replace function pg_temp.como_comum() returns void language sql as $$
  select set_config('request.jwt.claims', '{"email":"comum@teste.com","sub":"aaaaaaaa-0000-0000-0000-000000000002","session_id":"bbbbbbbb-0000-0000-0000-000000000002","aal":"aal2","role":"authenticated"}', false);
$$;
create or replace function pg_temp.origem(ip text) returns void language sql as $$
  select set_config('request.headers', case when ip is null then '' else json_build_object('x-forwarded-for', ip || ', 10.0.0.1')::text end, false);
$$;
grant execute on all functions in schema pg_temp to anon, authenticated, service_role;
select pg_temp.origem(null);
select set_config('request.jwt.claims', '', false);

-- ======================= 1) envio anônimo válido =======================
set role anon;
insert into public.pedidos_oracao (nome, telefone, motivo, pedido, publico, consentiu, versao_politica)
values ('Fulano Ficticio', '(11) 98888-0001', 'Família', 'Pedido valido de teste', false, true, 'versao-inventada-999');
do $$
declare c text;
begin
  c := public.enviar_pedido('Beltrana Ficticia', '11988880002', 'Saúde', null, 'Outro pedido valido', true, false, false, true, true);
  if c is null or c !~ '^[0-9A-F]{10}$' then raise exception 'FALHA: enviar_pedido não devolveu código (%)', c; end if;
  raise notice 'OK: anon envia 1 pedido válido (insert direto e enviar_pedido; código %)', c;
end $$;
reset role;
do $$
declare r record;
begin
  select * into r from public.pedidos_oracao where nome = 'Fulano Ficticio';
  if r.telefone <> '11988880001' then raise exception 'FALHA: telefone não normalizado (%)', r.telefone; end if;
  if r.versao_politica is distinct from (select versao_politica_atual from public.pedidos_config) then
    raise exception 'FALHA: versao_politica veio do cliente (%)', r.versao_politica;
  end if;
  if r.codigo is null or r.publico_token is null then raise exception 'FALHA: sem código/token'; end if;
  raise notice 'OK: versao_politica preenchida pelo servidor (%)', r.versao_politica;
  if exists (select 1 from public.pedidos_oracao where aprovado_mural) then
    raise exception 'FALHA: pedido entrou aprovado no mural';
  end if;
  raise notice 'OK: aprovação do mural obrigatória mesmo com configuracoes.mural_aprovacao = false';
end $$;

-- ======================= 2) data forjada =======================
set role anon;
do $$
begin
  begin
    insert into public.pedidos_oracao (pedido, consentiu, telefone, criado_em)
    values ('data passada', true, '11977770001', timestamptz '2000-01-01');
    raise exception 'FALHA: anon conseguiu enviar criado_em';
  exception when insufficient_privilege then
    raise notice 'OK: anon não pode enviar criado_em (coluna fora do formulário)';
  end;
  begin
    insert into public.pedidos_oracao (pedido, consentiu, telefone, orando, aprovado_mural, status)
    values ('colunas extras', true, '11977770002', 999, true, 'atendido');
    raise exception 'FALHA: anon conseguiu enviar colunas que não são do formulário';
  exception when insufficient_privilege then
    raise notice 'OK: POST com colunas fora do formulário é recusado';
  end;
end $$;
reset role;
-- mesmo quem pode (service role / SQL Editor) não escolhe a data: o servidor sobrescreve
insert into public.pedidos_oracao (pedido, consentiu, telefone, criado_em) values ('passado', true, '11977770003', '2000-01-01');
insert into public.pedidos_oracao (pedido, consentiu, telefone, criado_em) values ('futuro', true, '11977770004', '2099-01-01');
do $$
begin
  if exists (select 1 from public.pedidos_oracao where pedido in ('passado', 'futuro')
             and abs(extract(epoch from criado_em - now())) > 5) then
    raise exception 'FALHA: data forjada aceita';
  end if;
  raise notice 'OK: data forjada (passada/futura) é sobrescrita por now()';
end $$;

-- ======================= 3) lote num comando =======================
set role anon;
do $$
begin
  begin
    insert into public.pedidos_oracao (pedido, consentiu, telefone)
    select 'lote ' || g, true, '119600' || lpad(g::text, 5, '0') from generate_series(1, 31) g;
    raise exception 'FALHA: lote de 31 linhas aceito';
  exception when others then
    if sqlerrm like 'FALHA%' then raise; end if;
    if sqlerrm <> 'Envie um pedido de cada vez.' then raise exception 'FALHA: mensagem inesperada no lote: %', sqlerrm; end if;
    raise notice 'OK: lote de 31 linhas num comando bloqueado';
  end;
  begin
    insert into public.pedidos_oracao (pedido, consentiu, telefone)
    values ('lote a', true, '11960000101'), ('lote b', true, '11960000102');
    raise exception 'FALHA: lote de 2 linhas aceito';
  exception when others then
    if sqlerrm like 'FALHA%' then raise; end if;
    raise notice 'OK: lote de 2 linhas bloqueado';
  end;
end $$;

-- ======================= 4) tamanhos e telefone =======================
do $$
declare
  casos text[][] := array[
    array['pedido gigante',  ''],
    array['nome gigante',    ''],
    array['por_quem gigante',''],
    array['tel letras',      ''],
    array['tel curto',       ''],
    array['tel longo',       ''],
    array['motivo fora',     ''],
    array['sem telefone',    '']];
  i int;
begin
  for i in 1 .. array_length(casos, 1) loop
    begin
      case casos[i][1]
        when 'pedido gigante' then
          insert into public.pedidos_oracao (pedido, consentiu, telefone) values (repeat('A', 5000), true, '11955550001');
        when 'nome gigante' then
          insert into public.pedidos_oracao (nome, pedido, consentiu, telefone) values (repeat('N', 10000), 'ok ok', true, '11955550002');
        when 'por_quem gigante' then
          insert into public.pedidos_oracao (por_quem, pedido, consentiu, telefone) values (repeat('P', 300), 'ok ok', true, '11955550003');
        when 'tel letras' then
          insert into public.pedidos_oracao (pedido, consentiu, telefone) values ('ok ok', true, 'abc');
        when 'tel curto' then
          insert into public.pedidos_oracao (pedido, consentiu, telefone) values ('ok ok', true, '123');
        when 'tel longo' then
          insert into public.pedidos_oracao (pedido, consentiu, telefone) values ('ok ok', true, '12345678901234');
        when 'motivo fora' then
          insert into public.pedidos_oracao (motivo, pedido, consentiu, telefone) values ('<script>', 'ok ok', true, '11955550004');
        when 'sem telefone' then
          insert into public.pedidos_oracao (pedido, consentiu, quer_contato) values ('quero contato sem tel', true, true);
      end case;
      raise exception 'FALHA: % aceito', casos[i][1];
    exception when others then
      if sqlerrm like 'FALHA%' then raise; end if;
      raise notice 'OK: % bloqueado (%)', casos[i][1], sqlerrm;
    end;
  end loop;
  begin
    perform public.enviar_pedido(repeat('x', 100000), '11955550005', 'Outro', null, 'ok ok', false, false, false, true, true);
    raise exception 'FALHA: enviar_pedido aceitou texto gigante';
  exception when others then
    if sqlerrm like 'FALHA%' then raise; end if;
    raise notice 'OK: enviar_pedido recusa texto gigante';
  end;
  -- B9: sem "quero ser contatado", telefone é opcional (e não é guardado)
  insert into public.pedidos_oracao (pedido, consentiu, quer_contato, telefone) values ('sem contato', true, false, '11955550006');
  raise notice 'OK: telefone opcional quando quer_contato = false';
end $$;
-- versão da política gigante: aceita mas sobrescrita (não ocupa espaço)
insert into public.pedidos_oracao (pedido, consentiu, telefone, versao_politica) values ('versao grande', true, '11955550007', repeat('V', 1000000));
reset role;
do $$
begin
  if (select telefone from public.pedidos_oracao where pedido = 'sem contato') is not null then
    raise exception 'FALHA: telefone guardado sem consentimento de contato';
  end if;
  if (select char_length(versao_politica) from public.pedidos_oracao where pedido = 'versao grande') > 40 then
    raise exception 'FALHA: versao_politica gigante gravada';
  end if;
  raise notice 'OK: telefone descartado sem quer_contato; versao_politica gigante descartada';
end $$;

-- ======================= 5) limites e mensagem única =======================
select set_config('app.sistema', '1', false); delete from public.pedidos_oracao; select set_config('app.sistema', '', false);
set role anon;
do $$
declare m1 text; m2 text; m3 text; i int;
begin
  -- por telefone (3/hora), cada envio de uma origem diferente
  for i in 1 .. 3 loop
    perform pg_temp.origem('198.51.100.' || i);
    insert into public.pedidos_oracao (pedido, consentiu, telefone) values ('tel ' || i, true, '11944440001');
  end loop;
  begin
    perform pg_temp.origem('198.51.100.9');
    insert into public.pedidos_oracao (pedido, consentiu, telefone) values ('tel 4', true, '(11) 94444-0001');
    raise exception 'FALHA: 4º pedido do mesmo telefone aceito';
  exception when others then
    if sqlerrm like 'FALHA%' then raise; end if;
    m1 := sqlerrm;
  end;
  -- por origem (10/hora), telefones diferentes
  perform pg_temp.origem('203.0.113.7');
  for i in 1 .. 10 loop
    insert into public.pedidos_oracao (pedido, consentiu, telefone) values ('orig ' || i, true, '119433300' || lpad(i::text, 2, '0'));
  end loop;
  begin
    insert into public.pedidos_oracao (pedido, consentiu, telefone) values ('orig 11', true, '11943330099');
    raise exception 'FALHA: 11º pedido da mesma origem aceito';
  exception when others then
    if sqlerrm like 'FALHA%' then raise; end if;
    m2 := sqlerrm;
  end;
  -- outra origem continua podendo enviar
  perform pg_temp.origem('203.0.113.8');
  insert into public.pedidos_oracao (pedido, consentiu, telefone) values ('outra origem', true, '11943330100');
  if m1 <> m2 or m1 <> 'Recebemos muitos pedidos agora. Tente de novo em alguns minutos.' then
    raise exception 'FALHA: mensagens diferentes: [%] [%]', m1, m2;
  end if;
  raise notice 'OK: limite por telefone e por origem com a mesma mensagem única';
  perform pg_temp.origem(null);
end $$;
reset role;
do $$
begin
  if exists (select 1 from public.pedidos_oracao where origem_hash ~ '\.' or origem_hash !~ '^[0-9a-f]{64}$') then
    raise exception 'FALHA: origem guardada sem hash';
  end if;
  raise notice 'OK: origem guardada só como hash sha256 (nunca o IP)';
end $$;
-- disjuntor global
update public.pedidos_config set limite_global_10min = (select count(*) + 1 from public.pedidos_oracao) where id = 1;
set role anon;
do $$
begin
  insert into public.pedidos_oracao (pedido, consentiu, telefone) values ('ultimo antes do teto', true, '11942220001');
  begin
    insert into public.pedidos_oracao (pedido, consentiu, telefone) values ('acima do teto', true, '11942220002');
    raise exception 'FALHA: teto global não aplicado';
  exception when others then
    if sqlerrm like 'FALHA%' then raise; end if;
    if sqlerrm <> 'Recebemos muitos pedidos agora. Tente de novo em alguns minutos.' then
      raise exception 'FALHA: mensagem do teto global diferente: %', sqlerrm;
    end if;
    raise notice 'OK: disjuntor global com a mesma mensagem única';
  end;
end $$;
reset role;
update public.pedidos_config set limite_global_10min = 120 where id = 1;

-- ======================= 6) alterações da liderança (M2) =======================
select set_config('app.sistema', '1', false); delete from public.pedidos_oracao; select set_config('app.sistema', '', false);
set role anon;
insert into public.pedidos_oracao (nome, pedido, consentiu, telefone, publico) values ('Privado Ficticio', 'pedido privado', true, '11931110001', false);
insert into public.pedidos_oracao (nome, pedido, consentiu, telefone, publico) values ('Ana-Paula_Ficticia.Lima', 'pedido publico 1', true, '11931110002', true);
insert into public.pedidos_oracao (nome, pedido, consentiu, telefone, publico, anonimo) values ('Nome Escondido', 'pedido publico anonimo', true, '11931110003', true, true);
insert into public.pedidos_oracao (nome, pedido, consentiu, telefone, publico) values ('Maximilianoooooooooooooooooo Silva', 'pedido publico 3', true, '11931110004', true);
reset role;
set role authenticated;
select pg_temp.como_admin();
do $$
declare v_priv bigint; v_pub bigint; r record;
begin
  if not public.is_admin() then raise exception 'FALHA: preparação — pastor@teste.com não é admin'; end if;
  select id into v_priv from public.pedidos_oracao where pedido = 'pedido privado';
  select id into v_pub  from public.pedidos_oracao where pedido = 'pedido publico 1';
  begin
    update public.pedidos_oracao set publico = true, aprovado_mural = true where id = v_priv;
    raise exception 'FALHA: privado virou público';
  exception when others then
    if sqlerrm like 'FALHA%' then raise; end if;
    raise notice 'OK: privado → público bloqueado (%)', sqlerrm;
  end;
  begin
    update public.pedidos_oracao set pedido = 'texto trocado' where id = v_pub;
    raise exception 'FALHA: texto alterado';
  exception when others then
    if sqlerrm like 'FALHA%' then raise; end if;
    raise notice 'OK: alterar texto do pedido bloqueado';
  end;
  begin
    update public.pedidos_oracao set nome = 'outro' where id = v_pub;
    raise exception 'FALHA: nome alterado';
  exception when others then
    if sqlerrm like 'FALHA%' then raise; end if;
    raise notice 'OK: alterar nome bloqueado';
  end;
  begin
    update public.pedidos_oracao set orando = 5000 where id = v_pub;
    raise exception 'FALHA: contador alterado';
  exception when others then
    if sqlerrm like 'FALHA%' then raise; end if;
    raise notice 'OK: alterar contador "orando" bloqueado';
  end;
  -- aprova os públicos (permitido)
  update public.pedidos_oracao set aprovado_mural = true where publico;
  -- privado não pode ser aprovado no mural (fica false)
  update public.pedidos_oracao set aprovado_mural = true where id = v_priv;
  if (select aprovado_mural from public.pedidos_oracao where id = v_priv) then
    raise exception 'FALHA: privado aprovado no mural';
  end if;
  -- encerrar com atendido_por forjado: o servidor usa o e-mail do login
  update public.pedidos_oracao set status = 'nao_atendido', atendido_por = 'Pastor (forjado)',
         atendido_em = '2000-01-01', observacao = 'teste' where id = v_priv;
  select atendido_por, atendido_em into r from public.pedidos_oracao where id = v_priv;
  if r.atendido_por <> 'pastor@teste.com' or abs(extract(epoch from r.atendido_em - now())) > 5 then
    raise exception 'FALHA: atendido_por/em do cliente: % %', r.atendido_por, r.atendido_em;
  end if;
  raise notice 'OK: atendido_por/atendido_em definidos pelo servidor (%)', r.atendido_por;
  -- reabrir limpa
  update public.pedidos_oracao set status = 'aberto' where id = v_priv;
  if (select atendido_por from public.pedidos_oracao where id = v_priv) is not null then
    raise exception 'FALHA: reabrir não limpou atendido_por';
  end if;
  -- tornar privado (permitido)
  update public.pedidos_oracao set publico = false where pedido = 'pedido publico 3';
  if (select aprovado_mural from public.pedidos_oracao where pedido = 'pedido publico 3') then
    raise exception 'FALHA: tornar privado não tirou do mural';
  end if;
  begin
    update public.pedidos_oracao set publico = true where pedido = 'pedido publico 3';
    raise exception 'FALHA: pedido que virou privado voltou a ser público';
  exception when others then
    if sqlerrm like 'FALHA%' then raise; end if;
    raise notice 'OK: pedido que virou privado não volta a ser público';
  end;
end $$;
reset role;
do $$
begin
  if not exists (select 1 from public.auditoria where tabela = 'pedidos_oracao' and lower(operacao) = 'update'
                 and quem_email = 'pastor@teste.com') then
    raise exception 'FALHA: alteração não registrada na auditoria';
  end if;
  if exists (select 1 from public.auditoria where tabela = 'pedidos_oracao'
             and (coalesce(antes::text, '') || coalesce(depois::text, '')) ~ '1193111') then
    raise exception 'FALHA: telefone gravado na auditoria';
  end if;
  raise notice 'OK: alterações registradas na auditoria (sem telefone)';
end $$;
-- volta o pedido 3 para público aprovado (para o teste do mural) — direto no banco
set session_replication_role = replica;
update public.pedidos_oracao set publico = true, aprovado_mural = true where pedido = 'pedido publico 3';
set session_replication_role = origin;

-- ======================= 7) mural =======================
set role anon;
do $$
declare r record; n int := 0; v_tok uuid;
begin
  for r in select * from public.pedidos_publicos() loop
    n := n + 1;
    if r.id > 200 then raise exception 'FALHA: mural expõe id sequencial'; end if;
    if r.token is null then raise exception 'FALHA: mural sem token'; end if;
    if r.pedido = 'pedido publico 1' and r.nome <> 'Ana' then raise exception 'FALHA: nome não cortado: %', r.nome; end if;
    if r.pedido = 'pedido publico anonimo' and r.nome <> 'Anônimo' then raise exception 'FALHA: anônimo exibiu %', r.nome; end if;
    if r.pedido = 'pedido publico 3' and char_length(r.nome) <> 20 then raise exception 'FALHA: nome não limitado a 20: %', r.nome; end if;
    if r.pedido = 'pedido privado' then raise exception 'FALHA: privado no mural'; end if;
  end loop;
  if n <> 3 then raise exception 'FALHA: mural deveria ter 3 pedidos, tem %', n; end if;
  raise notice 'OK: mural funciona, sem id sequencial, nome cortado (Ana / 20 letras) e "Anônimo"';
end $$;

-- ======================= 8) orar_por_token limitado =======================
do $$
declare v_tok uuid; a int; b int; c int; i int; d int;
begin
  select token into v_tok from public.pedidos_publicos() where pedido = 'pedido publico 1';
  perform pg_temp.origem('192.0.2.10');
  a := public.orar_por_token(v_tok);
  b := public.orar_por_token(v_tok);
  perform pg_temp.origem('192.0.2.11');
  c := public.orar_por_token(v_tok);
  if a <> 1 or b <> 1 or c <> 2 then raise exception 'FALHA: orar_por_token sem limite: % % %', a, b, c; end if;
  -- sem origem conhecida: no máximo 20 por minuto por pedido
  perform pg_temp.origem(null);
  for i in 1 .. 50 loop d := public.orar_por_token(v_tok); end loop;
  if d <> 22 then raise exception 'FALHA: teto por minuto sem origem não aplicado (%)', d; end if;
  if public.orar_por_token(gen_random_uuid()) is not null then raise exception 'FALHA: token inexistente'; end if;
  raise notice 'OK: orar_por_token limitado (1 por origem/10 min; 20/min sem origem)';
  begin
    perform public.orar_por(1::bigint);
    raise exception 'FALHA: orar_por(id) antigo ainda existe';
  exception when undefined_function then
    raise notice 'OK: orar_por(id sequencial) removido';
  end;
end $$;
reset role;

-- ======================= 9) contato com registro (M11) =======================
set role authenticated;
select pg_temp.como_admin();
do $$
declare v_id bigint; t text;
begin
  select id into v_id from public.pedidos_oracao where pedido = 'pedido privado';
  begin
    perform telefone from public.pedidos_oracao limit 1;
    raise exception 'FALHA: liderança lê telefone direto';
  exception when insufficient_privilege then
    raise notice 'OK: coluna telefone não é lida direto (só por abrir_contato)';
  end;
  perform id, nome, pedido, status, tem_telefone, codigo from public.pedidos_oracao;   -- a tela continua lendo o resto
  t := public.abrir_contato(v_id);
  if t <> '11931110001' then raise exception 'FALHA: abrir_contato devolveu %', t; end if;
  raise notice 'OK: abrir_contato devolve o telefone ao admin';
end $$;
select pg_temp.como_comum();
do $$
begin
  begin
    perform public.abrir_contato(1);
    raise exception 'FALHA: não-admin abriu contato';
  exception when others then
    if sqlerrm like 'FALHA%' then raise; end if;
    raise notice 'OK: abrir_contato negado a não-admin (%)', sqlerrm;
  end;
  if exists (select 1 from public.pedidos_oracao) then raise exception 'FALHA: não-admin lê pedidos'; end if;
end $$;
reset role;
set role anon;
do $$
begin
  begin
    perform public.abrir_contato(1);
    raise exception 'FALHA: anon abriu contato';
  exception when insufficient_privilege then
    raise notice 'OK: abrir_contato negado a anon';
  end;
end $$;
reset role;
do $$
begin
  if not exists (select 1 from public.auditoria where operacao = 'ver_contato' and quem_email = 'pastor@teste.com') then
    raise exception 'FALHA: ver_contato não registrado';
  end if;
  raise notice 'OK: abrir_contato registra auditoria (ver_contato)';
end $$;

-- ======================= 10) limpeza / prazo de guarda (M10) =======================
select set_config('app.sistema', '1', false); delete from public.pedidos_oracao; select set_config('app.sistema', '', false);
set role anon;
insert into public.pedidos_oracao (nome, pedido, consentiu, telefone) values ('Velho Aberto 1', 'aberto antigo 1', true, '11920000001');
insert into public.pedidos_oracao (nome, pedido, consentiu, telefone) values ('Velho Aberto 2', 'aberto antigo 2', true, '11920000002');
insert into public.pedidos_oracao (nome, pedido, consentiu, telefone) values ('Velho Encerrado 1', 'encerrado antigo 1', true, '11920000003');
insert into public.pedidos_oracao (nome, pedido, consentiu, telefone) values ('Velho Encerrado 2', 'encerrado antigo 2', true, '11920000004');
insert into public.pedidos_oracao (nome, pedido, consentiu, telefone) values ('Recente', 'aberto recente', true, '11920000005');
reset role;
set session_replication_role = replica;   -- só para fabricar datas antigas no teste
update public.pedidos_oracao set criado_em = now() - interval '7 months' where pedido like 'aberto antigo%';
update public.pedidos_oracao set status = 'atendido', criado_em = now() - interval '2 years',
       atendido_em = now() - interval '13 months' where pedido like 'encerrado antigo%';
set session_replication_role = origin;
-- rotina do sistema (como o pg_cron chama)
select public._limpar_pedidos_sistema();
do $$
begin
  if exists (select 1 from public.pedidos_oracao where pedido like 'encerrado antigo%') then
    raise exception 'FALHA: encerrados antigos não apagados';
  end if;
  if exists (select 1 from public.pedidos_oracao where pedido like 'aberto antigo%' and (telefone is not null or status = 'aberto')) then
    raise exception 'FALHA: abertos antigos não anonimizados/encerrados';
  end if;
  if (select atendido_por from public.pedidos_oracao where pedido = 'aberto antigo 1') <> 'sistema (prazo de guarda)' then
    raise exception 'FALHA: encerramento automático sem marca do sistema';
  end if;
  if (select status from public.pedidos_oracao where pedido = 'aberto recente') <> 'aberto'
     or (select telefone from public.pedidos_oracao where pedido = 'aberto recente') is null then
    raise exception 'FALHA: limpeza mexeu em pedido recente';
  end if;
  if coalesce(current_setting('app.sistema', true), '') = '1' then
    raise exception 'FALHA: app.sistema ficou ligado depois da limpeza';
  end if;
  raise notice 'OK: limpeza com app.sistema (apaga encerrados > 12 meses; encerra e apaga telefone de abertos > 6 meses)';
end $$;
-- usuário comum não chama a limpeza; o interno nem é visível
set role authenticated;
select pg_temp.como_comum();
do $$
begin
  begin
    perform public.limpar_pedidos_antigos();
    raise exception 'FALHA: não-admin chamou a limpeza';
  exception when others then
    if sqlerrm like 'FALHA%' then raise; end if;
  end;
  begin
    perform public._limpar_pedidos_sistema();
    raise exception 'FALHA: rotina interna exposta';
  exception when insufficient_privilege then
    raise notice 'OK: limpeza só para admin/sistema';
  end;
end $$;
select pg_temp.como_admin();
select public.limpar_pedidos_antigos();
reset role;

-- ======================= 11) CAPTCHA obrigatório =======================
update public.seguranca_config set exigir_captcha_pedidos = true where id = 1;
set role anon;
do $$
begin
  begin
    insert into public.pedidos_oracao (pedido, consentiu, telefone) values ('sem captcha', true, '11910000001');
    raise exception 'FALHA: insert direto aceito com captcha obrigatório';
  exception when others then
    if sqlerrm like 'FALHA%' then raise; end if;
    raise notice 'OK: captcha obrigatório bloqueia insert direto (%)', sqlerrm;
  end;
  begin
    perform public.enviar_pedido('X', '11910000002', 'Outro', null, 'sem captcha rpc', false, false, false, true, true);
    raise exception 'FALHA: enviar_pedido aceito com captcha obrigatório';
  exception when others then
    if sqlerrm like 'FALHA%' then raise; end if;
    raise notice 'OK: captcha obrigatório bloqueia enviar_pedido direto';
  end;
  begin
    perform public.inserir_pedido_verificado('X', '11910000003', 'Outro', null, 'fingindo verificado', false, false, false, true, true, '1.2.3.4');
    raise exception 'FALHA: anon chamou inserir_pedido_verificado';
  exception when insufficient_privilege then
    raise notice 'OK: anon não chama inserir_pedido_verificado';
  end;
end $$;
reset role;
set role service_role;
do $$
declare c text;
begin
  c := public.inserir_pedido_verificado('Verificado Ficticio', '11910000004', 'Outro', null, 'pedido verificado', true, false, false, true, true, '198.51.100.77');
  if c is null then raise exception 'FALHA: caminho verificado não inseriu'; end if;
  if coalesce(current_setting('app.pedido_verificado', true), '') = '1' then
    raise exception 'FALHA: marca de verificado ficou ligada';
  end if;
  raise notice 'OK: Edge Function (service role) insere com captcha obrigatório (código %)', c;
end $$;
reset role;
do $$
begin
  if (select origem_hash from public.pedidos_oracao where pedido = 'pedido verificado') is distinct from
     encode(sha256(convert_to((select sal_origem from public.pedidos_config) || '|198.51.100.77', 'UTF8')), 'hex') then
    raise exception 'FALHA: origem do caminho verificado não veio do IP repassado';
  end if;
  raise notice 'OK: caminho verificado usa o IP repassado pela Edge Function (só o hash é guardado)';
end $$;
update public.seguranca_config set exigir_captcha_pedidos = false where id = 1;
set role anon;
insert into public.pedidos_oracao (pedido, consentiu, telefone) values ('captcha desligado de novo', true, '11910000005');
reset role;

-- ======================= 12) permissões gerais =======================
do $$
begin
  if has_table_privilege('anon', 'public.pedidos_oracao', 'select')
     or has_table_privilege('anon', 'public.pedidos_oracao', 'update')
     or has_table_privilege('anon', 'public.pedidos_oracao', 'delete') then
    raise exception 'FALHA: anon com privilégios além de inserir';
  end if;
  if has_column_privilege('anon', 'public.pedidos_oracao', 'criado_em', 'insert')
     or has_column_privilege('anon', 'public.pedidos_oracao', 'status', 'insert')
     or has_column_privilege('authenticated', 'public.pedidos_oracao', 'orando', 'update')
     or has_column_privilege('authenticated', 'public.pedidos_oracao', 'telefone', 'select')
     or has_column_privilege('authenticated', 'public.pedidos_oracao', 'origem_hash', 'select') then
    raise exception 'FALHA: privilégio de coluna indevido';
  end if;
  if has_table_privilege('anon', 'public.pedidos_config', 'select')
     or has_table_privilege('authenticated', 'public.pedidos_oracoes_log', 'select') then
    raise exception 'FALHA: tabela interna exposta';
  end if;
  raise notice 'OK: permissões por coluna conferidas';
end $$;

rollback;
\echo 'pedidos_teste: TODOS OS TESTES PASSARAM'
