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
--  • Cada administrador só mexe nas abas que o principal marcar. Pedidos de oração: só quem for marcado.
--    Quem já era administrador antes das permissões fica com todas as abas, MENOS pedidos de oração.
--  Não muda o acesso do administrador principal.
-- =====================================================================
begin;

alter table public.admins add column if not exists usuario      text;
alter table public.admins add column if not exists trocar_senha boolean not null default false;
alter table public.admins add column if not exists senha_expira timestamptz;
-- Desligado por um tempo: não entra até esta data ('infinity' = até o principal religar)
alter table public.admins add column if not exists desligado_ate timestamptz;
-- Abas liberadas: agenda, horarios, pix, ministerios, fotos, aniversarios, igreja, pedidos (o principal pode todas)
do $$
begin
  if not exists (select 1 from information_schema.columns
                 where table_schema = 'public' and table_name = 'admins' and column_name = 'permissoes') then
    alter table public.admins add column permissoes text[] not null default '{}';
    update public.admins set permissoes = array['agenda', 'horarios', 'pix', 'ministerios', 'igreja'];
  end if;
end $$;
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

-- A pessoa logada pode mexer nesta aba?
create or replace function public.pode(p_area text)
returns boolean language sql stable security definer set search_path = public as $$
  select public.is_admin() and exists (
    select 1 from public.admins
    where lower(email) = lower(coalesce(auth.jwt() ->> 'email', ''))
      and (principal or p_area = any (permissoes)));
$$;

-- Abas de quem está logado (o site esconde as outras)
create or replace function public.minhas_permissoes()
returns text[] language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(a), '{}') from unnest(
    array['agenda', 'horarios', 'pix', 'ministerios', 'fotos', 'aniversarios', 'igreja', 'pedidos']) a where public.pode(a);
$$;

create or replace function public.conferir_permissoes(p_permissoes text[])
returns text[] language plpgsql immutable set search_path = public as $$
begin
  if not coalesce(p_permissoes, '{}') <@ array['agenda', 'horarios', 'pix', 'ministerios', 'fotos', 'aniversarios', 'igreja', 'pedidos']
     or array_position(p_permissoes, null) is not null then
    raise exception 'permissão desconhecida';
  end if;
  return coalesce(p_permissoes, '{}');
end;
$$;

-- Regras por aba: quem não tem a permissão não lê nem grava, mesmo por fora do site
drop policy if exists "lideranca altera" on public.eventos;
create policy "lideranca altera" on public.eventos for all to authenticated
  using ((select public.pode('agenda'))) with check ((select public.pode('agenda')));
drop policy if exists "lideranca altera" on public.categorias;
create policy "lideranca altera" on public.categorias for all to authenticated
  using ((select public.pode('agenda'))) with check ((select public.pode('agenda')));
drop policy if exists "lideranca gerencia recorrencias" on public.programacoes_recorrentes;
create policy "lideranca gerencia recorrencias" on public.programacoes_recorrentes for all to authenticated
  using ((select public.pode('agenda'))) with check ((select public.pode('agenda')));
drop policy if exists "lideranca ve excecoes" on public.recorrencia_excecoes;
create policy "lideranca ve excecoes" on public.recorrencia_excecoes for select to authenticated
  using ((select public.pode('agenda')));
drop policy if exists "lideranca altera" on public.horarios;
create policy "lideranca altera" on public.horarios for all to authenticated
  using ((select public.pode('horarios'))) with check ((select public.pode('horarios')));
drop policy if exists "lideranca altera" on public.ministerios;
create policy "lideranca altera" on public.ministerios for all to authenticated
  using ((select public.pode('ministerios'))) with check ((select public.pode('ministerios')));
drop policy if exists "lideranca gerencia pedidos" on public.pedidos_oracao;
create policy "lideranca gerencia pedidos" on public.pedidos_oracao for all to authenticated
  using ((select public.pode('pedidos'))) with check ((select public.pode('pedidos')));

-- Configurações: PIX, dados da igreja e mural ficam na mesma linha; o gatilho confere cada parte
drop policy if exists "lideranca altera" on public.configuracoes;
create policy "lideranca altera" on public.configuracoes for update to authenticated
  using ((select public.pode('pix') or public.pode('igreja') or public.pode('pedidos')))
  with check ((select public.pode('pix') or public.pode('igreja') or public.pode('pedidos')));
create or replace function public.conferir_configuracoes()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  c record;
  v_area text;
begin
  if auth.uid() is null then return new; end if;  -- SQL Editor
  for c in select n.key from jsonb_each(to_jsonb(new)) n
            where n.value is distinct from to_jsonb(old) -> n.key loop
    v_area := case when c.key like 'pix\_%' then 'pix'
                   when c.key = 'mural_aprovacao' then 'pedidos'
                   else 'igreja' end;
    if not public.pode(v_area) then raise exception 'sem permissão para alterar esta parte'; end if;
  end loop;
  return new;
end;
$$;
drop trigger if exists conferir_configuracoes on public.configuracoes;
create trigger conferir_configuracoes before update on public.configuracoes
  for each row execute function public.conferir_configuracoes();

-- Imagem do QR Code do PIX
do $$
begin
  if exists (select 1 from information_schema.schemata where schema_name = 'storage') then
    drop policy if exists "lideranca envia arquivos" on storage.objects;
    create policy "lideranca envia arquivos" on storage.objects for insert to authenticated
      with check (bucket_id = 'publico' and public.pode('pix'));
    drop policy if exists "lideranca altera arquivos" on storage.objects;
    create policy "lideranca altera arquivos" on storage.objects for update to authenticated
      using (bucket_id = 'publico' and public.pode('pix')) with check (bucket_id = 'publico' and public.pode('pix'));
    drop policy if exists "lideranca apaga arquivos" on storage.objects;
    create policy "lideranca apaga arquivos" on storage.objects for delete to authenticated
      using (bucket_id = 'publico' and public.pode('pix'));
  end if;
end $$;

create or replace function public.limpar_pedidos_antigos()
returns int language plpgsql volatile security definer set search_path = public as $$
declare n int;
begin
  if not public.pode('pedidos') then raise exception 'sem permissão'; end if;
  delete from public.pedidos_oracao
   where status <> 'aberto' and coalesce(atendido_em, criado_em) < now() - interval '12 months';
  get diagnostics n = row_count;
  return n;
end;
$$;

create or replace function public.gerar_eventos_recorrentes(p_dias int default 120)
returns int language plpgsql volatile security definer set search_path = public as $$
begin
  if not public.pode('agenda') then raise exception 'sem permissão'; end if;
  return public._gerar_recorrencias(least(greatest(p_dias, 1), 400), null);
end;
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
drop function if exists public.criar_usuario(text, text, boolean, text);  -- versão sem permissões
create or replace function public.criar_usuario(
  p_nome text, p_senha text default '12345678', p_trocar boolean default true, p_minha_senha text default null,
  p_permissoes text[] default '{}')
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

  insert into public.admins (email, nome, usuario, ativado, principal, trocar_senha, senha_expira, permissoes)
  values (v_email, v_nome, v_usuario, true, false, p_trocar is true,
          case when p_trocar then now() + interval '48 hours' end, public.conferir_permissoes(p_permissoes));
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

-- Muda as abas em que a pessoa pode mexer (vale na hora)
create or replace function public.mudar_permissoes(p_login text, p_permissoes text[], p_minha_senha text default null)
returns void language plpgsql volatile security definer set search_path = public as $$
begin
  perform public.exigir_principal(p_minha_senha);
  update public.admins set permissoes = public.conferir_permissoes(p_permissoes)
   where not principal and (usuario = p_login or email = p_login);
  if not found then raise exception 'usuário não encontrado'; end if;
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
               desligado_ate timestamptz, permissoes text[])
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_principal() then
    raise exception 'só o administrador principal vê a lista de acesso';
  end if;
  return query
    select a.email, a.nome, a.ativado,
           exists (select 1 from auth.users u where lower(u.email) = lower(a.email)),
           a.convite_expira, a.principal, a.usuario, a.trocar_senha, a.senha_expira,
           a.desligado_ate, a.permissoes
    from public.admins a
    order by a.principal desc, a.criado_em;
end;
$$;

-- Visitante sem login não chama nada disto
do $$
declare f text;
begin
  foreach f in array array['criar_usuario(text, text, boolean, text, text[])', 'mudar_permissoes(text, text[], text)',
                           'pode(text)', 'minhas_permissoes()',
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
