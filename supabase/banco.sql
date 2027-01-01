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
-- Convite: o pastor gera um código; a pessoa só ativa o acesso com ele
alter table public.admins add column if not exists ativado        boolean not null default false;
alter table public.admins add column if not exists convite_hash   text;
alter table public.admins add column if not exists convite_expira timestamptz;
alter table public.admins add column if not exists tentativas     int not null default 0;
-- Administrador principal: só ele gerencia a Lista de acesso (convidar, remover, nomear outro principal)
alter table public.admins add column if not exists principal      boolean not null default false;
-- Na primeira vez: quem já administra (o primeiro ativado) vira o principal
update public.admins set principal = true
 where email = (select email from public.admins where ativado order by criado_em limit 1)
   and not exists (select 1 from public.admins where principal);

-- Quem está logado está na lista de acesso E já ativou com o código?
create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.admins
    where lower(email) = lower(coalesce(auth.jwt() ->> 'email', ''))
      and ativado
  );
$$;

-- Quem está logado é administrador principal (ativado)?
create or replace function public.is_principal()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.admins
    where lower(email) = lower(coalesce(auth.jwt() ->> 'email', ''))
      and ativado and principal
  );
$$;

-- Versão antiga (revelava quem está na lista): removida
drop function if exists public.email_autorizado(text);

-- O administrador principal gera (ou renova) o código de convite de alguém. Validade: 7 dias.
create or replace function public.gerar_convite(p_email text, p_nome text default null)
returns text language plpgsql volatile security definer set search_path = public as $$
declare
  v_email  text := lower(trim(p_email));
  v_codigo text := upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8));
begin
  if not public.is_principal() then raise exception 'só o administrador principal pode dar acesso'; end if;
  if v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'e-mail inválido'; end if;
  if exists (select 1 from public.admins where email = v_email and ativado) then
    raise exception 'esta pessoa já tem acesso ativo';
  end if;
  insert into public.admins (email, nome, ativado, convite_hash, convite_expira, tentativas)
  values (v_email, nullif(trim(p_nome), ''), false,
          encode(sha256(convert_to(v_codigo, 'UTF8')), 'hex'), now() + interval '7 days', 0)
  on conflict (email) do update
    set nome = coalesce(excluded.nome, public.admins.nome),
        convite_hash = excluded.convite_hash,
        convite_expira = excluded.convite_expira,
        tentativas = 0;
  return v_codigo;
end;
$$;

-- A pessoa (já logada com a senha que criou) ativa o acesso com o código
create or replace function public.ativar_acesso(p_codigo text)
returns text language plpgsql volatile security definer set search_path = public as $$
declare
  v_email text := lower(coalesce(auth.jwt() ->> 'email', ''));
  r public.admins%rowtype;
begin
  select * into r from public.admins where email = v_email;
  if not found then return 'nao_listado'; end if;
  if r.ativado then return 'ok'; end if;
  if r.convite_hash is null or r.convite_expira < now() then return 'expirado'; end if;
  if r.tentativas >= 5 then return 'bloqueado'; end if;
  if encode(sha256(convert_to(upper(trim(p_codigo)), 'UTF8')), 'hex') <> r.convite_hash then
    update public.admins set tentativas = tentativas + 1 where email = v_email;
    return 'codigo_errado';
  end if;
  update public.admins
     set ativado = true, convite_hash = null, convite_expira = null, tentativas = 0
   where email = v_email;
  return 'ok';
end;
$$;

-- Lista de acesso para a tela da liderança
drop function if exists public.equipe_lista();
create or replace function public.equipe_lista()
returns table (email text, nome text, ativado boolean, tem_conta boolean, convite_expira timestamptz,
               principal boolean)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_principal() then
    raise exception 'só o administrador principal vê a lista de acesso';
  end if;
  return query
    select a.email, a.nome, a.ativado,
           exists (select 1 from auth.users u where lower(u.email) = lower(a.email)),
           a.convite_expira, a.principal
    from public.admins a
    order by a.principal desc, a.criado_em;
end;
$$;

-- Nunca deixar o app sem administrador ativo, nem sem administrador principal
create or replace function public.proteger_ultimo_admin()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    if old.ativado and not exists (select 1 from public.admins where ativado and email <> old.email) then
      raise exception 'não é possível remover o último administrador ativo';
    end if;
    if old.ativado and old.principal
       and not exists (select 1 from public.admins where ativado and principal and email <> old.email) then
      raise exception 'não é possível remover o último administrador principal';
    end if;
    return old;
  end if;
  -- UPDATE: não pode deixar de ser principal (ou desativar) o último principal
  if old.ativado and old.principal and not (new.ativado and new.principal)
     and not exists (select 1 from public.admins where ativado and principal and email <> old.email) then
    raise exception 'não é possível remover o último administrador principal';
  end if;
  return new;
end;
$$;
drop trigger if exists proteger_ultimo_admin on public.admins;
create trigger proteger_ultimo_admin before delete or update on public.admins
  for each row execute function public.proteger_ultimo_admin();

-- O principal nomeia (ou tira) outro administrador principal. Só quem já ativou o acesso pode ser principal.
create or replace function public.definir_principal(p_email text, p_principal boolean)
returns void language plpgsql volatile security definer set search_path = public as $$
declare v_email text := lower(trim(p_email));
begin
  if not public.is_principal() then raise exception 'só o administrador principal pode fazer isso'; end if;
  if p_principal and not exists (select 1 from public.admins where email = v_email and ativado) then
    raise exception 'a pessoa precisa ativar o acesso antes de virar principal';
  end if;
  update public.admins set principal = p_principal where email = v_email;
end;
$$;

-- Excluir a própria conta (exigência da LGPD e da Google Play)
create or replace function public.excluir_minha_conta()
returns void language plpgsql volatile security definer set search_path = public, auth as $$
declare v_email text := lower(coalesce(auth.jwt() ->> 'email', ''));
begin
  if auth.uid() is null then raise exception 'não autenticado'; end if;
  delete from public.admins where email = v_email;   -- o gatilho impede apagar o último admin
  delete from auth.users where id = auth.uid();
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
alter table public.configuracoes add column if not exists razao_social       text;
alter table public.configuracoes add column if not exists cnpj               text;
alter table public.configuracoes add column if not exists encarregado_nome   text;
alter table public.configuracoes add column if not exists encarregado_email  text;
-- true = pedido público só aparece no mural depois que a liderança aprova
alter table public.configuracoes add column if not exists mural_aprovacao    boolean not null default true;
-- Ofertas (PIX): imagem do QR Code enviada pela liderança + mensagem de orientação
alter table public.configuracoes add column if not exists pix_qr_url         text;
alter table public.configuracoes add column if not exists pix_qr_path        text;
alter table public.configuracoes add column if not exists pix_mensagem       text;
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
-- Programação semanal e recorrência (contrato compartilhado — ver supabase/migracoes/README.md)
alter table public.eventos add column if not exists eh_culto       boolean not null default false;
alter table public.eventos add column if not exists confirmado     boolean not null default false;
alter table public.eventos add column if not exists recorrencia_id bigint;
alter table public.eventos add column if not exists personalizado  boolean not null default false;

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
-- Encerramento: aberto -> atendido (oração atendida) ou nao_atendido (encerrado sem confirmação).
-- atendido_por / atendido_em guardam quem encerrou e quando (para os dois casos).
alter table public.pedidos_oracao drop constraint if exists pedidos_oracao_status_check;
alter table public.pedidos_oracao drop constraint if exists pedidos_status_ck;
alter table public.pedidos_oracao add constraint pedidos_status_ck
  check (status in ('aberto', 'atendido', 'nao_atendido'));
create index if not exists pedidos_status_idx on public.pedidos_oracao (status);
-- LGPD: consentimento específico (dados de saúde e convicção religiosa são sensíveis)
alter table public.pedidos_oracao add column if not exists consentiu        boolean not null default false;
alter table public.pedidos_oracao add column if not exists consentimento_em timestamptz not null default now();
alter table public.pedidos_oracao add column if not exists versao_politica  text;
-- Mural só mostra pedidos públicos depois que a liderança aprovar
alter table public.pedidos_oracao add column if not exists aprovado_mural   boolean not null default false;

-- Limite contra spam: 3 pedidos por telefone por hora e 30 no total a cada 10 minutos
create or replace function public.limitar_pedidos()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_tel text := regexp_replace(coalesce(new.telefone, ''), '[^0-9]', '', 'g');
begin
  -- valores definidos pelo servidor, nunca pelo visitante
  new.consentimento_em := now();
  new.status := 'aberto';
  new.orando := 0;
  new.atendido_por := null;
  new.atendido_em := null;
  new.observacao := null;
  new.aprovado_mural := new.publico and not coalesce(
      (select mural_aprovacao from public.configuracoes where id = 1), true);
  if v_tel <> '' and (select count(*) from public.pedidos_oracao
                      where regexp_replace(coalesce(telefone, ''), '[^0-9]', '', 'g') = v_tel
                        and criado_em > now() - interval '1 hour') >= 3 then
    raise exception 'muitos pedidos deste telefone; tente mais tarde';
  end if;
  if (select count(*) from public.pedidos_oracao where criado_em > now() - interval '10 minutes') >= 30 then
    raise exception 'muitos pedidos agora; tente em alguns minutos';
  end if;
  return new;
end;
$$;
drop trigger if exists limitar_pedidos on public.pedidos_oracao;
create trigger limitar_pedidos before insert on public.pedidos_oracao
  for each row execute function public.limitar_pedidos();

-- Retenção: pedidos ENCERRADOS são apagados 12 meses depois do encerramento.
-- Pedidos em aberto ficam até a liderança encerrar. (A limpeza roda quando a liderança abre a tela.)
create or replace function public.limpar_pedidos_antigos()
returns int language plpgsql volatile security definer set search_path = public as $$
declare n int;
begin
  if not public.is_admin() then raise exception 'sem permissão'; end if;
  delete from public.pedidos_oracao
   where status <> 'aberto' and coalesce(atendido_em, criado_em) < now() - interval '12 months';
  get diagnostics n = row_count;
  return n;
end;
$$;

-- Mural: só pedidos PÚBLICOS e aprovados. Mostra APENAS o primeiro nome e o texto do pedido
-- (nunca telefone, motivo, por quem ou outros dados). Abertos + atendidos nos últimos 60 dias.
drop function if exists public.pedidos_publicos();
create or replace function public.pedidos_publicos()
returns table (id bigint, nome text, pedido text, status text, orando int)
language sql stable security definer set search_path = public as $$
  select p.id, split_part(coalesce(nullif(trim(p.nome), ''), 'Anônimo'), ' ', 1),
         p.pedido, p.status, p.orando
  from public.pedidos_oracao p
  where p.publico and p.aprovado_mural
    and (p.status = 'aberto'
         or (p.status = 'atendido' and p.atendido_em > now() - interval '60 days'))
  order by (p.status <> 'aberto'), p.criado_em desc
  limit 200;
$$;

-- Botão "Orei por isso"
create or replace function public.orar_por(p_id bigint)
returns int language sql volatile security definer set search_path = public as $$
  update public.pedidos_oracao set orando = orando + 1
  where id = p_id and publico and aprovado_mural and status <> 'nao_atendido'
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

-- Lista de acesso: só o administrador principal lê ou altera direto
drop policy if exists "lideranca gerencia lista" on public.admins;
drop policy if exists "principal gerencia lista" on public.admins;
create policy "principal gerencia lista" on public.admins for all to authenticated
  using (public.is_principal()) with check (public.is_principal());

drop policy if exists "qualquer um envia" on public.pedidos_oracao;
create policy "qualquer um envia" on public.pedidos_oracao for insert to anon, authenticated
  with check (consentiu and status = 'aberto');

drop policy if exists "lideranca gerencia pedidos" on public.pedidos_oracao;
create policy "lideranca gerencia pedidos" on public.pedidos_oracao for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- =====================================================================
--  PROGRAMAÇÕES RECORRENTES (agenda automática)
--  A liderança cadastra regras ("toda sexta: Culto de Ensino", "1º domingo: Santa Ceia",
--  "quartas alternadas: Senhoras / Senhores") e o sistema gera os eventos futuros sozinho.
--  Regras de segurança dos dados:
--   • nunca gera duplicado (índice único recorrência + data);
--   • culto editado individualmente vira "personalizado" e a regra não o sobrescreve mais;
--   • culto gerado apagado ou mudado de dia não volta a ser gerado naquela data (exceção);
--   • alterar a regra atualiza só eventos FUTUROS não personalizados;
--   • desativar/excluir a regra remove só eventos FUTUROS não personalizados;
--     eventos passados (histórico) e personalizados nunca são apagados.
--  Datas no fuso da igreja: America/Sao_Paulo.
-- =====================================================================
create table if not exists public.programacoes_recorrentes (
  id                bigint generated always as identity primary key,
  titulo            text not null check (char_length(titulo) between 2 and 120),
  categoria_id      bigint references public.categorias(id) on delete set null,
  eh_culto          boolean not null default true,
  hora_inicio       text,
  hora_fim          text,
  local             text,
  descricao         text,
  frequencia        text not null default 'semanal' check (frequencia in ('semanal', 'mensal')),
  dia_semana        int  not null check (dia_semana between 0 and 6),           -- 0 = domingo
  intervalo_semanas int  not null default 1 check (intervalo_semanas between 1 and 8),
  semana_do_mes     int  check (semana_do_mes in (1, 2, 3, 4, 5, -1)),          -- -1 = última
  data_inicio       date not null default ((now() at time zone 'America/Sao_Paulo')::date),
  data_fim          date,
  ativo             boolean not null default true,
  criado_em         timestamptz not null default now(),
  constraint recorrencia_mensal_ck check (frequencia <> 'mensal' or semana_do_mes is not null),
  constraint recorrencia_datas_ck check (data_fim is null or data_fim >= data_inicio)
);

-- Datas de uma regra que a liderança cancelou ou mudou de dia: o gerador não recria
create table if not exists public.recorrencia_excecoes (
  recorrencia_id bigint not null references public.programacoes_recorrentes(id) on delete cascade,
  data           date   not null,
  primary key (recorrencia_id, data)
);

do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'eventos_recorrencia_fk') then
    alter table public.eventos add constraint eventos_recorrencia_fk
      foreign key (recorrencia_id) references public.programacoes_recorrentes(id) on delete set null;
  end if;
end $$;
-- Sem duplicados: um evento por regra por dia
create unique index if not exists eventos_recorrencia_data_uk
  on public.eventos (recorrencia_id, data) where recorrencia_id is not null;

-- A data d bate com a regra?
create or replace function public.recorrencia_bate(
  p_freq text, p_dia_semana int, p_intervalo int, p_semana_mes int,
  p_inicio date, p_fim date, d date)
returns boolean language sql immutable as $$
  select d >= p_inicio
     and (p_fim is null or d <= p_fim)
     and extract(dow from d)::int = p_dia_semana
     and case
           when p_freq = 'mensal' then
             case when p_semana_mes = -1
                  then extract(month from d + 7) <> extract(month from d)          -- última do mês
                  else ((extract(day from d)::int - 1) / 7) + 1 = p_semana_mes end
           else
             -- semanas desde a 1ª ocorrência (1º dia_semana a partir da data de início)
             ((d - (p_inicio + ((p_dia_semana - extract(dow from p_inicio)::int + 7) % 7))) / 7)
               % greatest(p_intervalo, 1) = 0
         end;
$$;

-- Gerador interno (usado pelos gatilhos, pelo agendamento diário e pela função pública)
create or replace function public._gerar_recorrencias(p_dias int default 120, p_regra bigint default null)
returns int language plpgsql volatile security definer set search_path = public as $$
declare
  v_hoje  date := (now() at time zone 'America/Sao_Paulo')::date;
  v_ant   text := coalesce(current_setting('app.gerando', true), '');
  r       public.programacoes_recorrentes%rowtype;
  d       date;
  v_ate   date;
  v_total int := 0;
  v_n     int;
begin
  perform set_config('app.gerando', 'on', true);
  for r in select * from public.programacoes_recorrentes
            where ativo and (p_regra is null or id = p_regra) loop
    d := greatest(v_hoje, r.data_inicio);
    -- com data de fim (ex.: "próximos 6 meses"): gera tudo até o fim (no máximo 400 dias);
    -- sem data de fim: gera só a janela p_dias (o agendamento diário vai completando)
    v_ate := case when r.data_fim is not null
                  then least(r.data_fim, v_hoje + 400)
                  else v_hoje + greatest(p_dias, 1) end;
    while d <= v_ate loop
      if public.recorrencia_bate(r.frequencia, r.dia_semana, r.intervalo_semanas, r.semana_do_mes,
                                 r.data_inicio, r.data_fim, d)
         and not exists (select 1 from public.recorrencia_excecoes x
                          where x.recorrencia_id = r.id and x.data = d) then
        insert into public.eventos (titulo, categoria_id, data, hora_inicio, hora_fim, local, descricao,
                                    eh_culto, recorrencia_id, personalizado)
        values (r.titulo, r.categoria_id, d, r.hora_inicio, r.hora_fim, r.local, r.descricao,
                r.eh_culto, r.id, false)
        on conflict (recorrencia_id, data) where recorrencia_id is not null do nothing;
        get diagnostics v_n = row_count;
        v_total := v_total + v_n;
      end if;
      d := d + 1;
    end loop;
  end loop;
  perform set_config('app.gerando', v_ant, true);
  return v_total;
end;
$$;

-- Função pública (só liderança): "Gerar agenda agora". Retorna quantos eventos criou.
create or replace function public.gerar_eventos_recorrentes(p_dias int default 120)
returns int language plpgsql volatile security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'sem permissão'; end if;
  return public._gerar_recorrencias(least(greatest(p_dias, 1), 400), null);
end;
$$;

-- Quando a REGRA muda: aplica só no futuro e só no que não foi personalizado
create or replace function public.recorrencia_aplicar()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_hoje date := (now() at time zone 'America/Sao_Paulo')::date;
  v_ant  text := coalesce(current_setting('app.gerando', true), '');
begin
  perform set_config('app.gerando', 'on', true);
  if tg_op = 'DELETE' then
    delete from public.eventos
     where recorrencia_id = old.id and data >= v_hoje and not personalizado;
    perform set_config('app.gerando', v_ant, true);
    return old;  -- passados e personalizados ficam (recorrencia_id vira null pela FK)
  end if;

  if tg_op = 'UPDATE' then
    if not new.ativo then
      delete from public.eventos
       where recorrencia_id = new.id and data >= v_hoje and not personalizado;
    else
      -- futuros que não batem mais com a regra (ex.: mudou o dia) saem
      delete from public.eventos e
       where e.recorrencia_id = new.id and e.data >= v_hoje and not e.personalizado
         and not public.recorrencia_bate(new.frequencia, new.dia_semana, new.intervalo_semanas,
                                          new.semana_do_mes, new.data_inicio, new.data_fim, e.data);
      -- futuros que continuam recebem os dados novos
      update public.eventos e
         set titulo = new.titulo, categoria_id = new.categoria_id, hora_inicio = new.hora_inicio,
             hora_fim = new.hora_fim, local = new.local, descricao = new.descricao, eh_culto = new.eh_culto
       where e.recorrencia_id = new.id and e.data >= v_hoje and not e.personalizado;
    end if;
  end if;

  if new.ativo then
    perform public._gerar_recorrencias(120, new.id);
  end if;
  perform set_config('app.gerando', v_ant, true);
  return new;
end;
$$;
drop trigger if exists recorrencia_aplicar_iu on public.programacoes_recorrentes;
create trigger recorrencia_aplicar_iu after insert or update on public.programacoes_recorrentes
  for each row execute function public.recorrencia_aplicar();
drop trigger if exists recorrencia_aplicar_d on public.programacoes_recorrentes;
create trigger recorrencia_aplicar_d before delete on public.programacoes_recorrentes
  for each row execute function public.recorrencia_aplicar();

-- Quando um EVENTO gerado é editado/apagado à mão
create or replace function public.evento_recorrente_editado()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if coalesce(current_setting('app.gerando', true), '') = 'on' then
    return coalesce(new, old);
  end if;
  if tg_op = 'UPDATE' then
    if old.recorrencia_id is not null and new.recorrencia_id is not distinct from old.recorrencia_id then
      -- confirmar o culto não conta como personalização
      if (new.titulo, new.categoria_id, new.data, new.hora_inicio, new.hora_fim, new.local, new.descricao, new.eh_culto)
         is distinct from
         (old.titulo, old.categoria_id, old.data, old.hora_inicio, old.hora_fim, old.local, old.descricao, old.eh_culto) then
        new.personalizado := true;
      end if;
      if new.data <> old.data then
        insert into public.recorrencia_excecoes (recorrencia_id, data)
        values (old.recorrencia_id, old.data) on conflict do nothing;
      end if;
    end if;
    return new;
  end if;
  -- DELETE: culto cancelado não volta a ser gerado naquela data
  if old.recorrencia_id is not null then
    insert into public.recorrencia_excecoes (recorrencia_id, data)
    values (old.recorrencia_id, old.data) on conflict do nothing;
  end if;
  return old;
end;
$$;
drop trigger if exists evento_recorrente_upd on public.eventos;
create trigger evento_recorrente_upd before update on public.eventos
  for each row execute function public.evento_recorrente_editado();
drop trigger if exists evento_recorrente_del on public.eventos;
create trigger evento_recorrente_del after delete on public.eventos
  for each row execute function public.evento_recorrente_editado();

alter table public.programacoes_recorrentes enable row level security;
alter table public.recorrencia_excecoes     enable row level security;
drop policy if exists "lideranca gerencia recorrencias" on public.programacoes_recorrentes;
create policy "lideranca gerencia recorrencias" on public.programacoes_recorrentes for all to authenticated
  using (public.is_admin()) with check (public.is_admin());
drop policy if exists "lideranca ve excecoes" on public.recorrencia_excecoes;
create policy "lideranca ve excecoes" on public.recorrencia_excecoes for select to authenticated
  using (public.is_admin());

grant select, insert, update, delete on public.programacoes_recorrentes to authenticated;
grant select on public.recorrencia_excecoes to authenticated;
revoke all on public.programacoes_recorrentes, public.recorrencia_excecoes from anon;
grant execute on function public.gerar_eventos_recorrentes(int) to authenticated;
revoke execute on function public.gerar_eventos_recorrentes(int) from anon, public;
revoke execute on function public._gerar_recorrencias(int, bigint) from anon, authenticated, public;

-- Geração diária automática (03h15 UTC = 00h15 em Brasília), se o pg_cron estiver disponível.
-- Sem pg_cron, a geração acontece quando a liderança abre a agenda ou as programações recorrentes.
do $$
begin
  begin
    create extension if not exists pg_cron;
  exception when others then null;
  end;
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'gerar_recorrencias';
    perform cron.schedule('gerar_recorrencias', '15 3 * * *', 'select public._gerar_recorrencias(120)');
  end if;
exception when others then null;
end $$;

-- Atualização em tempo real no site (Supabase Realtime). Respeita as mesmas regras acima:
-- todos recebem mudanças da agenda; só a liderança recebe mudanças dos pedidos.
do $$
declare t text;
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    foreach t in array array['eventos', 'categorias', 'pedidos_oracao', 'horarios', 'ministerios', 'configuracoes'] loop
      if not exists (select 1 from pg_publication_tables
                     where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then
        execute format('alter publication supabase_realtime add table public.%I', t);
      end if;
    end loop;
  end if;
end $$;

-- Arquivos públicos (imagem do QR Code do PIX): todos podem VER; só a liderança envia, troca ou apaga.
-- Limite: 2 MB, somente imagens.
do $$
begin
  if exists (select 1 from information_schema.schemata where schema_name = 'storage') then
    insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    values ('publico', 'publico', true, 2097152, array['image/png', 'image/jpeg', 'image/webp'])
    on conflict (id) do update set public = true, file_size_limit = 2097152,
      allowed_mime_types = array['image/png', 'image/jpeg', 'image/webp'];

    drop policy if exists "lideranca envia arquivos" on storage.objects;
    create policy "lideranca envia arquivos" on storage.objects for insert to authenticated
      with check (bucket_id = 'publico' and public.is_admin());
    drop policy if exists "lideranca altera arquivos" on storage.objects;
    create policy "lideranca altera arquivos" on storage.objects for update to authenticated
      using (bucket_id = 'publico' and public.is_admin()) with check (bucket_id = 'publico' and public.is_admin());
    drop policy if exists "lideranca apaga arquivos" on storage.objects;
    create policy "lideranca apaga arquivos" on storage.objects for delete to authenticated
      using (bucket_id = 'publico' and public.is_admin());
    drop policy if exists "todos veem arquivos publicos" on storage.objects;
    create policy "todos veem arquivos publicos" on storage.objects for select
      using (bucket_id = 'publico');
  end if;
end $$;

-- Permissões de acesso pela internet (a segurança de verdade é feita pelas regras acima)
grant usage on schema public to anon, authenticated;
grant select on public.configuracoes, public.categorias, public.eventos, public.horarios, public.ministerios
  to anon, authenticated;
grant insert, update, delete on public.configuracoes, public.categorias, public.eventos, public.horarios,
  public.ministerios, public.admins to authenticated;
grant select on public.admins to authenticated;
grant insert on public.pedidos_oracao to anon, authenticated;
grant select, update, delete on public.pedidos_oracao to authenticated;
grant execute on function public.is_admin(), public.pedidos_publicos(), public.orar_por(bigint) to anon, authenticated;
grant execute on function public.equipe_lista(), public.gerar_convite(text, text), public.ativar_acesso(text),
  public.excluir_minha_conta(), public.limpar_pedidos_antigos() to authenticated;
revoke execute on function public.gerar_convite(text, text), public.ativar_acesso(text),
  public.excluir_minha_conta(), public.limpar_pedidos_antigos(), public.equipe_lista() from anon, public;
grant execute on function public.is_principal() to authenticated;
grant execute on function public.definir_principal(text, boolean) to authenticated;
revoke execute on function public.definir_principal(text, boolean) from anon, public;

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

-- Horários dos cultos e ministérios NÃO vêm pré-cadastrados: a liderança cadastra os reais pelo app.

-- =====================================================================
--  LOGIN POR NOME DE USUÁRIO (igual a migracoes/005_login_por_usuario.sql)
--  Fica por último de propósito: substitui as regras de acesso do começo do arquivo.
-- =====================================================================
alter table public.admins add column if not exists usuario      text;
alter table public.admins add column if not exists trocar_senha boolean not null default false;
alter table public.admins add column if not exists senha_expira timestamptz;
-- Desligado por um tempo: não entra até esta data ('infinity' = até o principal religar)
alter table public.admins add column if not exists desligado_ate timestamptz;
-- Abas liberadas: agenda, horarios, pix, ministerios, igreja, pedidos (o principal pode todas)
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

-- ---------- Vários PIX (igual a migracoes/006_varios_pix.sql) ----------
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

-- ---------- Fotos e aniversariantes (igual a migracoes/007_fotos_aniversariantes.sql) ----------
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

-- =====================================================================
--  ADMINISTRADOR PRINCIPAL (só na primeira instalação; com a lista já preenchida, não faz nada)
--  >>> TROQUE pelo e-mail de quem vai administrar o site <<<
--  Crie a senha dele em: Supabase > Authentication > Users > Add user.
--  Os outros administradores são criados pelo site: cadeado > Novos administradores.
-- =====================================================================
insert into public.admins (email, nome, ativado, principal)
select lower(v.email), 'Administrador principal', true, true
  from (values ('SEU-EMAIL-AQUI@gmail.com')) v(email)
 where v.email not like 'SEU-EMAIL%' and not exists (select 1 from public.admins);
