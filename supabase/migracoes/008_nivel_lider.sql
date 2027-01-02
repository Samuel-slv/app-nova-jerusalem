-- =====================================================================
--  008 · Nível Líder (para o pastor), renomear e contas do dono fora da lista
--  Rode uma vez no Supabase: SQL Editor > New query > cole tudo > Run.
--
--  • Líder: mexe em tudo, cria e exclui administradores e dá ou tira o nível principal.
--    Não mexe no dono nem em outro líder. Só o dono dá ou tira o nível Líder.
--  • Renomear: muda o nome que aparece na lista. O usuário para entrar continua o mesmo.
--  • As contas do dono (entram com e-mail) continuam valendo, mas não aparecem mais na lista.
--  Ninguém é excluído nem muda de nível ao rodar este arquivo. Pode rodar de novo sem problema.
-- =====================================================================
begin;

do $$
begin
  if to_regprocedure('public.exigir_principal(text)') is null then
    raise exception 'Falta instalar antes o arquivo 005_login_por_usuario.sql';
  end if;
end $$;

alter table public.admins add column if not exists lider boolean not null default false;

-- Quem está logado é Líder?
create or replace function public.eh_lider()
returns boolean language sql stable security definer set search_path = public as $$
  select public.is_principal() and exists (
    select 1 from public.admins
    where lider and lower(email) = lower(coalesce(auth.jwt() ->> 'email', '')));
$$;

-- Quem está logado pode excluir, desligar, trocar a senha ou mudar o nível desta pessoa?
-- Na própria conta, ninguém. Administrador comum: qualquer principal. Principal: o líder e o dono.
-- Líder: só o dono. Conta de dono: ninguém, nem outro dono.
create or replace function public.pode_mexer_em(p_email text)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.admins a
    where a.email = p_email
      and lower(a.email) <> lower(coalesce(auth.jwt() ->> 'email', ''))
      and (not a.principal
           or (a.usuario is not null and (public.eh_dono() or (not a.lider and public.eh_lider())))));
$$;

-- Dá (ou tira) o nível principal: o dono ou um líder, com a própria senha
create or replace function public.mudar_nivel(p_usuario text, p_principal boolean, p_minha_senha text default null)
returns void language plpgsql volatile security definer set search_path = public as $$
declare r public.admins%rowtype;
begin
  perform public.exigir_principal(p_minha_senha);
  if not (public.eh_dono() or public.eh_lider()) then raise exception 'só o dono ou um líder muda o nível'; end if;
  select * into r from public.admins where usuario = p_usuario for update;
  if not found then raise exception 'usuário não encontrado'; end if;
  if not public.pode_mexer_em(r.email) then raise exception 'só o dono mexe em um líder'; end if;
  if p_principal is true and (r.trocar_senha or not r.ativado) then
    raise exception 'a pessoa precisa criar a senha dela antes';
  end if;
  update public.admins set principal = p_principal is true, lider = lider and p_principal is true
   where usuario = p_usuario;
end;
$$;

-- Dá (ou tira) o nível Líder: só o dono. Quem deixa de ser líder vira administrador comum.
create or replace function public.mudar_lider(p_usuario text, p_lider boolean, p_minha_senha text default null)
returns void language plpgsql volatile security definer set search_path = public as $$
declare r public.admins%rowtype;
begin
  perform public.exigir_principal(p_minha_senha);
  if not public.eh_dono() then raise exception 'só o dono muda o nível líder'; end if;
  select * into r from public.admins where usuario = p_usuario for update;
  if not found then raise exception 'usuário não encontrado'; end if;
  if p_lider is true and (r.trocar_senha or not r.ativado) then
    raise exception 'a pessoa precisa criar a senha dela antes';
  end if;
  update public.admins set lider = p_lider is true, principal = p_lider is true where usuario = p_usuario;
end;
$$;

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
  select email into v_email from public.admins where usuario = v_usuario for update;
  if v_email is null then raise exception 'usuário não encontrado'; end if;
  if not public.pode_mexer_em(v_email) then raise exception 'só o dono mexe em outro principal'; end if;
  update public.admins set trocar_senha = p_trocar is true,
         senha_expira = case when p_trocar then now() + interval '48 hours' end
   where usuario = v_usuario;
  delete from auth.sessions where user_id in (select id from auth.users where lower(email) = v_email);
  update auth.users set encrypted_password = crypt(p_senha, gen_salt('bf', 10)), updated_at = now()
   where lower(email) = v_email;
  if not found then raise exception 'a conta deste usuário não existe mais; remova e crie de novo'; end if;
end;
$$;

-- Muda o nome que aparece na lista; o usuário de entrar não muda
create or replace function public.renomear_administrador(p_login text, p_nome text, p_minha_senha text default null)
returns void language plpgsql volatile security definer set search_path = public as $$
declare
  v_nome text := regexp_replace(trim(coalesce(p_nome, '')), '\s+', ' ', 'g');
  v_eu   text := lower(coalesce(auth.jwt() ->> 'email', ''));
begin
  perform public.exigir_principal(p_minha_senha);
  if length(public.normalizar_usuario(v_nome)) < 3 or length(v_nome) > 60 then raise exception 'nome inválido'; end if;
  update public.admins set nome = v_nome
   where (usuario = p_login or email = p_login) and (public.pode_mexer_em(email) or lower(email) = v_eu);
  if not found then raise exception 'usuário não encontrado'; end if;
end;
$$;

-- Remove o acesso. Nunca a própria conta nem a de um dono.
create or replace function public.remover_administrador(p_login text, p_minha_senha text default null)
returns void language plpgsql volatile security definer set search_path = public as $$
declare r public.admins%rowtype;
begin
  perform public.exigir_principal(p_minha_senha);
  select * into r from public.admins where usuario = p_login or email = p_login;
  if not found or not public.pode_mexer_em(r.email) then raise exception 'usuário não encontrado'; end if;
  delete from public.admins where email = r.email;
  delete from auth.users where lower(email) = lower(r.email);
end;
$$;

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
   where public.pode_mexer_em(email)
     and (usuario = p_login or email = p_login) returning * into r;
  if not found then raise exception 'usuário não encontrado'; end if;
  if r.desligado_ate is not null then
    delete from auth.sessions where user_id in (select id from auth.users where lower(email) = lower(r.email));
  end if;
end;
$$;

-- Lista de acesso, agora com o nível Líder e sem as contas do dono
drop function if exists public.equipe_lista();
create function public.equipe_lista()
returns table (email text, nome text, ativado boolean, tem_conta boolean, convite_expira timestamptz,
               principal boolean, usuario text, trocar_senha boolean, senha_expira timestamptz,
               desligado_ate timestamptz, permissoes text[], lider boolean)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_principal() then
    raise exception 'só o administrador principal vê a lista de acesso';
  end if;
  return query
    select a.email, a.nome, a.ativado,
           exists (select 1 from auth.users u where lower(u.email) = lower(a.email)),
           a.convite_expira, a.principal, a.usuario, a.trocar_senha, a.senha_expira,
           a.desligado_ate, a.permissoes, a.lider
    from public.admins a
    where not (a.principal and a.usuario is null)
    order by a.lider desc, a.principal desc, a.criado_em;
end;
$$;

revoke all on function public.renomear_administrador(text, text, text) from public, anon;
grant execute on function public.renomear_administrador(text, text, text) to authenticated;
-- Visitante sem login não chama nada disto; as funções internas ninguém chama pelo site
revoke all on function public.mudar_lider(text, boolean, text) from public, anon;
grant execute on function public.mudar_lider(text, boolean, text) to authenticated;
revoke all on function public.equipe_lista() from public, anon;
grant execute on function public.equipe_lista() to authenticated;
revoke all on function public.eh_lider() from public, anon, authenticated;
revoke all on function public.pode_mexer_em(text) from public, anon, authenticated;

notify pgrst, 'reload schema';
commit;

select 'Pronto! Nível Líder instalado.' as resultado;
