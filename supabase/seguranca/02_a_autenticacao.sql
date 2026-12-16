-- =====================================================================
--  SEGURANÇA — AUTENTICAÇÃO DA LIDERANÇA (agente A)
--  Anexado ao fim do banco.sql (depois de 01_c_auditoria.sql). Idempotente: pode rodar de novo.
--
--  O que muda:
--   • O acesso da liderança passa a ser ligado ao ID da CONTA (admins.user_id), não ao e-mail.
--     Criar uma conta com o e-mail de alguém da lista NÃO dá acesso: é preciso o código de convite.
--   • A sessão precisa existir (sair de todos os aparelhos / trocar a senha derruba na hora).
--   • Verificação em 2 etapas (autenticador): quem cadastrou precisa do código a cada login;
--     com "exigir_mfa" ligado, ninguém da liderança entra sem ela.
--   • Código de convite maior (12 caracteres) e guardado com hash + sal; resposta única nos erros.
--   • Coluna "dono": ninguém remove nem rebaixa o dono pelo app (só pelo banco).
--   • O e-mail de exemplo (SEU-EMAIL-AQUI) nunca mais entra como administrador.
-- =====================================================================

-- Funções de criptografia (no Supabase o pgcrypto já existe no schema "extensions")
create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;

-- ---------- CONFIGURAÇÃO DE SEGURANÇA (1 linha) ----------
create table if not exists public.seguranca_config (
  id int primary key default 1 check (id = 1),
  exigir_mfa boolean not null default false
);
alter table public.seguranca_config add column if not exists exigir_mfa boolean not null default false;
-- Marca interna: a ligação automática admins → conta (pelo e-mail) só acontece UMA vez (na 1ª aplicação)
alter table public.seguranca_config add column if not exists migracao_user_id_feita boolean not null default false;
insert into public.seguranca_config (id) values (1) on conflict (id) do nothing;
alter table public.seguranca_config enable row level security;
revoke all on public.seguranca_config from anon, authenticated;

-- ---------- NOVAS COLUNAS DA LISTA DE ACESSO ----------
alter table public.admins add column if not exists user_id uuid references auth.users(id) on delete set null;
alter table public.admins add column if not exists dono boolean not null default false;

-- E-mail sempre minúsculo e sem espaços (gatilho normaliza; a regra "check" garante)
create or replace function public.admins_normaliza_email()
returns trigger language plpgsql set search_path = public as $$
begin
  new.email := lower(btrim(new.email));
  return new;
end;
$$;
drop trigger if exists admins_normaliza_email on public.admins;
create trigger admins_normaliza_email before insert or update of email on public.admins
  for each row execute function public.admins_normaliza_email();

-- Nunca deixar o app sem administrador ativo/principal; o DONO não sai nem é rebaixado pelo app.
-- Conta apagada (user_id vira nulo): a linha é desativada — nunca passa para outra conta.
create or replace function public.proteger_ultimo_admin()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_app boolean := coalesce(auth.jwt() ->> 'sub', '') <> '';   -- veio do app (usuário logado)?
begin
  if tg_op = 'DELETE' then
    if old.dono then
      raise exception 'o dono do sistema não pode ser removido (só pelo banco de dados)';
    end if;
    if old.ativado and old.user_id is not null
       and not exists (select 1 from public.admins
                        where ativado and user_id is not null and email <> old.email) then
      raise exception 'não é possível remover o último administrador ativo';
    end if;
    if old.ativado and old.principal and old.user_id is not null
       and not exists (select 1 from public.admins
                        where ativado and principal and user_id is not null and email <> old.email) then
      raise exception 'não é possível remover o último administrador principal';
    end if;
    return old;
  end if;

  -- UPDATE
  if old.user_id is not null and new.user_id is null then
    new.ativado := false;          -- a conta foi apagada: precisa de convite novo
    return new;
  end if;
  if v_app and (old.dono is distinct from new.dono) then
    raise exception 'o dono do sistema só pode ser alterado pelo banco de dados';
  end if;
  if v_app and old.dono and (not new.ativado or not new.principal) then
    raise exception 'o dono do sistema não pode ser removido nem deixar de ser principal';
  end if;
  if old.ativado and old.principal and old.user_id is not null and not (new.ativado and new.principal)
     and not exists (select 1 from public.admins
                      where ativado and principal and user_id is not null and email <> old.email) then
    raise exception 'não é possível remover o último administrador principal';
  end if;
  return new;
end;
$$;
drop trigger if exists proteger_ultimo_admin on public.admins;
create trigger proteger_ultimo_admin before delete or update on public.admins
  for each row execute function public.proteger_ultimo_admin();

-- ---------- MIGRAÇÃO (segura para rodar de novo) ----------
do $$
declare
  v_feita boolean;
  r record;
  v_uid uuid;
  v_n int;
begin
  alter table public.admins disable trigger proteger_ultimo_admin;

  -- 1) e-mail de exemplo nunca é administrador
  delete from public.admins where lower(btrim(email)) like 'seu-email-aqui%';

  -- 2) e-mails em minúsculas (se já existir a versão minúscula, a duplicada sai)
  delete from public.admins a
   where a.email <> lower(btrim(a.email))
     and exists (select 1 from public.admins b where b.email = lower(btrim(a.email)));
  update public.admins set email = lower(btrim(email)) where email <> lower(btrim(email));

  -- 3) linhas ATIVADAS sem conta ligada
  select migracao_user_id_feita into v_feita from public.seguranca_config where id = 1;
  for r in select * from public.admins where ativado and user_id is null order by criado_em loop
    v_uid := null;
    if not coalesce(v_feita, false) then
      -- só na 1ª aplicação: liga à conta que JÁ existe com o mesmo e-mail (caso real: 2 admins com conta)
      select count(*), (array_agg(u.id))[1] into v_n, v_uid
        from auth.users u where lower(u.email) = r.email;
      if v_n <> 1 or exists (select 1 from public.admins where user_id = v_uid) then
        v_uid := null;
      end if;
    end if;
    if v_uid is not null then
      update public.admins set user_id = v_uid where email = r.email;
      perform public.registrar_evento_seguranca('admin_ligado_na_migracao', r.email,
        jsonb_build_object('user_id', v_uid));
    else
      -- sem conta (ou depois da 1ª aplicação): NUNCA dar acesso pelo e-mail → desativa
      update public.admins set ativado = false, principal = false where email = r.email;
      perform public.registrar_evento_seguranca('admin_desativado_sem_conta', r.email,
        jsonb_build_object('motivo', 'linha ativada sem conta ligada; precisa de novo convite'));
    end if;
  end loop;

  -- 4) convites antigos (hash sem sal) deixam de valer: o principal gera um código novo
  update public.admins set convite_hash = null, convite_expira = null, tentativas = 0
   where convite_hash is not null and convite_hash not like '$2%';

  update public.seguranca_config set migracao_user_id_feita = true where id = 1;
  alter table public.admins enable trigger proteger_ultimo_admin;
end $$;

create unique index if not exists admins_user_id_uk on public.admins (user_id) where user_id is not null;
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'admins_email_minusculo') then
    alter table public.admins add constraint admins_email_minusculo check (email = lower(btrim(email)));
  end if;
end $$;

-- ---------- QUEM ESTÁ LOGADO É DA LIDERANÇA? ----------
-- Sessão válida: o token pertence a uma sessão que ainda existe (revogação imediata) e,
-- se a verificação em 2 etapas é exigida (ou a pessoa já tem autenticador), o token é aal2.
create or replace function public.sessao_lideranca_ok()
returns boolean language sql stable security definer set search_path = public as $$
  select auth.uid() is not null
     and exists (
           select 1 from auth.sessions s
            where s.user_id = auth.uid()
              and s.id = (case when coalesce(auth.jwt() ->> 'session_id', '')
                                    ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
                               then (auth.jwt() ->> 'session_id')::uuid end))
     and (coalesce(auth.jwt() ->> 'aal', '') = 'aal2'
          or (not coalesce((select c.exigir_mfa from public.seguranca_config c where c.id = 1), false)
              and not exists (select 1 from auth.mfa_factors f
                               where f.user_id = auth.uid() and f.status = 'verified')));
$$;

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select auth.uid() is not null
     and exists (select 1 from public.admins a where a.user_id = auth.uid() and a.ativado)
     and public.sessao_lideranca_ok();
$$;

create or replace function public.is_principal()
returns boolean language sql stable security definer set search_path = public as $$
  select auth.uid() is not null
     and exists (select 1 from public.admins a where a.user_id = auth.uid() and a.ativado and a.principal)
     and public.sessao_lideranca_ok();
$$;

-- O app pergunta "como está o meu acesso?" para decidir as telas (código, cadastro do autenticador...)
create or replace function public.meu_acesso()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  r public.admins%rowtype;
  v_achou boolean := false;
  v_exigir boolean := coalesce((select c.exigir_mfa from public.seguranca_config c where c.id = 1), false);
  v_fator boolean := false;
begin
  if v_uid is not null then
    select * into r from public.admins where user_id = v_uid;
    v_achou := found;
    v_fator := exists (select 1 from auth.mfa_factors f where f.user_id = v_uid and f.status = 'verified');
  end if;
  return jsonb_build_object(
    'na_lista',      v_achou,
    'ativado',       v_achou and r.ativado,
    'principal',     v_achou and r.ativado and r.principal,
    'dono',          v_achou and r.dono,
    'precisa_mfa',   v_exigir,
    'tem_fator_mfa', v_fator,
    'aal',           coalesce(auth.jwt() ->> 'aal', 'aal1'),
    'liberado',      public.is_admin());
end;
$$;

-- ---------- CONVITES ----------
-- Código de 12 caracteres sem letras/números parecidos (sem 0/O, 1/I/L): ~59 bits de acaso
create or replace function public.novo_codigo_convite()
returns text language plpgsql volatile set search_path = public, extensions as $$
declare
  a text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';  -- 31 símbolos
  b bytea := gen_random_bytes(24);
  r text := '';
  i int := 0;
  v int;
begin
  -- rejeição para não enviesar: usa só bytes < 248 (8 × 31)
  while length(r) < 12 loop
    if i >= length(b) then b := gen_random_bytes(24); i := 0; end if;
    v := get_byte(b, i);
    i := i + 1;
    if v < 248 then r := r || substr(a, (v % 31) + 1, 1); end if;
  end loop;
  return r;
end;
$$;

-- Normaliza o que a pessoa digitou: só letras/números, maiúsculas (aceita "ABCD-EFGH-JKMN")
create or replace function public.normaliza_codigo_convite(p text)
returns text language sql immutable as $$
  select upper(regexp_replace(coalesce(p, ''), '[^A-Za-z0-9]', '', 'g'));
$$;

-- O administrador principal gera (ou renova) o código de convite de alguém. Validade: 7 dias.
create or replace function public.gerar_convite(p_email text, p_nome text default null)
returns text language plpgsql volatile security definer set search_path = public, extensions as $$
declare
  v_email  text := lower(btrim(coalesce(p_email, '')));
  v_nome   text := nullif(left(btrim(coalesce(p_nome, '')), 80), '');
  v_codigo text;
begin
  if not public.is_principal() then raise exception 'só o administrador principal pode dar acesso'; end if;
  if length(v_email) > 254 or v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'e-mail inválido'; end if;
  if v_email like 'seu-email-aqui%' then raise exception 'e-mail inválido'; end if;
  if exists (select 1 from public.admins where email = v_email and ativado) then
    raise exception 'esta pessoa já tem acesso ativo';
  end if;
  v_codigo := public.novo_codigo_convite();
  insert into public.admins (email, nome, ativado, convite_hash, convite_expira, tentativas)
  values (v_email, v_nome, false, crypt(v_codigo, gen_salt('bf', 8)), now() + interval '7 days', 0)
  on conflict (email) do update
    set nome = coalesce(excluded.nome, public.admins.nome),
        convite_hash = excluded.convite_hash,
        convite_expira = excluded.convite_expira,
        tentativas = 0;
  return substr(v_codigo, 1, 4) || '-' || substr(v_codigo, 5, 4) || '-' || substr(v_codigo, 9, 4);
end;
$$;

-- A pessoa (já logada com a senha que criou) ativa o acesso com o código.
-- Sempre exige código válido. Qualquer erro devolve só 'invalido' (não revela se o e-mail está na lista).
-- Respostas: 'ok' | 'invalido'
create or replace function public.ativar_acesso(p_codigo text)
returns text language plpgsql volatile security definer set search_path = public, extensions as $$
declare
  v_uid   uuid := auth.uid();
  v_email text;
  v_cod   text := public.normaliza_codigo_convite(p_codigo);
  r public.admins%rowtype;
begin
  if v_uid is null then return 'invalido'; end if;
  if exists (select 1 from public.admins where user_id = v_uid and ativado) then return 'ok'; end if;

  -- e-mail da CONTA (fonte: auth.users), não do token
  select lower(u.email) into v_email from auth.users u where u.id = v_uid;
  if v_email is null then return 'invalido'; end if;

  select * into r from public.admins where email = v_email for update;   -- trava contra tentativas em paralelo
  if not found then
    perform crypt(v_cod, gen_salt('bf', 8));   -- mesmo tempo de resposta
    return 'invalido';
  end if;

  if r.ativado or r.convite_hash is null or r.convite_expira is null or r.convite_expira < now()
     or r.tentativas >= 5 or r.convite_hash not like '$2%' then
    perform crypt(v_cod, gen_salt('bf', 8));
    perform public.registrar_evento_seguranca('convite_recusado', v_email,
      jsonb_build_object('user_id', v_uid,
        'motivo', case when r.ativado then 'linha já ativada por outra conta'
                       when r.tentativas >= 5 then 'bloqueado'
                       else 'sem convite válido' end));
    return 'invalido';
  end if;

  if length(v_cod) <> 12 or crypt(v_cod, r.convite_hash) <> r.convite_hash then
    update public.admins set tentativas = tentativas + 1 where email = v_email;
    perform public.registrar_evento_seguranca('convite_codigo_errado', v_email,
      jsonb_build_object('user_id', v_uid, 'tentativa', r.tentativas + 1));
    if r.tentativas + 1 >= 5 then
      perform public.criar_alerta('convite_bloqueado',
        format('O convite de %s foi bloqueado depois de 5 códigos errados. Se não foi a pessoa, '
               'confira a Lista de acesso e gere um código novo.', v_email));
    end if;
    return 'invalido';
  end if;

  update public.admins set user_id = null where user_id = v_uid and email <> v_email and not ativado;
  update public.admins
     set ativado = true, user_id = v_uid, convite_hash = null, convite_expira = null, tentativas = 0
   where email = v_email;
  perform public.registrar_evento_seguranca('convite_ativado', v_email, jsonb_build_object('user_id', v_uid));
  return 'ok';
end;
$$;

-- ---------- LISTA DE ACESSO (tela do administrador principal) ----------
drop function if exists public.equipe_lista();
create or replace function public.equipe_lista()
returns table (email text, nome text, ativado boolean, tem_conta boolean, conta_ligada boolean,
               convite_expira timestamptz, principal boolean, dono boolean, tem_mfa boolean,
               convite_bloqueado boolean)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_principal() then
    raise exception 'só o administrador principal vê a lista de acesso';
  end if;
  return query
    select a.email, a.nome, a.ativado,
           exists (select 1 from auth.users u where lower(u.email) = a.email)
             or a.user_id is not null,
           a.user_id is not null,
           a.convite_expira, a.principal, a.dono,
           a.user_id is not null
             and exists (select 1 from auth.mfa_factors f where f.user_id = a.user_id and f.status = 'verified'),
           a.tentativas >= 5
    from public.admins a
    order by a.dono desc, a.principal desc, a.criado_em;
end;
$$;

-- O principal nomeia (ou tira) outro administrador principal. O dono nunca deixa de ser principal pelo app.
create or replace function public.definir_principal(p_email text, p_principal boolean)
returns void language plpgsql volatile security definer set search_path = public as $$
declare v_email text := lower(btrim(coalesce(p_email, '')));
begin
  if not public.is_principal() then raise exception 'só o administrador principal pode fazer isso'; end if;
  if p_principal and not exists (select 1 from public.admins
                                  where email = v_email and ativado and user_id is not null) then
    raise exception 'a pessoa precisa ativar o acesso antes de virar principal';
  end if;
  if not p_principal and exists (select 1 from public.admins where email = v_email and dono) then
    raise exception 'o dono do sistema não pode deixar de ser principal';
  end if;
  update public.admins set principal = coalesce(p_principal, false) where email = v_email;
end;
$$;

-- Excluir a própria conta (LGPD): só a linha ligada à PRÓPRIA conta (user_id), nunca por e-mail
create or replace function public.excluir_minha_conta()
returns void language plpgsql volatile security definer set search_path = public, auth as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'não autenticado'; end if;
  delete from public.admins where user_id = v_uid;   -- o gatilho protege o dono e o último admin
  delete from auth.users where id = v_uid;
end;
$$;

-- Ligar/desligar "exigir verificação em 2 etapas" para toda a liderança.
-- Só o administrador principal, já verificado com o autenticador (aal2).
create or replace function public.definir_exigir_mfa(p_exigir boolean)
returns void language plpgsql volatile security definer set search_path = public as $$
declare v_antes boolean;
begin
  if not public.is_principal() or coalesce(auth.jwt() ->> 'aal', '') <> 'aal2' then
    raise exception 'só o administrador principal com a verificação em 2 etapas ativa pode fazer isso';
  end if;
  select exigir_mfa into v_antes from public.seguranca_config where id = 1 for update;
  update public.seguranca_config set exigir_mfa = coalesce(p_exigir, false) where id = 1;
  perform public.registrar_auditoria('seguranca_config', 'UPDATE', '1',
    jsonb_build_object('exigir_mfa', v_antes), jsonb_build_object('exigir_mfa', coalesce(p_exigir, false)));
  perform public.registrar_evento_seguranca('exigir_mfa_alterado', lower(auth.jwt() ->> 'email'),
    jsonb_build_object('de', v_antes, 'para', coalesce(p_exigir, false)));
end;
$$;

-- ---------- PERMISSÕES ----------
-- A lista só muda por funções (convite, principal, ativação); o app só lê (principal) e remove (principal).
revoke insert, update on public.admins from anon, authenticated;
revoke all on public.admins from anon;

revoke execute on function public.sessao_lideranca_ok(), public.novo_codigo_convite(),
  public.normaliza_codigo_convite(text), public.admins_normaliza_email(), public.proteger_ultimo_admin()
  from public, anon, authenticated;
-- is_admin/is_principal continuam liberadas para anon (devolvem false) porque aparecem em regras (RLS)
grant execute on function public.is_admin(), public.is_principal() to anon, authenticated;
grant execute on function public.meu_acesso(), public.gerar_convite(text, text),
  public.ativar_acesso(text), public.equipe_lista(), public.definir_principal(text, boolean),
  public.excluir_minha_conta(), public.definir_exigir_mfa(boolean) to authenticated;
revoke execute on function public.meu_acesso(), public.gerar_convite(text, text),
  public.ativar_acesso(text), public.equipe_lista(), public.definir_principal(text, boolean),
  public.excluir_minha_conta(), public.definir_exigir_mfa(boolean) from public, anon;
