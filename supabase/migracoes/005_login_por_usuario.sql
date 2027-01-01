-- =====================================================================
--  005 · LOGIN POR NOME DE USUÁRIO — Congregação Nova Jerusalém
--  Como usar: Supabase > SQL Editor > New query > cole TUDO > Run (pode rodar de novo sem problema).
--
--  • Só o administrador principal entra com e-mail. Os outros entram com o nome de usuário.
--  • Só o principal cria, remove e troca a senha dos outros, e sempre confirmando a senha dele.
--  • O dono (principal que entra com e-mail) pode dar esse mesmo nível a alguém e tirar depois.
--    Quem recebe o nível gerencia os administradores comuns, mas não mexe no dono nem nos níveis.
--  • Com "Trocar a senha no próximo login", a senha inicial (12345678) vale 48 horas e NÃO abre o
--    painel: o banco só libera o acesso depois que a pessoa cria a senha dela.
--  Não muda o seu acesso, nem o de quem já entra hoje.
-- =====================================================================
begin;

alter table public.admins add column if not exists usuario      text;
alter table public.admins add column if not exists trocar_senha boolean not null default false;
alter table public.admins add column if not exists senha_expira timestamptz;
-- Desligado por um tempo: não entra até esta data ('infinity' = até o principal religar)
alter table public.admins add column if not exists desligado_ate timestamptz;
create unique index if not exists admins_usuario_idx on public.admins (usuario) where usuario is not null;

-- "Carol  Cruz" -> "carol.cruz" (igual a Auth.normalizarUsuario no app)
create or replace function public.normalizar_usuario(p text)
returns text language sql immutable set search_path = public as $$
  select trim(both '.' from regexp_replace(
    translate(lower(coalesce(p, '')), 'áàâãäéèêëíìîïóòôõöúùûüçñ', 'aaaaaeeeeiiiiooooouuuucn'),
    '[^a-z0-9]+', '.', 'g'));
$$;

-- Quem entra por usuário só vale com a sessão ainda aberta NESTA conta: se a senha foi trocada, ou a
-- conta foi refeita, o acesso antigo para na hora (sem esperar 1 hora pelo vencimento do token).
create or replace function public.sessao_valida(p_email text)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from auth.users u join auth.sessions s on s.user_id = u.id
    where u.id = auth.uid() and s.id::text = auth.jwt() ->> 'session_id' and lower(u.email) = lower(p_email));
$$;

-- Quem está com a senha inicial ainda NÃO é administrador para o banco
create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.admins
    where lower(email) = lower(coalesce(auth.jwt() ->> 'email', ''))
      and ativado and not trocar_senha and coalesce(desligado_ate, '-infinity') <= now()
      and (usuario is null or public.sessao_valida(email))
  );
$$;

create or replace function public.is_principal()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.admins
    where lower(email) = lower(coalesce(auth.jwt() ->> 'email', ''))
      and ativado and principal and not trocar_senha and coalesce(desligado_ate, '-infinity') <= now()
      and (usuario is null or public.sessao_valida(email))
  );
$$;

-- Senha que não pode ser definitiva (curta, 12345678, 11111111, o próprio nome...)
create or replace function public.senha_fraca(p_senha text, p_usuario text)
returns boolean language sql immutable set search_path = public as $$
  select length(coalesce(p_senha, '')) < 8 or octet_length(p_senha) > 72
      or p_senha ~ '^(.)\1*$'
      or position(p_senha in '01234567890123456789') > 0
      or position(p_senha in '98765432109876543210') > 0
      or public.normalizar_usuario(p_senha) = p_usuario;
$$;

-- Só passa o administrador principal, com a senha dele (a mesma de entrar no painel),
-- ou o dono do projeto pelo SQL Editor do Supabase.
create or replace function public.exigir_principal(p_minha_senha text)
returns void language plpgsql volatile security definer set search_path = public, extensions as $$
begin
  if session_user in ('postgres', 'supabase_admin') then return; end if;
  if not public.is_principal() then
    raise exception 'só o administrador principal pode fazer isso';
  end if;
  if not exists (select 1 from auth.users where id = auth.uid()
                   and encrypted_password = crypt(coalesce(p_minha_senha, ''), encrypted_password)) then
    perform pg_sleep(1);
    raise exception 'senha do administrador incorreta';
  end if;
end;
$$;

-- Dono: o administrador principal que entra com e-mail (ou o SQL Editor)
create or replace function public.eh_dono()
returns boolean language sql stable security definer set search_path = public as $$
  select session_user in ('postgres', 'supabase_admin') or (public.is_principal() and exists (
    select 1 from public.admins
    where usuario is null and lower(email) = lower(coalesce(auth.jwt() ->> 'email', ''))));
$$;

-- Dá (ou tira) o nível de administrador principal. Só o dono, com a senha dele.
create or replace function public.mudar_nivel(p_usuario text, p_principal boolean, p_minha_senha text default null)
returns void language plpgsql volatile security definer set search_path = public as $$
declare r public.admins%rowtype;
begin
  perform public.exigir_principal(p_minha_senha);
  if not public.eh_dono() then raise exception 'só o dono muda o nível'; end if;
  select * into r from public.admins where usuario = p_usuario for update;
  if not found then raise exception 'usuário não encontrado'; end if;
  if p_principal is true and (r.trocar_senha or not r.ativado) then
    raise exception 'a pessoa precisa criar a senha dela antes';
  end if;
  update public.admins set principal = p_principal is true where usuario = p_usuario;
end;
$$;

-- Abre a tela "Novos administradores"
create or replace function public.conferir_principal(p_minha_senha text)
returns boolean language plpgsql volatile security definer set search_path = public as $$
begin
  perform public.exigir_principal(p_minha_senha);
  return true;
end;
$$;

-- Cria o administrador. Devolve o nome de usuário (ex.: carol.cruz).
-- Pelo SQL Editor também funciona:  select criar_usuario('Carol Cruz');
create or replace function public.criar_usuario(
  p_nome text, p_senha text default '12345678', p_trocar boolean default true, p_minha_senha text default null)
returns text language plpgsql volatile security definer set search_path = public, extensions as $$
declare
  v_nome    text := regexp_replace(trim(coalesce(p_nome, '')), '\s+', ' ', 'g');
  v_usuario text := public.normalizar_usuario(p_nome);
  v_email   text := v_usuario || '@usuario.novajerusalem.invalid';  -- interno: nunca recebe e-mail
  v_id      uuid := gen_random_uuid();
begin
  perform public.exigir_principal(p_minha_senha);
  if length(v_usuario) < 3 or length(v_usuario) > 60 then raise exception 'nome inválido'; end if;
  if length(coalesce(p_senha, '')) < 8 or octet_length(p_senha) > 72 then raise exception 'senha curta'; end if;
  if p_trocar is not true and public.senha_fraca(p_senha, v_usuario) then raise exception 'senha fraca'; end if;
  if exists (select 1 from public.admins where usuario = v_usuario) then
    raise exception 'este usuário já existe';
  end if;
  -- sobra de conta sem acesso com o mesmo endereço interno
  delete from auth.users where lower(email) = v_email;

  insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
      raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
      confirmation_token, recovery_token, email_change_token_new, email_change)
  values ('00000000-0000-0000-0000-000000000000', v_id, 'authenticated', 'authenticated', v_email,
      crypt(p_senha, gen_salt('bf', 10)), now(),
      '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb, now(), now(), '', '', '', '');
  insert into auth.identities (id, user_id, provider_id, provider, identity_data, created_at, updated_at)
  values (gen_random_uuid(), v_id, v_id::text, 'email',
      jsonb_build_object('sub', v_id::text, 'email', v_email, 'email_verified', true), now(), now());

  insert into public.admins (email, nome, usuario, ativado, principal, trocar_senha, senha_expira)
  values (v_email, v_nome, v_usuario, true, false, p_trocar is true,
          case when p_trocar then now() + interval '48 hours' end);
  return v_usuario;
end;
$$;

-- Esqueceu a senha (ou o prazo venceu): o principal define outra; a pessoa sai de todos os aparelhos
create or replace function public.trocar_senha_usuario(
  p_usuario text, p_senha text default '12345678', p_trocar boolean default true, p_minha_senha text default null)
returns void language plpgsql volatile security definer set search_path = public, extensions as $$
declare
  v_usuario text := public.normalizar_usuario(p_usuario);
  v_email text;
begin
  perform public.exigir_principal(p_minha_senha);
  if length(coalesce(p_senha, '')) < 8 or octet_length(p_senha) > 72 then raise exception 'senha curta'; end if;
  if p_trocar is not true and public.senha_fraca(p_senha, v_usuario) then raise exception 'senha fraca'; end if;
  if exists (select 1 from public.admins where usuario = v_usuario and principal) and not public.eh_dono() then
    raise exception 'só o dono mexe em outro principal';
  end if;
  update public.admins set trocar_senha = p_trocar is true,
         senha_expira = case when p_trocar then now() + interval '48 hours' end
   where usuario = v_usuario returning email into v_email;
  if v_email is null then raise exception 'usuário não encontrado'; end if;
  delete from auth.sessions where user_id in (select id from auth.users where lower(email) = v_email);
  update auth.users set encrypted_password = crypt(p_senha, gen_salt('bf', 10)), updated_at = now()
   where lower(email) = v_email;
  if not found then raise exception 'a conta deste usuário não existe mais; remova e crie de novo'; end if;
end;
$$;

-- Remove o acesso (pelo usuário ou, nos convites antigos, pelo e-mail). O dono nunca é removido;
-- quem recebeu o nível de principal, só o dono remove.
create or replace function public.remover_administrador(p_login text, p_minha_senha text default null)
returns void language plpgsql volatile security definer set search_path = public as $$
declare r public.admins%rowtype;
begin
  perform public.exigir_principal(p_minha_senha);
  delete from public.admins
   where (not principal or (usuario is not null and public.eh_dono()))
     and (usuario = p_login or email = p_login) returning * into r;
  if not found then raise exception 'usuário não encontrado'; end if;
  delete from auth.users where lower(email) = lower(r.email);
end;
$$;

-- Desliga por alguns dias, sem excluir (p_dias nulo = até religar; 0 = religa agora). No fim do prazo,
-- a pessoa volta a entrar sozinha, com a mesma senha.
create or replace function public.desligar_administrador(p_login text, p_dias int, p_minha_senha text default null)
returns void language plpgsql volatile security definer set search_path = public as $$
declare r public.admins%rowtype;
begin
  perform public.exigir_principal(p_minha_senha);
  if p_dias < 0 or p_dias > 3650 then raise exception 'prazo inválido'; end if;
  update public.admins
     set desligado_ate = case when p_dias is null then 'infinity'::timestamptz
                              when p_dias = 0 then null
                              else now() + make_interval(days => p_dias) end
   where (not principal or (usuario is not null and public.eh_dono()))
     and (usuario = p_login or email = p_login) returning * into r;
  if not found then raise exception 'usuário não encontrado'; end if;
  if r.desligado_ate is not null then
    delete from auth.sessions where user_id in (select id from auth.users where lower(email) = lower(r.email));
  end if;
end;
$$;

-- Ninguém mexe na lista por fora destas funções: a leitura continua só do principal,
-- e os convites por e-mail e a troca de principal pelo site ficam desligados.
drop policy if exists "principal gerencia lista" on public.admins;
drop policy if exists "principal le lista" on public.admins;
create policy "principal le lista" on public.admins for select to authenticated using (public.is_principal());
do $$
begin
  if to_regprocedure('public.gerar_convite(text, text)') is not null then
    revoke all on function public.gerar_convite(text, text) from public, anon, authenticated;
  end if;
  if to_regprocedure('public.ativar_acesso(text)') is not null then
    revoke all on function public.ativar_acesso(text) from public, anon, authenticated;
  end if;
  -- quem exclui contas é o principal, na tela de administradores
  if to_regprocedure('public.excluir_minha_conta()') is not null then
    revoke all on function public.excluir_minha_conta() from public, anon, authenticated;
  end if;
  if to_regprocedure('public.definir_principal(text, boolean)') is not null then
    revoke all on function public.definir_principal(text, boolean) from public, anon, authenticated;
  end if;
end $$;

-- Situação de quem acabou de entrar: ok | desligado | trocar_senha | senha_vencida | sem_acesso
create or replace function public.minha_situacao()
returns text language sql stable security definer set search_path = public as $$
  select coalesce((
    select case when not ativado then 'sem_acesso'
                when desligado_ate > now() then 'desligado'
                when not trocar_senha then 'ok'
                when senha_expira > now() then 'trocar_senha'
                else 'senha_vencida' end
      from public.admins where lower(email) = lower(coalesce(auth.jwt() ->> 'email', ''))
       and (usuario is null or public.sessao_valida(email))), 'sem_acesso');
$$;

-- Primeiro login: a pessoa cria a senha dela e só então o painel é liberado.
-- Devolve: ok | fraca | senha_vencida | sem_acesso
create or replace function public.criar_minha_senha(p_senha text)
returns text language plpgsql volatile security definer set search_path = public, extensions as $$
declare
  v_email text := lower(coalesce(auth.jwt() ->> 'email', ''));
  r public.admins%rowtype;
begin
  select * into r from public.admins where email = v_email and ativado for update;
  if not found or not r.trocar_senha or not public.sessao_valida(v_email) then return 'sem_acesso'; end if;
  if r.desligado_ate > now() then return 'sem_acesso'; end if;
  if r.senha_expira is null or r.senha_expira < now() then return 'senha_vencida'; end if;
  -- não aceita senha fácil nem a mesma senha que já estava valendo
  if public.senha_fraca(p_senha, r.usuario) or exists (
       select 1 from auth.users where id = auth.uid() and encrypted_password = crypt(p_senha, encrypted_password)) then
    return 'fraca';
  end if;
  -- quem mais tiver entrado com a senha inicial é desconectado
  delete from auth.sessions where user_id = auth.uid() and id::text <> coalesce(auth.jwt() ->> 'session_id', '');
  update auth.users set encrypted_password = crypt(p_senha, gen_salt('bf', 10)), updated_at = now()
   where id = auth.uid();
  if not found then raise exception 'conta não encontrada'; end if;
  update public.admins set trocar_senha = false, senha_expira = null where email = v_email;
  return 'ok';
end;
$$;

-- Lista de acesso (tela da liderança), agora com usuário e situação da senha
drop function if exists public.equipe_lista();
create function public.equipe_lista()
returns table (email text, nome text, ativado boolean, tem_conta boolean, convite_expira timestamptz,
               principal boolean, usuario text, trocar_senha boolean, senha_expira timestamptz,
               desligado_ate timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_principal() then
    raise exception 'só o administrador principal vê a lista de acesso';
  end if;
  return query
    select a.email, a.nome, a.ativado,
           exists (select 1 from auth.users u where lower(u.email) = lower(a.email)),
           a.convite_expira, a.principal, a.usuario, a.trocar_senha, a.senha_expira,
           a.desligado_ate
    from public.admins a
    order by a.principal desc, a.criado_em;
end;
$$;

-- Visitante sem login não chama nada disto
do $$
declare f text;
begin
  foreach f in array array['criar_usuario(text, text, boolean, text)',
                           'trocar_senha_usuario(text, text, boolean, text)',
                           'remover_administrador(text, text)', 'mudar_nivel(text, boolean, text)',
                           'desligar_administrador(text, int, text)',
                           'conferir_principal(text)',
                           'minha_situacao()', 'criar_minha_senha(text)', 'equipe_lista()'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
  revoke all on function public.exigir_principal(text) from public, anon, authenticated;
  revoke all on function public.sessao_valida(text) from public, anon, authenticated;
  revoke all on function public.eh_dono() from public, anon, authenticated;
end $$;

-- E-mail de exemplo do banco.sql, se alguém rodou sem trocar: não pode ficar como administrador
delete from public.admins where lower(email) = 'seu-email-aqui' || '@gmail.com'
   and exists (select 1 from public.admins a where a.principal and a.ativado
                 and lower(a.email) <> 'seu-email-aqui' || '@gmail.com');

notify pgrst, 'reload schema';
commit;

select 'Pronto! Login por usuário instalado.' as resultado,
       (select string_agg(email, ', ') from public.admins where principal and ativado and usuario is null) as administrador_principal;
