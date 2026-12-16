-- =====================================================================
--  SEGURANÇA (C1) — REGISTRO DE ATIVIDADES, EVENTOS DE SEGURANÇA E ALERTAS
--  Roda logo depois do banco.sql (antes dos outros arquivos de segurança).
--  Idempotente: pode rodar de novo sem perder nada.
--
--  • auditoria          — quem fez o quê (antes/depois). Ninguém altera nem apaga pela internet;
--                          só o administrador principal lê. Guardada por 2 anos.
--  • eventos_seguranca  — tentativas suspeitas (convite errado, MFA, bloqueios...). Só o principal lê.
--  • alertas            — avisos para o administrador principal (ex.: "Chave PIX alterada").
--                          Só o principal lê e marca como lido.
--  Funções de registro (security definer): registrar_auditoria, registrar_evento_seguranca, criar_alerta.
-- =====================================================================

-- ---------- tabelas ----------
create table if not exists public.auditoria (
  id         bigserial primary key,
  quando     timestamptz not null default now(),
  quem_email text,
  quem_id    uuid,
  tabela     text not null,
  operacao   text not null,
  registro   text,
  antes      jsonb,
  depois     jsonb
);
create index if not exists auditoria_quando_idx on public.auditoria (quando desc);
create index if not exists auditoria_tabela_idx on public.auditoria (tabela, operacao, quando desc);

create table if not exists public.eventos_seguranca (
  id      bigserial primary key,
  quando  timestamptz not null default now(),
  tipo    text not null,
  email   text,
  detalhe jsonb
);
create index if not exists eventos_seguranca_quando_idx on public.eventos_seguranca (quando desc);
create index if not exists eventos_seguranca_tipo_idx on public.eventos_seguranca (tipo, quando desc);

create table if not exists public.alertas (
  id       bigserial primary key,
  quando   timestamptz not null default now(),
  tipo     text not null,
  mensagem text not null,
  lido     boolean not null default false
);
create index if not exists alertas_nao_lidos_idx on public.alertas (quando desc) where not lido;

-- ---------- histórico imutável: nada de UPDATE/DELETE/TRUNCATE ----------
-- Vale até para quem tem a chave de serviço ou o SQL Editor. A única exceção é a limpeza
-- automática (retenção de 2 anos), que roda com app.sistema = '1'.
create or replace function public.auditoria_imutavel()
returns trigger language plpgsql as $$
begin
  if coalesce(current_setting('app.sistema', true), '') = '1' then
    return coalesce(old, new);
  end if;
  raise exception 'O registro de atividades não pode ser alterado nem apagado.'
    using errcode = '42501';
end;
$$;
do $$
declare t text;
begin
  foreach t in array array['auditoria', 'eventos_seguranca'] loop
    execute format('drop trigger if exists %I on public.%I', t || '_imutavel', t);
    execute format('create trigger %I before update or delete on public.%I
                    for each row execute function public.auditoria_imutavel()', t || '_imutavel', t);
    execute format('drop trigger if exists %I on public.%I', t || '_sem_truncate', t);
    execute format('create trigger %I before truncate on public.%I
                    for each statement execute function public.auditoria_imutavel()', t || '_sem_truncate', t);
  end loop;
end $$;

-- Alertas: só a coluna "lido" pode mudar (e só de falso para verdadeiro)
create or replace function public.alertas_so_marcar_lido()
returns trigger language plpgsql as $$
begin
  if coalesce(current_setting('app.sistema', true), '') = '1' then
    return coalesce(new, old);
  end if;
  if tg_op = 'DELETE' then
    raise exception 'Alertas não podem ser apagados.' using errcode = '42501';
  end if;
  if (new.id, new.quando, new.tipo, new.mensagem) is distinct from (old.id, old.quando, old.tipo, old.mensagem)
     or (old.lido and not new.lido) then
    raise exception 'Só é possível marcar o alerta como lido.' using errcode = '42501';
  end if;
  return new;
end;
$$;
drop trigger if exists alertas_so_marcar_lido on public.alertas;
create trigger alertas_so_marcar_lido before update or delete on public.alertas
  for each row execute function public.alertas_so_marcar_lido();

-- ---------- funções de registro ----------
-- Quem: sempre pelo token (JWT) de quem fez a ação; sem token = rotina do sistema.
create or replace function public.registrar_auditoria(
  p_tabela text, p_operacao text, p_registro text, p_antes jsonb, p_depois jsonb)
returns void language plpgsql volatile security definer set search_path = public as $$
declare
  v_email text := lower(nullif(auth.jwt() ->> 'email', ''));
  v_id    uuid;
begin
  begin
    v_id := auth.uid();
  exception when others then
    v_id := null;
  end;
  insert into public.auditoria (quem_email, quem_id, tabela, operacao, registro, antes, depois)
  values (coalesce(v_email, case when coalesce(auth.jwt() ->> 'role', '') = 'service_role'
                                 then 'chave de serviço' else 'sistema' end),
          v_id, left(p_tabela, 60), left(p_operacao, 40), left(p_registro, 200), p_antes, p_depois);
end;
$$;

-- Eventos de segurança. Pode ser chamada pelo app logado (ex.: falha de MFA), por isso tem limites:
-- tamanho, e o e-mail/ID do token de quem chamou ficam gravados junto (não dá para se passar por outro).
create or replace function public.registrar_evento_seguranca(p_tipo text, p_email text, p_detalhe jsonb)
returns void language plpgsql volatile security definer set search_path = public as $$
declare
  v_det jsonb := coalesce(p_detalhe, '{}'::jsonb);
  v_jwt_email text := lower(nullif(auth.jwt() ->> 'email', ''));
  v_sub text := nullif(auth.jwt() ->> 'sub', '');
begin
  if p_tipo is null or char_length(p_tipo) > 60 or p_tipo !~ '^[a-z0-9_.:-]+$' then
    raise exception 'tipo de evento inválido';
  end if;
  if jsonb_typeof(v_det) <> 'object' then
    v_det := jsonb_build_object('valor', v_det);
  end if;
  if pg_column_size(v_det) > 4000 then
    v_det := jsonb_build_object('aviso', 'detalhe grande demais, descartado');
  end if;
  -- chamada direta pelo app logado: no máximo 30 eventos por minuto por conta (evita inundar a tabela)
  if coalesce(current_setting('role', true), '') in ('anon', 'authenticated') and v_sub is not null
     and (select count(*) from public.eventos_seguranca
           where quando > now() - interval '1 minute' and detalhe ->> '_sub' = v_sub) >= 30 then
    return;
  end if;
  if v_jwt_email is not null then v_det := v_det || jsonb_build_object('_quem', v_jwt_email); end if;
  if v_sub is not null then v_det := v_det || jsonb_build_object('_sub', v_sub); end if;
  insert into public.eventos_seguranca (tipo, email, detalhe)
  values (p_tipo, left(lower(nullif(trim(p_email), '')), 200), v_det);
end;
$$;

create or replace function public.criar_alerta(p_tipo text, p_mensagem text)
returns void language plpgsql volatile security definer set search_path = public as $$
begin
  insert into public.alertas (tipo, mensagem)
  values (left(coalesce(p_tipo, 'geral'), 40), left(coalesce(p_mensagem, ''), 1000));
end;
$$;

-- Muitas tentativas suspeitas do mesmo tipo em 1 hora → alerta para o administrador principal
-- (no máximo um alerta por tipo por hora).
create or replace function public.eventos_seguranca_alertar()
returns trigger language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if new.tipo in ('pix_bloqueado') then
    return new;  -- já gera alerta próprio
  end if;
  select count(*) into n from public.eventos_seguranca
   where tipo = new.tipo and quando > now() - interval '1 hour';
  if n >= 10 and not exists (select 1 from public.alertas
                              where tipo = 'seguranca' and quando > now() - interval '1 hour'
                                and mensagem like '%[' || new.tipo || ']%') then
    perform public.criar_alerta('seguranca',
      'Muitas tentativas suspeitas na última hora: ' || n || ' ocorrências [' || new.tipo || ']. '
      || 'Veja a aba Segurança em Atividades e alertas.');
  end if;
  return new;
end;
$$;
drop trigger if exists eventos_seguranca_alertar on public.eventos_seguranca;
create trigger eventos_seguranca_alertar after insert on public.eventos_seguranca
  for each row execute function public.eventos_seguranca_alertar();
revoke execute on function public.eventos_seguranca_alertar() from anon, authenticated, public;

-- ---------- regras de acesso (RLS) ----------
alter table public.auditoria         enable row level security;
alter table public.eventos_seguranca enable row level security;
alter table public.alertas           enable row level security;

drop policy if exists "principal le auditoria" on public.auditoria;
create policy "principal le auditoria" on public.auditoria for select to authenticated
  using (public.is_principal());
drop policy if exists "principal le eventos de seguranca" on public.eventos_seguranca;
create policy "principal le eventos de seguranca" on public.eventos_seguranca for select to authenticated
  using (public.is_principal());
drop policy if exists "principal le alertas" on public.alertas;
create policy "principal le alertas" on public.alertas for select to authenticated
  using (public.is_principal());
drop policy if exists "principal marca alerta lido" on public.alertas;
create policy "principal marca alerta lido" on public.alertas for update to authenticated
  using (public.is_principal()) with check (public.is_principal());

-- Privilégios: o Supabase dá tudo para anon/authenticated por padrão — aqui fica só o necessário.
revoke all on public.auditoria, public.eventos_seguranca, public.alertas from anon, authenticated, public;
revoke all on sequence public.auditoria_id_seq, public.eventos_seguranca_id_seq, public.alertas_id_seq
  from anon, authenticated, public;
grant select on public.auditoria, public.eventos_seguranca, public.alertas to authenticated;
grant update (lido) on public.alertas to authenticated;

-- Funções de registro: nunca para visitantes (anon).
-- registrar_auditoria e criar_alerta: só por dentro de funções/gatilhos do banco (security definer).
-- registrar_evento_seguranca: também liberada para a liderança logada (o app registra falhas de MFA etc.).
revoke execute on function public.registrar_auditoria(text, text, text, jsonb, jsonb) from anon, authenticated, public;
revoke execute on function public.criar_alerta(text, text) from anon, authenticated, public;
revoke execute on function public.registrar_evento_seguranca(text, text, jsonb) from anon, public;
grant execute on function public.registrar_evento_seguranca(text, text, jsonb) to authenticated;
revoke execute on function public.auditoria_imutavel(), public.alertas_so_marcar_lido() from anon, authenticated, public;

-- ---------- retenção: 2 anos ----------
-- Pedidos de oração apagados guardam a linha completa só por 30 dias (para poder restaurar);
-- depois disso o registro fica só com dados não sensíveis (LGPD: minimização).
create or replace function public.limpar_auditoria()
returns jsonb language plpgsql volatile security definer set search_path = public as $$
declare
  v_ant text := coalesce(current_setting('app.sistema', true), '');
  n1 int; n2 int; n3 int; n4 int;
begin
  perform set_config('app.sistema', '1', true);
  delete from public.auditoria where quando < now() - interval '2 years';
  get diagnostics n1 = row_count;
  delete from public.eventos_seguranca where quando < now() - interval '2 years';
  get diagnostics n2 = row_count;
  delete from public.alertas where lido and quando < now() - interval '1 year';
  get diagnostics n3 = row_count;
  update public.auditoria
     set antes = jsonb_build_object('id', antes -> 'id', 'status', antes -> 'status',
                                    'criado_em', antes -> 'criado_em', 'minimizado', true)
   where tabela = 'pedidos_oracao' and operacao = 'DELETE'
     and quando < now() - interval '30 days'
     and antes ? 'pedido';
  get diagnostics n4 = row_count;
  perform set_config('app.sistema', v_ant, true);
  return jsonb_build_object('auditoria', n1, 'eventos_seguranca', n2, 'alertas', n3, 'pedidos_minimizados', n4);
end;
$$;
revoke execute on function public.limpar_auditoria() from anon, authenticated, public;

-- Limpeza diária (04h40 UTC), se o pg_cron estiver disponível (mesmo padrão da geração de recorrências).
do $$
begin
  begin
    create extension if not exists pg_cron;
  exception when others then null;
  end;
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'limpar_auditoria';
    perform cron.schedule('limpar_auditoria', '40 4 * * *', 'select public.limpar_auditoria()');
  end if;
exception when others then null;
end $$;
