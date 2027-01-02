-- =====================================================================
--  007 · FOTOS, ANIVERSARIANTES, GRUPOS E LOCALIZAÇÃO
--  Rode uma vez: Supabase > SQL Editor > cole tudo > Run. Pode rodar de novo sem problema.
--  • Fotos públicas da igreja e de cada grupo (só quem tem a aba "Fotos" envia ou apaga).
--  • Aniversariantes: nome, dia e mês, com foto se quiser. Nunca o ano.
--  • Se não houver nenhum ministério, cadastra Crianças, Adolescentes, Jovens, Obreiros e Banda.
--  • Se o endereço estiver vazio, coloca o do Google Maps.
-- =====================================================================
begin;
create table if not exists public.fotos (
  id            bigint generated always as identity primary key,
  ministerio_id bigint references public.ministerios (id) on delete set null,
  caminho       text not null unique check (caminho ~ '^fotos/[0-9a-z_-]{1,60}\.(jpg|png|webp)$'),
  legenda       text check (char_length(legenda) <= 120),
  autorizado    boolean not null check (autorizado),
  criado_em     timestamptz not null default now()
);
create index if not exists fotos_ministerio_idx on public.fotos (ministerio_id);

create table if not exists public.aniversariantes (
  id         bigint generated always as identity primary key,
  nome       text not null check (char_length(btrim(nome)) between 2 and 80),
  dia        smallint not null,
  mes        smallint not null check (mes between 1 and 12),
  caminho    text check (caminho ~ '^aniversarios/[0-9a-z_-]{1,60}\.(jpg|png|webp)$'),
  autorizado boolean not null check (autorizado),
  criado_em  timestamptz not null default now(),
  constraint aniversario_dia_certo check (
    dia between 1 and case when mes = 2 then 29 when mes in (4, 6, 9, 11) then 30 else 31 end)
);

-- Abas novas: fotos e aniversarios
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

-- Todos veem; só quem tem a aba envia, muda ou apaga
alter table public.fotos enable row level security;
alter table public.aniversariantes enable row level security;
drop policy if exists "todos veem" on public.fotos;
create policy "todos veem" on public.fotos for select using (true);
drop policy if exists "lideranca altera" on public.fotos;
create policy "lideranca altera" on public.fotos for all to authenticated
  using ((select public.pode('fotos'))) with check ((select public.pode('fotos')));
drop policy if exists "todos veem" on public.aniversariantes;
create policy "todos veem" on public.aniversariantes for select using (true);
drop policy if exists "lideranca altera" on public.aniversariantes;
create policy "lideranca altera" on public.aniversariantes for all to authenticated
  using ((select public.pode('aniversarios'))) with check ((select public.pode('aniversarios')));
revoke all on public.fotos, public.aniversariantes from public, anon, authenticated;
grant select on public.fotos, public.aniversariantes to anon, authenticated;
grant insert, update, delete on public.fotos, public.aniversariantes to authenticated;

-- Arquivos: cada aba só mexe na pasta dela
create or replace function public.pode_arquivo(p_caminho text)
returns boolean language sql stable security definer set search_path = public as $$
  select case split_part(p_caminho, '/', 1)
           when 'fotos' then public.pode('fotos')
           when 'aniversarios' then public.pode('aniversarios')
           when 'pix' then public.pode('pix')
           else false end;
$$;
revoke all on function public.pode_arquivo(text) from public, anon;
grant execute on function public.pode_arquivo(text) to authenticated;
do $$
begin
  if exists (select 1 from information_schema.schemata where schema_name = 'storage') then
    drop policy if exists "lideranca envia arquivos" on storage.objects;
    create policy "lideranca envia arquivos" on storage.objects for insert to authenticated
      with check (bucket_id = 'publico' and public.pode_arquivo(name));
    drop policy if exists "lideranca altera arquivos" on storage.objects;
    create policy "lideranca altera arquivos" on storage.objects for update to authenticated
      using (bucket_id = 'publico' and public.pode_arquivo(name))
      with check (bucket_id = 'publico' and public.pode_arquivo(name));
    drop policy if exists "lideranca apaga arquivos" on storage.objects;
    create policy "lideranca apaga arquivos" on storage.objects for delete to authenticated
      using (bucket_id = 'publico' and public.pode_arquivo(name));
  end if;
end $$;

insert into public.ministerios (nome)
select n from unnest(array['Crianças', 'Adolescentes', 'Jovens', 'Obreiros', 'Banda']) with ordinality u(n, o)
 where not exists (select 1 from public.ministerios) order by o;
update public.configuracoes set endereco = 'Jardim Aureny III (Taquaralto), Palmas - TO, 77062-078'
 where id = 1 and coalesce(btrim(endereco), '') = '';
notify pgrst, 'reload schema';
commit;
select 'Pronto! Fotos e aniversariantes instalado.' as resultado;
