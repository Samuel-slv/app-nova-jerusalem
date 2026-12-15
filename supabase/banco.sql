-- =====================================================================
--  BANCO DE DADOS — AD3 CIADSETA · Congregação Nova Jerusalém
--  Como usar: Supabase > SQL Editor > New query > cole TUDO > Run
--  ANTES de rodar, troque o e-mail da última linha pelo e-mail do pastor/responsável.
--  Pode rodar de novo sem problema (não apaga dados).
-- =====================================================================

-- ---------- LISTA DE ACESSO DA LIDERANÇA ----------
create table if not exists public.admins (
  email      text primary key,
  nome       text,
  criado_em  timestamptz not null default now()
);

-- Quem está logado está na lista de acesso?
create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.admins
    where lower(email) = lower(coalesce(auth.jwt() ->> 'email', ''))
  );
$$;

-- Usado no "Primeiro acesso": o e-mail foi liberado pelo pastor?
create or replace function public.email_autorizado(p_email text)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.admins where lower(email) = lower(trim(p_email)));
$$;

-- Lista de acesso com a informação se a pessoa já criou a senha (só liderança vê)
create or replace function public.equipe_lista()
returns table (email text, nome text, tem_conta boolean)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then
    raise exception 'sem permissão';
  end if;
  return query
    select a.email, a.nome,
           exists (select 1 from auth.users u where lower(u.email) = lower(a.email))
    from public.admins a
    order by a.criado_em;
end;
$$;

-- ---------- DADOS DA IGREJA (endereço, contatos, PIX) ----------
create table if not exists public.configuracoes (
  id int primary key default 1 check (id = 1),
  sobre text, endereco text, maps_url text,
  whatsapp text, telefone text, email text,
  instagram text, youtube text, facebook text,
  pix_tipo text default 'aleatoria', pix_chave text, pix_favorecido text, pix_cidade text, pix_banco text
);
insert into public.configuracoes (id) values (1) on conflict do nothing;

-- ---------- AGENDA DO CAMPO ----------
create table if not exists public.categorias (
  id    bigint generated always as identity primary key,
  nome  text not null,
  cor   text not null default '#64748B',
  ordem int  not null default 0
);

create table if not exists public.eventos (
  id           bigint generated always as identity primary key,
  titulo       text not null,
  categoria_id bigint references public.categorias(id) on delete set null,
  data         date not null,
  hora_inicio  text,
  hora_fim     text,
  local        text,
  descricao    text,
  criado_em    timestamptz not null default now()
);
create index if not exists eventos_data_idx on public.eventos (data);

-- ---------- HORÁRIO DOS CULTOS (semana) ----------
create table if not exists public.horarios (
  id         bigint generated always as identity primary key,
  dia_semana int  not null check (dia_semana between 0 and 6), -- 0 = domingo
  titulo     text not null,
  hora       text not null,
  descricao  text
);

-- ---------- MINISTÉRIOS ----------
create table if not exists public.ministerios (
  id        bigint generated always as identity primary key,
  nome      text not null,
  lider     text,
  contato   text,
  reunioes  text,
  descricao text
);

-- ---------- PEDIDOS DE ORAÇÃO ----------
create table if not exists public.pedidos_oracao (
  id           bigint generated always as identity primary key,
  nome         text check (char_length(nome) <= 120),
  telefone     text check (char_length(telefone) <= 40),
  motivo       text check (char_length(motivo) <= 60),
  por_quem     text check (char_length(por_quem) <= 200),
  pedido       text not null check (char_length(pedido) between 3 and 2000),
  publico      boolean not null default false,
  urgente      boolean not null default false,
  status       text not null default 'aberto' check (status in ('aberto', 'atendido')),
  atendido_por text,
  atendido_em  timestamptz,
  observacao   text,
  orando       int not null default 0,
  criado_em    timestamptz not null default now()
);
create index if not exists pedidos_criado_idx on public.pedidos_oracao (criado_em desc);

-- Mural: só pedidos PÚBLICOS, só o primeiro nome e SEM telefone
create or replace function public.pedidos_publicos()
returns table (id bigint, nome text, motivo text, por_quem text, pedido text,
               publico boolean, status text, orando int, criado_em timestamptz)
language sql stable security definer set search_path = public as $$
  select p.id, split_part(coalesce(nullif(trim(p.nome), ''), 'Anônimo'), ' ', 1),
         p.motivo, p.por_quem, p.pedido, true, p.status, p.orando, p.criado_em
  from public.pedidos_oracao p
  where p.publico and p.criado_em > now() - interval '120 days'
  order by (p.status = 'atendido'), p.criado_em desc
  limit 200;
$$;

-- Botão "Orei por isso"
create or replace function public.orar_por(p_id bigint)
returns int language sql volatile security definer set search_path = public as $$
  update public.pedidos_oracao set orando = orando + 1
  where id = p_id and publico
  returning orando;
$$;

-- =====================================================================
--  SEGURANÇA (Row Level Security)
--  Todos podem LER agenda, horários, ministérios e dados da igreja.
--  Só a lista de acesso pode ALTERAR.
--  Pedidos: qualquer um ENVIA; só a liderança LÊ (o mural usa a função acima).
-- =====================================================================
alter table public.admins          enable row level security;
alter table public.configuracoes   enable row level security;
alter table public.categorias      enable row level security;
alter table public.eventos         enable row level security;
alter table public.horarios        enable row level security;
alter table public.ministerios     enable row level security;
alter table public.pedidos_oracao  enable row level security;

do $$
declare t text;
begin
  foreach t in array array['configuracoes', 'categorias', 'eventos', 'horarios', 'ministerios'] loop
    execute format('drop policy if exists "todos leem" on public.%I', t);
    execute format('create policy "todos leem" on public.%I for select using (true)', t);
    execute format('drop policy if exists "lideranca altera" on public.%I', t);
    execute format('create policy "lideranca altera" on public.%I for all to authenticated
                    using (public.is_admin()) with check (public.is_admin())', t);
  end loop;
end $$;

drop policy if exists "lideranca gerencia lista" on public.admins;
create policy "lideranca gerencia lista" on public.admins for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

drop policy if exists "qualquer um envia" on public.pedidos_oracao;
create policy "qualquer um envia" on public.pedidos_oracao for insert to anon, authenticated
  with check (status = 'aberto' and orando = 0 and atendido_por is null and atendido_em is null);

drop policy if exists "lideranca gerencia pedidos" on public.pedidos_oracao;
create policy "lideranca gerencia pedidos" on public.pedidos_oracao for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- Permissões de acesso pela internet (a segurança de verdade é feita pelas regras acima)
grant usage on schema public to anon, authenticated;
grant select on public.configuracoes, public.categorias, public.eventos, public.horarios, public.ministerios
  to anon, authenticated;
grant insert, update, delete on public.configuracoes, public.categorias, public.eventos, public.horarios,
  public.ministerios, public.admins to authenticated;
grant select on public.admins to authenticated;
grant insert on public.pedidos_oracao to anon, authenticated;
grant select, update, delete on public.pedidos_oracao to authenticated;
grant execute on function public.is_admin(), public.email_autorizado(text), public.pedidos_publicos(),
  public.orar_por(bigint) to anon, authenticated;
grant execute on function public.equipe_lista() to authenticated;

-- =====================================================================
--  DADOS INICIAIS (só entram se as tabelas estiverem vazias)
-- =====================================================================
insert into public.categorias (nome, cor, ordem)
select * from (values
  ('Culto Geral',               '#1E40AF', 1),
  ('Santa Ceia Geral',          '#B91C1C', 2),
  ('Culto Geral de Senhoras',   '#DB2777', 3),
  ('Culto Geral dos Senhores',  '#15803D', 4),
  ('Culto Geral de Jovens',     '#EA580C', 5),
  ('Quartenal',                 '#7C3AED', 6),
  ('Crianças',                  '#CA8A04', 7),
  ('Outros eventos',            '#64748B', 8)
) v(nome, cor, ordem)
where not exists (select 1 from public.categorias);

insert into public.horarios (dia_semana, titulo, hora, descricao)
select * from (values
  (0, 'Escola Bíblica Dominical', '09:00', null),
  (0, 'Culto da Família',         '18:00', null),
  (3, 'Culto de Doutrina',        '19:30', null),
  (5, 'Culto de Oração',          '19:30', null)
) v(dia_semana, titulo, hora, descricao)
where not exists (select 1 from public.horarios);

insert into public.ministerios (nome, descricao)
select * from (values
  ('Louvor',             'Ministério de música e louvor.'),
  ('Círculo de Oração',  'Irmãs que se reúnem para orar pela igreja.'),
  ('Jovens',             'Mocidade da congregação.'),
  ('Crianças',           'Ministério infantil e escola bíblica das crianças.'),
  ('Senhores',           'Ministério dos varões.')
) v(nome, descricao)
where not exists (select 1 from public.ministerios);

-- =====================================================================
--  PRIMEIRO ACESSO À LIDERANÇA
--  >>> TROQUE pelo e-mail de quem vai administrar o app <<<
--  Depois, no app: cadeado no topo > "Primeiro acesso" > crie a senha.
-- =====================================================================
insert into public.admins (email, nome) values ('SEU-EMAIL-AQUI@gmail.com', 'Pastor')
on conflict (email) do nothing;
