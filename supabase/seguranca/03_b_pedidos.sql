-- =====================================================================
--  SEGURANÇA 03 (agente B) — PEDIDOS DE ORAÇÃO, MURAL PÚBLICO E LGPD
--  Roda DEPOIS do banco.sql, de 01_c_auditoria.sql e de 02_a_autenticacao.sql.
--  Idempotente: pode rodar de novo sem apagar dados.
--  Corrige: A2 (envio de pedidos), M1 (limites), M2 (alterações pela liderança),
--  M10 (prazo de guarda + limpeza diária), M11 (registro de quem vê o contato),
--  M12 (mural), M13 (código do pedido), B1, B2, B8, B9.
-- =====================================================================

-- ---------- 1) Parâmetros (fáceis de mudar) ----------
-- Só o banco lê esta tabela (o app não precisa). Para mudar um prazo ou limite:
--   update public.pedidos_config set meses_guardar_abertos = 6 where id = 1;
create table if not exists public.pedidos_config (
  id                        int primary key default 1 check (id = 1),
  versao_politica_atual     text not null default '',
  limite_telefone_hora      int  not null default 3,    -- pedidos por telefone por hora
  limite_origem_hora        int  not null default 10,   -- pedidos por "origem" (hash do IP) por hora
  limite_global_10min       int  not null default 120,  -- disjuntor geral (todo o site) a cada 10 minutos
  meses_guardar_abertos     int  not null default 6,    -- aberto há mais que isso: encerra e apaga o telefone
  meses_guardar_encerrados  int  not null default 12,   -- encerrado há mais que isso: apagado
  sal_origem                text not null default (replace(gen_random_uuid()::text, '-', '') ||
                                                    replace(gen_random_uuid()::text, '-', ''))
);
insert into public.pedidos_config (id) values (1) on conflict do nothing;
-- >>> Versão ATUAL da Política de Privacidade. Mude aqui E em lib/config.dart (Config.versaoPolitica)
--     sempre que o texto da política mudar. O servidor grava esta versão em cada pedido (B8).
update public.pedidos_config set versao_politica_atual = '16/12/2026 (rev. 3)' where id = 1;
alter table public.pedidos_config enable row level security;
revoke all on public.pedidos_config from anon, authenticated, public;

-- CAPTCHA (Turnstile) dos pedidos: quando true, o envio só é aceito pela Edge Function "enviar-pedido".
alter table if exists public.seguranca_config
  add column if not exists exigir_captcha_pedidos boolean not null default false;

-- ---------- 2) Colunas novas ----------
alter table public.pedidos_oracao add column if not exists anonimo       boolean not null default false;
alter table public.pedidos_oracao add column if not exists quer_contato  boolean not null default true;
alter table public.pedidos_oracao add column if not exists origem_hash   text;
alter table public.pedidos_oracao add column if not exists publico_token uuid not null default gen_random_uuid();
alter table public.pedidos_oracao add column if not exists codigo        text;
alter table public.pedidos_oracao add column if not exists tem_telefone  boolean
  generated always as (coalesce(telefone, '') <> '') stored;
update public.pedidos_oracao
   set codigo = upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 10))
 where codigo is null;
create unique index if not exists pedidos_publico_token_uk on public.pedidos_oracao (publico_token);
create unique index if not exists pedidos_codigo_uk on public.pedidos_oracao (codigo);
create index if not exists pedidos_origem_idx on public.pedidos_oracao (origem_hash, criado_em);

-- Limites de tamanho em TODOS os campos de texto (os do banco.sql já existem: nome, telefone,
-- motivo, por_quem, pedido). NOT VALID = vale para linhas novas/alteradas; depois tentamos validar as antigas.
do $$
declare r record;
begin
  for r in select * from (values
      ('pedidos_versao_tam_ck',   'check (char_length(versao_politica) <= 40)'),
      ('pedidos_obs_tam_ck',      'check (char_length(observacao) <= 1000)'),
      ('pedidos_atendido_tam_ck', 'check (char_length(atendido_por) <= 200)'),
      ('pedidos_origem_tam_ck',   'check (char_length(origem_hash) <= 64)'),
      ('pedidos_codigo_tam_ck',   'check (char_length(codigo) <= 16)')) v(nome, def)
  loop
    if not exists (select 1 from pg_constraint where conname = r.nome
                     and conrelid = 'public.pedidos_oracao'::regclass) then
      execute format('alter table public.pedidos_oracao add constraint %I %s not valid', r.nome, r.def);
    end if;
    begin
      execute format('alter table public.pedidos_oracao validate constraint %I', r.nome);
    exception when others then
      raise notice 'Restrição % continua NOT VALID (há linhas antigas fora do limite)', r.nome;
    end;
  end loop;
end $$;

-- ---------- 3) Origem do envio (hash do IP, nunca o IP puro) ----------
-- Ordem: app.origem_ip (posto pela Edge Function verificada) > cf-connecting-ip (Cloudflare, não
-- falsificável pelo visitante) > x-real-ip > primeiro IP do x-forwarded-for. Sem cabeçalho: null
-- (o limite por origem não se aplica; continuam o limite por telefone e o disjuntor geral).
create or replace function public._origem_hash()
returns text language plpgsql stable security definer set search_path = public as $$
declare
  h  json;
  ip text := nullif(trim(current_setting('app.origem_ip', true)), '');
begin
  if ip is null then
    begin
      h := nullif(current_setting('request.headers', true), '')::json;
    exception when others then
      h := null;
    end;
    if h is not null then
      ip := coalesce(nullif(trim(h ->> 'cf-connecting-ip'), ''),
                     nullif(trim(h ->> 'x-real-ip'), ''),
                     nullif(trim(split_part(h ->> 'x-forwarded-for', ',', 1)), ''));
    end if;
  end if;
  if ip is null then return null; end if;
  return encode(sha256(convert_to(
           (select sal_origem from public.pedidos_config where id = 1) || '|' || lower(left(ip, 64)),
           'UTF8')), 'hex');
end;
$$;

-- ---------- 4) Envio: regras do servidor (gatilho BEFORE INSERT) ----------
create or replace function public.limitar_pedidos()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  cfg      public.pedidos_config%rowtype;
  v_tel    text := regexp_replace(coalesce(new.telefone, ''), '[^0-9]', '', 'g');
  v_origem text;
  v_msg    constant text := 'Recebemos muitos pedidos agora. Tente de novo em alguns minutos.';
begin
  -- Restauração pelo administrador principal (agente C): a linha volta exatamente como era.
  -- Só código SQL do próprio banco liga esta marca (o site não consegue definir variáveis app.*).
  if coalesce(current_setting('app.restaurando', true), '') = '1' then
    return new;
  end if;
  select * into cfg from public.pedidos_config where id = 1;

  -- CAPTCHA obrigatório? Então só a Edge Function (que verificou o Turnstile) pode inserir.
  if coalesce((select exigir_captcha_pedidos from public.seguranca_config where id = 1), false)
     and coalesce(current_setting('app.pedido_verificado', true), '') <> '1' then
    raise exception 'Para enviar, atualize a página e confirme a verificação de segurança.';
  end if;

  -- Valores SEMPRE definidos pelo servidor (o visitante não escolhe)
  new.criado_em        := now();
  new.consentimento_em := now();
  new.versao_politica  := left(nullif(cfg.versao_politica_atual, ''), 40);
  new.status           := 'aberto';
  new.orando           := 0;
  new.atendido_por     := null;
  new.atendido_em      := null;
  new.observacao       := null;
  new.aprovado_mural   := false;                 -- aprovação da liderança SEMPRE obrigatória (M12)
  new.publico_token    := gen_random_uuid();
  new.codigo           := upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 10));
  v_origem             := public._origem_hash();
  new.origem_hash      := v_origem;
  new.anonimo          := coalesce(new.anonimo, false);
  new.quer_contato     := coalesce(new.quer_contato, true);
  new.publico          := coalesce(new.publico, false);
  new.urgente          := coalesce(new.urgente, false);

  -- Conteúdo: limpa espaços e confere tamanhos/formatos
  new.nome     := nullif(trim(new.nome), '');
  new.por_quem := nullif(trim(new.por_quem), '');
  new.pedido   := trim(coalesce(new.pedido, ''));
  new.motivo   := coalesce(nullif(trim(new.motivo), ''), 'Outro');
  if not coalesce(new.consentiu, false) then
    raise exception 'Para enviar, marque a autorização do uso dos dados.';
  end if;
  if char_length(coalesce(new.nome, '')) > 120 then raise exception 'Nome muito longo (máximo 120 letras).'; end if;
  if char_length(coalesce(new.por_quem, '')) > 200 then raise exception 'Campo "por quem orar" muito longo (máximo 200).'; end if;
  if char_length(new.pedido) not between 3 and 2000 then raise exception 'O pedido deve ter de 3 a 2000 letras.'; end if;
  if new.motivo not in ('Saúde', 'Família', 'Casamento', 'Emprego e finanças', 'Libertação',
                        'Salvação de alguém', 'Estudos', 'Vida espiritual', 'Gratidão', 'Outro') then
    raise exception 'Motivo inválido.';
  end if;
  -- Telefone: só dígitos (10 a 13) quando informado; obrigatório se a pessoa quer ser contatada (B9)
  if coalesce(new.telefone, '') ~ '[^0-9 ()+.\-]' or char_length(coalesce(new.telefone, '')) > 40 then
    raise exception 'Telefone inválido: use DDD + número.';
  end if;
  if not new.quer_contato then
    v_tel := '';                                 -- minimização: não guarda telefone de quem não quer contato
  end if;
  if v_tel <> '' and char_length(v_tel) not between 10 and 13 then
    raise exception 'Telefone inválido: use DDD + número.';
  end if;
  if new.quer_contato and v_tel = '' then
    raise exception 'Informe o telefone com DDD (ou desmarque "quero ser contatado").';
  end if;
  new.telefone := nullif(v_tel, '');

  -- Limites (M1). A trava serializa a contagem: dois envios ao mesmo tempo não furam o limite.
  -- Mensagem ÚNICA para qualquer limite (B1: não revela se um telefone mandou pedido recentemente).
  perform pg_advisory_xact_lock(hashtext('public.pedidos_oracao:limite'));
  if new.telefone is not null and (select count(*) from public.pedidos_oracao
        where regexp_replace(coalesce(telefone, ''), '[^0-9]', '', 'g') = new.telefone
          and criado_em > now() - interval '1 hour') >= cfg.limite_telefone_hora then
    raise exception '%', v_msg;
  end if;
  if v_origem is not null and (select count(*) from public.pedidos_oracao
        where origem_hash = v_origem and criado_em > now() - interval '1 hour') >= cfg.limite_origem_hora then
    raise exception '%', v_msg;
  end if;
  if (select count(*) from public.pedidos_oracao
        where criado_em > now() - interval '10 minutes') >= cfg.limite_global_10min then
    raise exception '%', v_msg;
  end if;
  return new;
end;
$$;
drop trigger if exists limitar_pedidos on public.pedidos_oracao;
create trigger limitar_pedidos before insert on public.pedidos_oracao
  for each row execute function public.limitar_pedidos();

-- POST em lote: no máximo 1 pedido por comando para anon/authenticated (a liderança não envia pedidos).
-- security invoker de propósito: current_user é o papel de quem enviou.
create or replace function public.pedidos_um_por_comando()
returns trigger language plpgsql set search_path = public as $$
begin
  if current_user in ('anon', 'authenticated') and (select count(*) from novos) > 1 then
    raise exception 'Envie um pedido de cada vez.';
  end if;
  return null;
end;
$$;
drop trigger if exists pedidos_um_por_comando on public.pedidos_oracao;
create trigger pedidos_um_por_comando after insert on public.pedidos_oracao
  referencing new table as novos
  for each statement execute function public.pedidos_um_por_comando();

-- ---------- 5) Envio pelo app (devolve o CÓDIGO do pedido para o titular) ----------
create or replace function public._inserir_pedido(
  p_nome text, p_telefone text, p_motivo text, p_por_quem text, p_pedido text,
  p_publico boolean, p_urgente boolean, p_anonimo boolean, p_quer_contato boolean, p_consentiu boolean)
returns text language plpgsql volatile security definer set search_path = public as $$
declare v_codigo text;
begin
  -- limites de tamanho ANTES de qualquer coisa (evita processar textos gigantes)
  if char_length(coalesce(p_nome, '')) > 200 or char_length(coalesce(p_telefone, '')) > 40
     or char_length(coalesce(p_motivo, '')) > 60 or char_length(coalesce(p_por_quem, '')) > 300
     or char_length(coalesce(p_pedido, '')) > 2000 then
    raise exception 'Texto muito longo.';
  end if;
  insert into public.pedidos_oracao
    (nome, telefone, motivo, por_quem, pedido, publico, urgente, anonimo, quer_contato, consentiu)
  values
    (p_nome, p_telefone, p_motivo, p_por_quem, p_pedido, coalesce(p_publico, false), coalesce(p_urgente, false),
     coalesce(p_anonimo, false), coalesce(p_quer_contato, true), coalesce(p_consentiu, false))
  returning codigo into v_codigo;
  return v_codigo;
end;
$$;

-- Envio direto (sem CAPTCHA). Recusado pelo gatilho quando seguranca_config.exigir_captcha_pedidos = true.
create or replace function public.enviar_pedido(
  p_nome text, p_telefone text, p_motivo text, p_por_quem text, p_pedido text,
  p_publico boolean, p_urgente boolean, p_anonimo boolean, p_quer_contato boolean, p_consentiu boolean)
returns text language plpgsql volatile security definer set search_path = public as $$
begin
  return public._inserir_pedido(p_nome, p_telefone, p_motivo, p_por_quem, p_pedido,
                                p_publico, p_urgente, p_anonimo, p_quer_contato, p_consentiu);
end;
$$;

-- Envio verificado: SÓ a Edge Function "enviar-pedido" (service role), depois de validar o Turnstile.
-- p_ip vem do cabeçalho da requisição original (a função guarda só o hash).
create or replace function public.inserir_pedido_verificado(
  p_nome text, p_telefone text, p_motivo text, p_por_quem text, p_pedido text,
  p_publico boolean, p_urgente boolean, p_anonimo boolean, p_quer_contato boolean, p_consentiu boolean,
  p_ip text)
returns text language plpgsql volatile security definer set search_path = public as $$
declare v_codigo text;
begin
  perform set_config('app.pedido_verificado', '1', true);
  perform set_config('app.origem_ip', left(coalesce(p_ip, ''), 64), true);
  v_codigo := public._inserir_pedido(p_nome, p_telefone, p_motivo, p_por_quem, p_pedido,
                                     p_publico, p_urgente, p_anonimo, p_quer_contato, p_consentiu);
  perform set_config('app.pedido_verificado', '', true);
  perform set_config('app.origem_ip', '', true);
  return v_codigo;
end;
$$;

-- ---------- 6) Alterações pela liderança (M2) ----------
create or replace function public.pedidos_proteger_update()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_sistema boolean := coalesce(current_setting('app.sistema', true), '') = '1';
  v_quem    text    := left(coalesce(nullif(auth.jwt() ->> 'email', ''), 'sistema'), 200);
begin
  -- Dados enviados pela pessoa: ninguém altera
  if new.id is distinct from old.id
     or new.nome is distinct from old.nome
     or new.pedido is distinct from old.pedido
     or new.por_quem is distinct from old.por_quem
     or new.motivo is distinct from old.motivo
     or new.criado_em is distinct from old.criado_em
     or new.consentiu is distinct from old.consentiu
     or new.consentimento_em is distinct from old.consentimento_em
     or new.anonimo is distinct from old.anonimo
     or new.quer_contato is distinct from old.quer_contato
     or new.origem_hash is distinct from old.origem_hash
     or new.publico_token is distinct from old.publico_token
     or new.codigo is distinct from old.codigo then
    raise exception 'Os dados enviados pela pessoa não podem ser alterados.';
  end if;
  -- Telefone: só a rotina de prazo de guarda pode APAGAR (anonimizar)
  if new.telefone is distinct from old.telefone and not (v_sistema and new.telefone is null) then
    raise exception 'Os dados enviados pela pessoa não podem ser alterados.';
  end if;
  new.versao_politica := left(old.versao_politica, 40);   -- definida pelo servidor no envio

  -- Privado nunca vira público (a escolha é da pessoa)
  if new.publico and not old.publico then
    raise exception 'Um pedido privado não pode ser tornado público.';
  end if;
  if not new.publico then new.aprovado_mural := false; end if;

  -- Contador "Orei por isso": só pela função orar_por_token
  if new.orando is distinct from old.orando
     and coalesce(current_setting('app.orando', true), '') <> '1' then
    raise exception 'O contador de orações não pode ser alterado.';
  end if;

  -- Encerrar / reabrir: quem e quando vêm do servidor (e-mail do login)
  if new.status = 'aberto' then
    new.atendido_por := null;
    new.atendido_em  := null;
  elsif new.status is distinct from old.status then
    new.atendido_por := case when v_sistema then 'sistema (prazo de guarda)' else v_quem end;
    new.atendido_em  := now();
  else
    new.atendido_por := old.atendido_por;
    new.atendido_em  := old.atendido_em;
  end if;
  if char_length(coalesce(new.observacao, '')) > 1000 then
    raise exception 'Observação muito longa (máximo 1000 letras).';
  end if;

  -- Trilha de auditoria (sem telefone nem texto do pedido). A rotina automática registra um resumo só.
  -- Se o gatilho genérico do agente C (auditar_pedidos) existir, ele já registra: não duplica.
  if not v_sistema and coalesce(current_setting('app.orando', true), '') <> '1'
     and not exists (select 1 from pg_trigger where tgname = 'auditar_pedidos'
                      and tgrelid = 'public.pedidos_oracao'::regclass) then
    perform public.registrar_auditoria('pedidos_oracao', 'update', old.id::text,
      jsonb_build_object('status', old.status, 'publico', old.publico, 'aprovado_mural', old.aprovado_mural,
                         'atendido_por', old.atendido_por, 'observacao', old.observacao),
      jsonb_build_object('status', new.status, 'publico', new.publico, 'aprovado_mural', new.aprovado_mural,
                         'atendido_por', new.atendido_por, 'observacao', new.observacao));
  end if;
  return new;
end;
$$;
drop trigger if exists pedidos_proteger_update on public.pedidos_oracao;
create trigger pedidos_proteger_update before update on public.pedidos_oracao
  for each row execute function public.pedidos_proteger_update();

-- ---------- 7) Mural público (M12) ----------
-- Sem id sequencial: "id" é só a posição na lista; "token" identifica o pedido para o "Orei por isso".
-- Nome: só o primeiro pedaço (corta em espaço, hífen, _ ou ponto), até 20 letras; ou "Anônimo".
drop function if exists public.pedidos_publicos();
create or replace function public.pedidos_publicos()
returns table (id bigint, token uuid, nome text, pedido text, status text, orando int)
language sql stable security definer set search_path = public as $$
  select row_number() over (order by (p.status <> 'aberto'), p.criado_em desc, p.publico_token),
         p.publico_token,
         case when p.anonimo then 'Anônimo'
              else coalesce(nullif(left((select x from regexp_split_to_table(trim(coalesce(p.nome, '')), '[\s\-_.]+') x
                                         where x <> '' limit 1), 20), ''), 'Anônimo') end,
         p.pedido, p.status, p.orando
  from public.pedidos_oracao p
  where p.publico and p.aprovado_mural
    and (p.status = 'aberto'
         or (p.status = 'atendido' and p.atendido_em > now() - interval '60 days'))
  order by (p.status <> 'aberto'), p.criado_em desc, p.publico_token
  limit 200;
$$;

-- "Orei por isso" (B2): conta no máximo 1 vez por pedido por origem a cada 10 minutos;
-- sem origem conhecida, no máximo 20 por pedido por minuto.
create table if not exists public.pedidos_oracoes_log (
  pedido_id   bigint not null references public.pedidos_oracao(id) on delete cascade,
  origem_hash text,
  quando      timestamptz not null default now()
);
create index if not exists pedidos_oracoes_log_idx on public.pedidos_oracoes_log (pedido_id, quando);
alter table public.pedidos_oracoes_log enable row level security;
revoke all on public.pedidos_oracoes_log from anon, authenticated, public;

create or replace function public.orar_por_token(p_token uuid)
returns int language plpgsql volatile security definer set search_path = public as $$
declare
  v_id     bigint;
  v_orando int;
  v_origem text := public._origem_hash();
begin
  select id, orando into v_id, v_orando from public.pedidos_oracao
   where publico_token = p_token and publico and aprovado_mural and status <> 'nao_atendido';
  if v_id is null then return null; end if;
  perform pg_advisory_xact_lock(hashtext('public.pedidos_oracoes_log'), v_id::int);
  if v_origem is not null then
    if exists (select 1 from public.pedidos_oracoes_log
                where pedido_id = v_id and origem_hash = v_origem and quando > now() - interval '10 minutes') then
      return v_orando;
    end if;
  elsif (select count(*) from public.pedidos_oracoes_log
          where pedido_id = v_id and origem_hash is null and quando > now() - interval '1 minute') >= 20 then
    return v_orando;
  end if;
  insert into public.pedidos_oracoes_log (pedido_id, origem_hash) values (v_id, v_origem);
  perform set_config('app.orando', '1', true);
  update public.pedidos_oracao set orando = orando + 1 where id = v_id returning orando into v_orando;
  perform set_config('app.orando', '', true);
  return v_orando;
end;
$$;
-- Versão antiga (por id sequencial) sai: o mural não expõe mais o id.
drop function if exists public.orar_por(bigint);

-- ---------- 8) Contato (telefone) só sob registro (M11) ----------
create or replace function public.abrir_contato(p_id bigint)
returns text language plpgsql volatile security definer set search_path = public as $$
declare v_tel text;
begin
  if not public.is_admin() then raise exception 'sem permissão'; end if;
  select telefone into v_tel from public.pedidos_oracao where id = p_id;
  if not found then raise exception 'Pedido não encontrado.'; end if;
  perform public.registrar_auditoria('pedidos_oracao', 'ver_contato', p_id::text, null, null);
  return v_tel;
end;
$$;

-- ---------- 9) Prazo de guarda e limpeza diária (M10) ----------
-- Rotina interna (pg_cron e a tela da liderança): abertos há mais de N meses são encerrados e têm o
-- telefone apagado; encerrados há mais de M meses são apagados. Usa app.sistema (contrato do agente C).
create or replace function public._limpar_pedidos_sistema()
returns int language plpgsql volatile security definer set search_path = public as $$
declare
  cfg   public.pedidos_config%rowtype;
  n_anon int; n_apag int;
  v_ant text := coalesce(current_setting('app.sistema', true), '');
begin
  select * into cfg from public.pedidos_config where id = 1;
  perform set_config('app.sistema', '1', true);
  update public.pedidos_oracao
     set telefone = null, status = 'nao_atendido',
         observacao = left(coalesce(observacao || E'\n', '') ||
                           'Encerrado automaticamente pelo prazo de guarda; telefone apagado.', 1000)
   where status = 'aberto'
     and criado_em < now() - make_interval(months => cfg.meses_guardar_abertos);
  get diagnostics n_anon = row_count;
  delete from public.pedidos_oracao
   where status <> 'aberto'
     and coalesce(atendido_em, criado_em) < now() - make_interval(months => cfg.meses_guardar_encerrados);
  get diagnostics n_apag = row_count;
  delete from public.pedidos_oracoes_log where quando < now() - interval '1 day';
  if n_anon + n_apag > 0 then
    perform public.registrar_auditoria('pedidos_oracao', 'limpeza_prazo', null, null,
      jsonb_build_object('encerrados_anonimizados', n_anon, 'apagados', n_apag));
  end if;
  perform set_config('app.sistema', v_ant, true);
  return n_apag;
end;
$$;

create or replace function public.limpar_pedidos_antigos()
returns int language plpgsql volatile security definer set search_path = public as $$
begin
  -- A rotina interna marca app.sistema = '1' (contrato do agente C para exclusões em lote).
  if not public.is_admin() then raise exception 'sem permissão'; end if;
  return public._limpar_pedidos_sistema();
end;
$$;

-- Agenda diária (03h40 UTC = 00h40 em Brasília), só se o pg_cron existir (mesmo padrão das recorrências)
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'limpar_pedidos';
    perform cron.schedule('limpar_pedidos', '40 3 * * *', 'select public._limpar_pedidos_sistema()');
  end if;
exception when others then null;
end $$;

-- ---------- 10) Permissões ----------
-- Envio direto na tabela (versões antigas do app): só as colunas do formulário.
-- versao_politica continua aceita (apps antigos enviam), mas o servidor sobrescreve.
revoke all on public.pedidos_oracao from anon, authenticated;
grant insert (nome, telefone, motivo, por_quem, pedido, publico, urgente, consentiu, versao_politica,
              anonimo, quer_contato)
  on public.pedidos_oracao to anon, authenticated;
-- Liderança: lê tudo MENOS o telefone (que só sai por abrir_contato, com registro) e o hash de origem.
grant select (id, nome, motivo, por_quem, pedido, publico, urgente, status, atendido_por, atendido_em,
              observacao, orando, criado_em, consentiu, consentimento_em, versao_politica, aprovado_mural,
              anonimo, quer_contato, codigo, tem_telefone)
  on public.pedidos_oracao to authenticated;
grant update (status, atendido_por, atendido_em, observacao, publico, aprovado_mural)
  on public.pedidos_oracao to authenticated;
grant delete on public.pedidos_oracao to authenticated;

revoke execute on function public._origem_hash(), public.limitar_pedidos(), public.pedidos_um_por_comando(),
  public.pedidos_proteger_update(), public._limpar_pedidos_sistema(),
  public._inserir_pedido(text, text, text, text, text, boolean, boolean, boolean, boolean, boolean),
  public.inserir_pedido_verificado(text, text, text, text, text, boolean, boolean, boolean, boolean, boolean, text)
  from anon, authenticated, public;
grant execute on function
  public.inserir_pedido_verificado(text, text, text, text, text, boolean, boolean, boolean, boolean, boolean, text)
  to service_role;
revoke execute on function public.pedidos_publicos(), public.orar_por_token(uuid),
  public.enviar_pedido(text, text, text, text, text, boolean, boolean, boolean, boolean, boolean),
  public.abrir_contato(bigint), public.limpar_pedidos_antigos() from public;
grant execute on function public.pedidos_publicos(), public.orar_por_token(uuid),
  public.enviar_pedido(text, text, text, text, text, boolean, boolean, boolean, boolean, boolean)
  to anon, authenticated;
revoke execute on function public.abrir_contato(bigint), public.limpar_pedidos_antigos() from anon;
grant execute on function public.abrir_contato(bigint), public.limpar_pedidos_antigos() to authenticated;
