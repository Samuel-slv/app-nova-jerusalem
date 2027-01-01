-- =====================================================================
--  006 · VÁRIOS PIX, CADA UM COM NOME E HORÁRIO
--  Rode uma vez: Supabase > SQL Editor > cole tudo > Run. Pode rodar de novo sem problema.
--  • Um PIX para cada grupo: Geral, Família, Jovens, Crianças, Missões, EBD...
--  • Cada um fica sempre aberto, abre só num dia (das 19h às 21h30) ou abre toda semana.
--  • Fora do horário o banco não entrega a chave para quem visita o site.
-- =====================================================================
begin;
create table if not exists public.pix_chaves (
  id           bigint generated always as identity primary key,
  nome         text not null check (char_length(btrim(nome)) between 2 and 40),
  tipo         text not null check (tipo in ('aleatoria', 'cnpj', 'cpf', 'telefone', 'email')),
  chave        text not null check (char_length(btrim(chave)) between 5 and 77),
  titular      text not null check (char_length(btrim(titular)) between 2 and 80),
  banco        text check (char_length(banco) <= 60),
  cidade       text not null check (char_length(btrim(cidade)) between 2 and 40),
  mensagem     text check (char_length(mensagem) <= 500),
  ativo        boolean not null default true,
  modo         text not null default 'sempre' check (modo in ('sempre', 'data', 'semanal')),
  data         date,
  dias         smallint[] not null default '{}' check (dias <@ array[0, 1, 2, 3, 4, 5, 6]::smallint[]),
  hora_inicio  time,
  hora_fim     time,
  criado_em    timestamptz not null default now(),
  alterado_em  timestamptz not null default now(),
  alterado_por text,
  constraint pix_horario_completo check (
    modo = 'sempre'
    or (hora_inicio is not null and hora_fim is not null and hora_inicio <> hora_fim
        and case when modo = 'data' then data is not null else cardinality(dias) > 0 end))
);

-- Aberto neste momento? (horário de Brasília/Palmas; fim menor que o início = passa da meia-noite)
create or replace function public.pix_aberto_em(p public.pix_chaves, p_agora timestamptz)
returns boolean language sql stable set search_path = public as $$
  select p.ativo and (p.modo = 'sempre' or exists (
    select 1
      from (select p_agora at time zone 'America/Sao_Paulo' as l) t,
           lateral (values (t.l::date), (t.l::date - 1)) d(dia)
     where (case when p.modo = 'data' then d.dia = p.data
                 else extract(dow from d.dia)::smallint = any (p.dias) end)
       and t.l >= d.dia + p.hora_inicio
       and t.l < d.dia + p.hora_fim + case when p.hora_fim < p.hora_inicio then interval '1 day' else interval '0' end));
$$;

-- Coluna calculada para o painel
create or replace function public.aberto_agora(p public.pix_chaves)
returns boolean language sql stable set search_path = public as $$
  select public.pix_aberto_em(p, now());
$$;

-- O que o visitante vê: os abertos com a chave; os que ainda vão abrir, só nome e horário
create or replace function public.pix_publico()
returns table (id bigint, nome text, aberto boolean, tipo text, chave text, titular text, banco text, cidade text,
               mensagem text, modo text, data date, dias smallint[], hora_inicio time, hora_fim time)
language sql stable security definer set search_path = public as $$
  select p.id, p.nome, a.aberto,
         case when a.aberto then p.tipo end, case when a.aberto then p.chave end,
         case when a.aberto then p.titular end, case when a.aberto then p.banco end,
         case when a.aberto then p.cidade end, case when a.aberto then p.mensagem end,
         p.modo, p.data, p.dias, p.hora_inicio, p.hora_fim
    from public.pix_chaves p, lateral (select public.pix_aberto_em(p, now()) as aberto) a
   where p.ativo
     and (a.aberto or p.modo = 'semanal'
          or (p.modo = 'data' and p.data + p.hora_inicio > now() at time zone 'America/Sao_Paulo'))
   order by a.aberto desc, p.id;
$$;

-- Guarda quem mudou por último (aparece no painel)
create or replace function public.pix_quem_mudou()
returns trigger language plpgsql set search_path = public as $$
begin
  new.alterado_em := now();
  new.alterado_por := coalesce(split_part(auth.jwt() ->> 'email', '@', 1), 'Supabase');
  return new;
end;
$$;
drop trigger if exists pix_quem_mudou on public.pix_chaves;
create trigger pix_quem_mudou before insert or update on public.pix_chaves
  for each row execute function public.pix_quem_mudou();

-- Só quem tem a aba "Ofertas (PIX)" lê a tabela e mexe nela
alter table public.pix_chaves enable row level security;
drop policy if exists "pix so com permissao" on public.pix_chaves;
create policy "pix so com permissao" on public.pix_chaves for all to authenticated
  using ((select public.pode('pix'))) with check ((select public.pode('pix')));
revoke all on public.pix_chaves from public, anon, authenticated;
grant select, insert, update, delete on public.pix_chaves to authenticated;
revoke all on function public.pix_aberto_em(public.pix_chaves, timestamptz) from public, anon;
revoke all on function public.aberto_agora(public.pix_chaves) from public, anon;
revoke all on function public.pix_quem_mudou() from public, anon;
grant execute on function public.pix_aberto_em(public.pix_chaves, timestamptz) to authenticated;
grant execute on function public.aberto_agora(public.pix_chaves) to authenticated;
revoke all on function public.pix_publico() from public;
grant execute on function public.pix_publico() to anon, authenticated;

-- Se já havia um PIX no cadastro antigo, ele vira o PIX "Geral"
insert into public.pix_chaves (nome, tipo, chave, titular, banco, cidade, mensagem)
select 'Geral', case when pix_tipo in ('cnpj', 'cpf', 'telefone', 'email') then pix_tipo else 'aleatoria' end,
       left(btrim(pix_chave), 77), left(coalesce(nullif(btrim(pix_favorecido), ''), 'Igreja'), 80), left(pix_banco, 60),
       left(coalesce(nullif(btrim(pix_cidade), ''), 'Palmas'), 40), left(pix_mensagem, 500)
  from public.configuracoes
 where id = 1 and char_length(btrim(pix_chave)) >= 5 and not exists (select 1 from public.pix_chaves);
update public.configuracoes set pix_chave = null, pix_favorecido = null, pix_banco = null, pix_cidade = null,
       pix_mensagem = null, pix_qr_url = null, pix_qr_path = null
 where id = 1 and coalesce(pix_chave, pix_favorecido, pix_banco, pix_cidade, pix_mensagem, pix_qr_url) is not null;
notify pgrst, 'reload schema';
commit;
select 'Pronto! Vários PIX instalado.' as resultado;
