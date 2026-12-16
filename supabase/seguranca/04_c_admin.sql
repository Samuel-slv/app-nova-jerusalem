-- =====================================================================
--  SEGURANÇA (C4) — PAINEL ADMINISTRATIVO
--  • Registro de atividades (gatilhos de auditoria) nas tabelas importantes
--  • PIX: só o administrador principal altera; QR Code só do Storage do projeto; alerta ao principal
--  • Proteção contra exclusão acidental/em massa + restauração pelo administrador principal
--  • Arquivos (Storage): pasta pix/ só o principal; sem listagem pública
--  • Resumo de segurança para a tela "Atividades e alertas"
--  Depende de: banco.sql, 01_c_auditoria.sql e (opcional) public.seguranca_config do 02_a.
--  Idempotente: pode rodar de novo sem perder nada.
-- =====================================================================

-- ---------- utilitários internos ----------
-- A chamada veio da internet (app/API com a chave pública ou token de usuário)?
-- SQL Editor (postgres) e chave de serviço não contam.
create or replace function public._chamada_pela_api()
returns boolean language sql stable as $$
  select coalesce(current_setting('role', true), '') in ('anon', 'authenticated');
$$;

-- A segurança exige MFA? (tabela do agente A; se ainda não existir, false)
create or replace function public._exigir_mfa()
returns boolean language plpgsql stable security definer set search_path = public as $$
declare v boolean;
begin
  if to_regclass('public.seguranca_config') is null then return false; end if;
  execute 'select coalesce((select exigir_mfa from public.seguranca_config where id = 1), false)' into v;
  return coalesce(v, false);
exception when others then
  return false;
end;
$$;

-- O token tem verificação TOTP (código do autenticador) feita nos últimos p_minutos?
-- O JWT do Supabase traz "amr": [{"method":"totp","timestamp":<epoch>}, ...]
create or replace function public._totp_recente(p_minutos int default 10)
returns boolean language sql stable as $$
  select coalesce((
    select bool_or(e ->> 'method' = 'totp'
                   and (e ->> 'timestamp') ~ '^[0-9]+$'
                   and (e ->> 'timestamp')::bigint >= extract(epoch from now())::bigint - p_minutos * 60)
      from jsonb_array_elements(
             case when jsonb_typeof(auth.jwt() -> 'amr') = 'array' then auth.jwt() -> 'amr' else '[]'::jsonb end) e
  ), false);
$$;

create or replace function public._agora_br()
returns text language sql stable as $$
  select to_char(now() at time zone 'America/Sao_Paulo', 'DD/MM/YYYY "às" HH24:MI');
$$;

-- =====================================================================
--  1) REGISTRO DE ATIVIDADES (auditoria)
--  Só ações de pessoas: o que a geração automática de recorrências cria/apaga
--  (app.gerando) não é registrado, para não inflar a tabela.
-- =====================================================================
create or replace function public.auditar_alteracao()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_gerando text    := coalesce(current_setting('app.gerando', true), '');
  v_sistema boolean := coalesce(current_setting('app.sistema', true), '') = '1';
  a jsonb;
  d jsonb;
  v_antes  jsonb;
  v_depois jsonb;
  v_op  text := tg_op;
  v_reg text;
  v_pix boolean := false;
  v_campos_pedido constant text[] := array['status', 'aprovado_mural', 'publico', 'atendido_por', 'atendido_em'];
begin
  if v_gerando in ('1', 'on') then
    return null;  -- recorrências geradas automaticamente
  end if;
  if tg_op in ('UPDATE', 'DELETE') then a := to_jsonb(old); end if;
  if tg_op in ('UPDATE', 'INSERT') then d := to_jsonb(new); end if;

  if tg_table_name = 'admins' then
    a := a - 'convite_hash';
    d := d - 'convite_hash';
    v_reg := coalesce(d ->> 'email', a ->> 'email');
  else
    v_reg := coalesce(d ->> 'id', a ->> 'id');
  end if;

  if tg_op = 'UPDATE' then
    -- só o que mudou
    select jsonb_object_agg(k, a -> k), jsonb_object_agg(k, d -> k)
      into v_antes, v_depois
      from jsonb_object_keys(d) k
     where (a -> k) is distinct from (d -> k)
       and not (tg_table_name = 'admins' and k in ('tentativas'))
       and not (tg_table_name = 'pedidos_oracao' and k <> all (v_campos_pedido));
    if v_antes is null then
      return null;  -- nada relevante mudou (ex.: contador "orei por isso")
    end if;
    if tg_table_name = 'pedidos_oracao' and not (v_depois ?| array['status', 'aprovado_mural', 'publico']) then
      return null;
    end if;
    if tg_table_name = 'configuracoes' then
      select bool_or(k like 'pix\_%') into v_pix from jsonb_object_keys(v_depois) k;
      if v_pix then v_op := 'PIX'; end if;
    end if;
  elsif tg_op = 'DELETE' then
    v_antes := a;  -- linha inteira: permite restaurar
    if tg_table_name = 'pedidos_oracao' and v_sistema then
      -- limpeza automática (LGPD): não guarda o texto do pedido
      v_antes := jsonb_build_object('id', a -> 'id', 'status', a -> 'status',
                                    'criado_em', a -> 'criado_em', 'minimizado', true);
      v_op := 'DELETE_SISTEMA';
    end if;
  else
    v_depois := d;
  end if;

  perform public.registrar_auditoria(tg_table_name, v_op, v_reg, v_antes, v_depois);

  if v_pix then
    perform public.criar_alerta('pix',
      case when v_depois ? 'pix_chave' then
        'Chave PIX alterada por ' || coalesce(nullif(auth.jwt() ->> 'email', ''), 'sistema') || ' em ' || public._agora_br()
        || ': ' || coalesce(nullif(v_antes ->> 'pix_chave', ''), '(vazia)') || ' → '
        || coalesce(nullif(v_depois ->> 'pix_chave', ''), '(vazia)')
      when v_depois ? 'pix_qr_url' then
        'Imagem do QR Code do PIX alterada por ' || coalesce(nullif(auth.jwt() ->> 'email', ''), 'sistema')
        || ' em ' || public._agora_br()
      else
        'Dados do PIX alterados por ' || coalesce(nullif(auth.jwt() ->> 'email', ''), 'sistema')
        || ' em ' || public._agora_br() || ' (' ||
        (select string_agg(k, ', ' order by k) from jsonb_object_keys(v_depois) k) || ')'
      end);
  end if;
  return null;
end;
$$;

drop trigger if exists auditar_configuracoes on public.configuracoes;
create trigger auditar_configuracoes after update on public.configuracoes
  for each row execute function public.auditar_alteracao();
drop trigger if exists auditar_admins on public.admins;
create trigger auditar_admins after insert or update or delete on public.admins
  for each row execute function public.auditar_alteracao();
drop trigger if exists auditar_pedidos on public.pedidos_oracao;
create trigger auditar_pedidos after update or delete on public.pedidos_oracao
  for each row execute function public.auditar_alteracao();
drop trigger if exists auditar_eventos on public.eventos;
create trigger auditar_eventos after delete on public.eventos
  for each row execute function public.auditar_alteracao();
drop trigger if exists auditar_recorrencias on public.programacoes_recorrentes;
create trigger auditar_recorrencias after insert or update or delete on public.programacoes_recorrentes
  for each row execute function public.auditar_alteracao();
drop trigger if exists auditar_categorias on public.categorias;
create trigger auditar_categorias after delete on public.categorias
  for each row execute function public.auditar_alteracao();
drop trigger if exists auditar_horarios on public.horarios;
create trigger auditar_horarios after delete on public.horarios
  for each row execute function public.auditar_alteracao();
drop trigger if exists auditar_ministerios on public.ministerios;
create trigger auditar_ministerios after delete on public.ministerios
  for each row execute function public.auditar_alteracao();

-- =====================================================================
--  2) PIX (A3): só o administrador principal altera; QR Code só do Storage do projeto
-- =====================================================================
create or replace function public.proteger_configuracoes()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_email text := coalesce(nullif(lower(auth.jwt() ->> 'email'), ''), '(sem login)');
  v_mudou jsonb;
begin
  if tg_op = 'DELETE' then
    raise exception 'Os dados da igreja não podem ser apagados (edite os campos).' using errcode = '42501';
  end if;

  select jsonb_object_agg(k, to_jsonb(new) -> k) into v_mudou
    from jsonb_object_keys(to_jsonb(new)) k
   where k like 'pix\_%' and (to_jsonb(old) -> k) is distinct from (to_jsonb(new) -> k);
  if v_mudou is null then
    return new;  -- nada do PIX mudou: qualquer pessoa da liderança continua editando o resto
  end if;

  if public._chamada_pela_api() then
    if not public.is_principal() then
      -- Tentativa suspeita: ignora a alteração inteira, registra e avisa o principal (sem erro,
      -- para o registro não ser desfeito junto com a transação).
      perform public.registrar_evento_seguranca('pix_bloqueado', v_email,
        jsonb_build_object('tentou', v_mudou));
      if not exists (select 1 from public.alertas
                      where tipo = 'pix' and quando > now() - interval '10 minutes'
                        and mensagem like 'Tentativa BLOQUEADA%' and mensagem like '%' || v_email || '%') then
        perform public.criar_alerta('pix',
          'Tentativa BLOQUEADA de alterar o PIX por ' || v_email || ' em ' || public._agora_br()
          || '. Nada foi alterado. Se não reconhece, troque a senha dessa pessoa ou remova o acesso.');
      end if;
      return null;
    end if;
    if public._exigir_mfa() and not public._totp_recente(10) then
      raise exception 'Para alterar o PIX, confirme o código do autenticador (verificação feita há mais de 10 minutos).'
        using errcode = '42501', hint = 'mfa_recente';
    end if;
  end if;

  if nullif(trim(new.pix_qr_url), '') is not null
     and new.pix_qr_url !~ '^https://nljoactpuhkaknzoeoqj\.supabase\.co/storage/v1/object/public/publico/pix/[0-9]+\.(png|jpg|jpeg|webp)$' then
    raise exception 'Imagem do QR Code inválida: envie a imagem pelo próprio app.' using errcode = '22023';
  end if;
  if nullif(trim(new.pix_qr_path), '') is not null
     and new.pix_qr_path !~ '^pix/[0-9]+\.(png|jpg|jpeg|webp)$' then
    raise exception 'Caminho da imagem do QR Code inválido.' using errcode = '22023';
  end if;
  if nullif(trim(new.pix_qr_url), '') is not null and nullif(trim(new.pix_qr_path), '') is not null
     and right(new.pix_qr_url, char_length(new.pix_qr_path) + 1) <> '/' || new.pix_qr_path then
    raise exception 'Imagem do QR Code inválida: endereço e arquivo não conferem.' using errcode = '22023';
  end if;
  return new;
end;
$$;
drop trigger if exists proteger_configuracoes on public.configuracoes;
create trigger proteger_configuracoes before update or delete on public.configuracoes
  for each row execute function public.proteger_configuracoes();

create or replace function public.bloquear_truncate()
returns trigger language plpgsql as $$
begin
  raise exception 'Operação não permitida nesta tabela.' using errcode = '42501';
end;
$$;
drop trigger if exists configuracoes_sem_truncate on public.configuracoes;
create trigger configuracoes_sem_truncate before truncate on public.configuracoes
  for each statement execute function public.bloquear_truncate();

-- Ninguém apaga a linha de configurações pela API
drop policy if exists "lideranca altera" on public.configuracoes;
drop policy if exists "lideranca insere config" on public.configuracoes;
drop policy if exists "lideranca edita config" on public.configuracoes;
create policy "lideranca insere config" on public.configuracoes for insert to authenticated
  with check (public.is_admin());
create policy "lideranca edita config" on public.configuracoes for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
revoke delete, truncate on public.configuracoes from anon, authenticated;

-- =====================================================================
--  3) EXCLUSÃO ACIDENTAL / EM MASSA (M3)
--  Mais de 1 linha apagada por comando = erro. Exceções: geração automática de recorrências
--  (app.gerando) e rotinas internas do banco (app.sistema = '1', ex.: limpeza LGPD).
-- =====================================================================
create or replace function public.bloquear_exclusao_em_massa()
returns trigger language plpgsql as $$
declare n bigint;
begin
  if coalesce(current_setting('app.gerando', true), '') in ('1', 'on')
     or coalesce(current_setting('app.sistema', true), '') = '1' then
    return null;
  end if;
  select count(*) into n from apagadas;
  if n > 1 then
    raise exception 'Por segurança, só é possível apagar um item de cada vez (este comando apagaria % itens).', n
      using errcode = '42501', hint = 'exclusao_em_massa';
  end if;
  return null;
end;
$$;
do $$
declare t text;
begin
  foreach t in array array['pedidos_oracao', 'eventos', 'programacoes_recorrentes',
                           'categorias', 'horarios', 'ministerios'] loop
    execute format('drop trigger if exists bloquear_exclusao_em_massa on public.%I', t);
    execute format('create trigger bloquear_exclusao_em_massa after delete on public.%I
                    referencing old table as apagadas
                    for each statement execute function public.bloquear_exclusao_em_massa()', t);
    execute format('drop trigger if exists %I on public.%I', t || '_sem_truncate', t);
    execute format('create trigger %I before truncate on public.%I
                    for each statement execute function public.bloquear_truncate()', t || '_sem_truncate', t);
  end loop;
end $$;

-- Limpeza de pedidos antigos (rotina interna que apaga vários de uma vez): precisa de app.sistema.
-- Se a versão atual (banco.sql ou 03_b) ainda não marca app.sistema, é trocada por uma que marca
-- (mesma regra de retenção do banco.sql).
do $$
begin
  if not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public' and p.proname = 'limpar_pedidos_antigos'
                    and p.prosrc like '%app.sistema%') then
    raise notice 'limpar_pedidos_antigos sem app.sistema: redefinida pelo 04_c_admin.sql';
    execute $f$
      create or replace function public.limpar_pedidos_antigos()
      returns int language plpgsql volatile security definer set search_path = public as $b$
      declare n int; v_ant text := coalesce(current_setting('app.sistema', true), '');
      begin
        if not public.is_admin() then raise exception 'sem permissão'; end if;
        perform set_config('app.sistema', '1', true);
        delete from public.pedidos_oracao
         where status <> 'aberto' and coalesce(atendido_em, criado_em) < now() - interval '12 months';
        get diagnostics n = row_count;
        perform set_config('app.sistema', v_ant, true);
        return n;
      end;
      $b$;
    $f$;
    revoke execute on function public.limpar_pedidos_antigos() from anon, public;
    grant execute on function public.limpar_pedidos_antigos() to authenticated;
  end if;
end $$;

-- "Excluir esta e as próximas" de uma programação recorrente (antes o app apagava vários eventos
-- direto). Apaga as datas a partir de p_data (inclusive as editadas uma a uma) e encerra a regra
-- na véspera; se não sobra nenhuma data, a regra sai. Histórico (datas passadas) fica.
create or replace function public.encerrar_recorrencia_a_partir(p_regra bigint, p_data date)
returns int language plpgsql volatile security definer set search_path = public as $$
declare
  v_ant  text := coalesce(current_setting('app.sistema', true), '');
  r      public.programacoes_recorrentes%rowtype;
  v_apag jsonb;
  n      int;
begin
  if not public.is_admin() then raise exception 'sem permissão' using errcode = '42501'; end if;
  select * into r from public.programacoes_recorrentes where id = p_regra for update;
  if not found then raise exception 'Programação não encontrada.' using errcode = 'P0002'; end if;
  if p_data is null then raise exception 'Data inválida.' using errcode = '22023'; end if;

  perform set_config('app.sistema', '1', true);
  with x as (
    delete from public.eventos where recorrencia_id = p_regra and data >= p_data returning *
  )
  select count(*), coalesce(jsonb_agg(to_jsonb(x) order by x.data), '[]'::jsonb) into n, v_apag from x;

  if p_data - 1 < r.data_inicio then
    delete from public.programacoes_recorrentes where id = p_regra;
  else
    update public.programacoes_recorrentes set data_fim = p_data - 1 where id = p_regra;
  end if;
  perform set_config('app.sistema', v_ant, true);

  perform public.registrar_auditoria('programacoes_recorrentes', 'ENCERRAR_A_PARTIR', p_regra::text,
    jsonb_build_object('regra', to_jsonb(r), 'eventos_apagados', v_apag),
    jsonb_build_object('a_partir_de', p_data, 'quantidade', n));
  return n;
end;
$$;
revoke execute on function public.encerrar_recorrencia_a_partir(bigint, date) from anon, public;
grant execute on function public.encerrar_recorrencia_a_partir(bigint, date) to authenticated;

-- Insere de volta uma linha guardada em jsonb (mesmo id; colunas calculadas/geradas ficam de fora)
create or replace function public._inserir_linha(p_tabela regclass, p_linha jsonb)
returns void language plpgsql volatile security definer set search_path = public as $$
declare v_cols text;
begin
  select string_agg(quote_ident(attname), ', ' order by attnum) into v_cols
    from pg_attribute
   where attrelid = p_tabela and attnum > 0 and not attisdropped and attgenerated = '';
  execute format('insert into %s (%s) overriding system value select %s from jsonb_populate_record(null::%s, $1)',
                 p_tabela, v_cols, v_cols, p_tabela)
    using p_linha;
end;
$$;
revoke execute on function public._inserir_linha(regclass, jsonb) from anon, authenticated, public;

-- Restaurar um pedido de oração ou evento apagado (só o administrador principal).
-- Usa a linha completa guardada no registro de atividades.
create or replace function public.restaurar_da_auditoria(p_id bigint)
returns text language plpgsql volatile security definer set search_path = public as $$
declare
  a public.auditoria%rowtype;
  v jsonb;
  v_id bigint;
begin
  if not public.is_principal() then
    raise exception 'Só o administrador principal pode restaurar.' using errcode = '42501';
  end if;
  select * into a from public.auditoria where id = p_id;
  if not found or a.operacao <> 'DELETE' or a.tabela not in ('pedidos_oracao', 'eventos') or a.antes is null then
    raise exception 'Este registro não pode ser restaurado.' using errcode = '22023';
  end if;
  if exists (select 1 from public.auditoria
              where operacao = 'RESTAURAR' and tabela = a.tabela and antes ->> 'auditoria_id' = p_id::text) then
    raise exception 'Este item já foi restaurado.' using errcode = '23505';
  end if;
  v := a.antes;
  v_id := (v ->> 'id')::bigint;

  if a.tabela = 'eventos' then
    if exists (select 1 from public.eventos where id = v_id) then
      raise exception 'Este evento já existe na agenda.' using errcode = '23505';
    end if;
    if (v ->> 'categoria_id') is not null
       and not exists (select 1 from public.categorias where id = (v ->> 'categoria_id')::bigint) then
      v := v || jsonb_build_object('categoria_id', null);
    end if;
    if (v ->> 'recorrencia_id') is not null
       and not exists (select 1 from public.programacoes_recorrentes where id = (v ->> 'recorrencia_id')::bigint) then
      v := v || jsonb_build_object('recorrencia_id', null);
    end if;
    if (v ->> 'recorrencia_id') is not null and exists (
         select 1 from public.eventos where recorrencia_id = (v ->> 'recorrencia_id')::bigint
                                        and data = (v ->> 'data')::date) then
      raise exception 'Já existe um evento desta programação nesta data.' using errcode = '23505';
    end if;
    perform public._inserir_linha('public.eventos'::regclass, v);
  else
    if not (v ? 'pedido') then
      raise exception 'O texto deste pedido já foi descartado (prazo de restauração de 30 dias).' using errcode = '22023';
    end if;
    if exists (select 1 from public.pedidos_oracao where id = v_id) then
      raise exception 'Este pedido já existe.' using errcode = '23505';
    end if;
    -- Restaura exatamente como estava: os gatilhos de envio (que zeram status, data, limites
    -- de spam) não valem para a restauração. Desligados só dentro desta transação.
    alter table public.pedidos_oracao disable trigger user;
    perform public._inserir_linha('public.pedidos_oracao'::regclass, v);
    alter table public.pedidos_oracao enable trigger user;
  end if;

  -- (pedido: não duplica o texto no registro; a linha completa já está no registro p_id)
  perform public.registrar_auditoria(a.tabela, 'RESTAURAR', v_id::text,
    jsonb_build_object('auditoria_id', p_id),
    case when a.tabela = 'pedidos_oracao' then jsonb_build_object('id', v_id) else v end);
  return 'ok';
end;
$$;
revoke execute on function public.restaurar_da_auditoria(bigint) from anon, public;
grant execute on function public.restaurar_da_auditoria(bigint) to authenticated;

-- =====================================================================
--  4) ARQUIVOS (Storage) — B3
--  Pasta pix/ (QR Code): só o administrador principal envia/troca/apaga; nome do arquivo fixo
--  (pix/<número>.png|jpg|jpeg|webp). Outras pastas: liderança.
--  Leitura: o bucket "publico" é público — o site mostra a imagem pelo endereço público
--  (/storage/v1/object/public/...), que o Supabase serve SEM consultar as regras abaixo.
--  Por isso a regra de leitura ampla ("todos veem") foi removida: ela só servia para LISTAR
--  os arquivos pela API. Agora só a liderança lista (necessário para trocar/remover pelo app).
-- =====================================================================
create or replace function public.pode_gravar_arquivo(p_bucket text, p_nome text)
returns boolean language sql stable security definer set search_path = public as $$
  select p_bucket = 'publico'
     and case when split_part(coalesce(p_nome, ''), '/', 1) = 'pix'
              then public.is_principal()
                   and p_nome ~ '^pix/[0-9]+\.(png|jpg|jpeg|webp)$'
                   and (not public._exigir_mfa() or public._totp_recente(10))
              else public.is_admin() end;
$$;
create or replace function public.pode_apagar_arquivo(p_bucket text, p_nome text)
returns boolean language sql stable security definer set search_path = public as $$
  select p_bucket = 'publico'
     and case when split_part(coalesce(p_nome, ''), '/', 1) = 'pix'
              then public.is_principal()
              else public.is_admin() end;
$$;
revoke execute on function public.pode_gravar_arquivo(text, text), public.pode_apagar_arquivo(text, text) from anon, public;
grant execute on function public.pode_gravar_arquivo(text, text), public.pode_apagar_arquivo(text, text) to authenticated;

do $$
begin
  if exists (select 1 from information_schema.tables where table_schema = 'storage' and table_name = 'objects') then
    drop policy if exists "lideranca envia arquivos" on storage.objects;
    drop policy if exists "lideranca altera arquivos" on storage.objects;
    drop policy if exists "lideranca apaga arquivos" on storage.objects;
    drop policy if exists "todos veem arquivos publicos" on storage.objects;
    drop policy if exists "publico: envia" on storage.objects;
    drop policy if exists "publico: altera" on storage.objects;
    drop policy if exists "publico: apaga" on storage.objects;
    drop policy if exists "publico: lideranca lista" on storage.objects;
    create policy "publico: envia" on storage.objects for insert to authenticated
      with check (public.pode_gravar_arquivo(bucket_id, name));
    create policy "publico: altera" on storage.objects for update to authenticated
      using (public.pode_gravar_arquivo(bucket_id, name)) with check (public.pode_gravar_arquivo(bucket_id, name));
    create policy "publico: apaga" on storage.objects for delete to authenticated
      using (public.pode_apagar_arquivo(bucket_id, name));
    create policy "publico: lideranca lista" on storage.objects for select to authenticated
      using (bucket_id = 'publico' and public.is_admin());
  end if;
end $$;

-- =====================================================================
--  5) MONITORAMENTO — resumo para a aba "Segurança" (só o administrador principal)
-- =====================================================================
create or replace function public.resumo_seguranca()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  r jsonb;
  v_cadastros int;
begin
  if not public.is_principal() then
    raise exception 'Só o administrador principal vê o resumo de segurança.' using errcode = '42501';
  end if;
  select jsonb_build_object(
    'eventos_24h', coalesce((select jsonb_object_agg(tipo, n) from (
        select tipo, count(*) n from public.eventos_seguranca
         where quando > now() - interval '24 hours' group by tipo) x), '{}'::jsonb),
    'eventos_7d', coalesce((select jsonb_object_agg(tipo, n) from (
        select tipo, count(*) n from public.eventos_seguranca
         where quando > now() - interval '7 days' group by tipo) x), '{}'::jsonb),
    'total_24h', (select count(*) from public.eventos_seguranca where quando > now() - interval '24 hours'),
    'total_7d',  (select count(*) from public.eventos_seguranca where quando > now() - interval '7 days'),
    'alertas_nao_lidos', (select count(*) from public.alertas where not lido),
    'alertas_pix_nao_lidos', (select count(*) from public.alertas where not lido and tipo = 'pix'),
    'atividades_24h', (select count(*) from public.auditoria where quando > now() - interval '24 hours'),
    'exclusoes_7d', (select count(*) from public.auditoria
                      where operacao in ('DELETE') and quando > now() - interval '7 days')
  ) into r;
  -- contas novas criadas nos últimos 7 dias (o cadastro é aberto: conta nova sem convite merece atenção)
  begin
    select count(*) into v_cadastros from auth.users where created_at > now() - interval '7 days';
    r := r || jsonb_build_object('contas_novas_7d', v_cadastros);
  exception when others then null;
  end;
  return r;
end;
$$;
revoke execute on function public.resumo_seguranca() from anon, public;
grant execute on function public.resumo_seguranca() to authenticated;

-- Funções internas: nunca pela API
revoke execute on function public._chamada_pela_api(), public._exigir_mfa(), public._totp_recente(int),
  public._agora_br(), public.auditar_alteracao(), public.proteger_configuracoes(),
  public.bloquear_exclusao_em_massa(), public.bloquear_truncate()
  from anon, authenticated, public;
-- (as regras do Storage chamam pode_gravar_arquivo, que é security definer e chama as internas como dono)
