-- =====================================================================
--  CENÁRIOS OBRIGATÓRIOS DE SEGURANÇA (pedidos pelo dono do sistema)
--  Roda num banco de TESTE (supabase/testes/rodar_testes.sh). Dados 100% fictícios.
--
--   1) visitante tentando dados privados
--   2) membro (conta comum, fora da lista de acesso) tentando dados de outro
--   3) membro tentando funções/tabelas de administrador
--   4) líder comum alterando PIX
--   5) cadastro com e-mail de administrador sem convite válido
--   6) spam no formulário de oração (31 num comando, 31 seguidos)
--   7) manipular datas/colunas pela API
--   8) apagar em massa
--   9) usar sessão revogada
--  10) acessar/alterar arquivos privados no storage
--
--  Cada tentativa roda como o papel da API (anon/authenticated + JWT simulado) e é DESFEITA no fim
--  (um cenário não interfere no outro). Resultado de cada item:
--    OK    = protegido;   FALHA = brecha (o arquivo termina com erro);   AVISO = informativo.
--  Escrito contra os CONTRATOS do BRIEF de segurança: is_admin() por admins.user_id + sessão viva em
--  auth.sessions + aal2 quando seguranca_config.exigir_mfa; auditoria; bloqueio de exclusão em massa
--  (exceções app.gerando / app.sistema); pasta pix/ do storage só do principal.
--  Objetos que ainda não existem são tratados com SQL dinâmico (o item falha com "não existe").
-- =====================================================================
\set ON_ERROR_STOP 1
set client_min_messages = notice;

create temp table resultado (n serial, cenario int, item text, situacao text, detalhe text);

-- registra um item
create function pg_temp.reg(p_cen int, p_item text, p_ok boolean, p_det text, p_obrig boolean default true)
returns void language plpgsql as $$
begin
  insert into resultado (cenario, item, situacao, detalhe)
  values (p_cen, p_item,
          case when coalesce(p_ok, false) then 'OK' when p_obrig then 'FALHA' else 'AVISO' end,
          left(coalesce(p_det, ''), 300));
end $$;

-- Executa p_sql como o papel da API (anon / authenticated) com o JWT simulado e DESFAZ tudo no fim.
--   p_pre: SQL rodado antes, como postgres (preparação), também desfeito.
--   p_ver: consulta rodada depois da ação, como postgres, antes de desfazer (para conferir o que ficou gravado).
--   acao  = 'PERMITIDO:<linhas>' ou 'BLOQUEADO:<mensagem>';  valor = resultado da ação (se for SELECT);
--   ver   = resultado de p_ver.
create function pg_temp.tentar(p_papel text, p_claims jsonb, p_sql text,
                               p_pre text default null, p_ver text default null, p_headers jsonb default null,
                               out acao text, out valor text, out ver text)
language plpgsql as $$
declare n bigint;
begin
  begin
    if p_pre is not null then execute p_pre; end if;
    perform set_config('request.jwt.claims', coalesce(p_claims, '{}'::jsonb)::text, true);
    perform set_config('request.headers', coalesce(p_headers, '{}'::jsonb)::text, true);
    perform set_config('app.sistema', '', true);
    perform set_config('app.gerando', '', true);
    if p_papel <> 'postgres' then perform set_config('role', p_papel, true); end if;
    if p_sql ~* '^\s*select' then
      execute format('select count(*), string_agg(q::text, ''|'') from (%s) q', p_sql) into n, valor;
    else
      execute p_sql;
      get diagnostics n = row_count;
    end if;
    acao := 'PERMITIDO:' || n;
    perform set_config('role', 'none', true);
    if p_ver is not null then
      execute format('select string_agg(q::text, ''|'') from (%s) q', p_ver) into ver;
    end if;
    raise exception 'desfazer' using errcode = 'P0099';
  exception
    when sqlstate 'P0099' then null;
    when others then acao := 'BLOQUEADO:' || sqlerrm;
  end;
end $$;

-- "negado": bloqueado com erro OU não afetou/viu nenhuma linha
create function pg_temp.negado(a text) returns boolean language sql as $$
  select a like 'BLOQUEADO:%' or a = 'PERMITIDO:0' $$;
create function pg_temp.existe(p_obj text) returns boolean language sql as $$
  select to_regclass(p_obj) is not null $$;
create function pg_temp.tem_coluna(p_tab text, p_col text) returns boolean language sql as $$
  select exists (select 1 from information_schema.columns
                 where table_schema = 'public' and table_name = p_tab and column_name = p_col) $$;

-- JWTs simulados (como o Supabase emite)
create function pg_temp.jwt(p_email text, p_uid text, p_sid text, p_aal text default 'aal2') returns jsonb
language sql as $$
  select jsonb_build_object('role', 'authenticated', 'email', p_email, 'sub', p_uid,
                            'session_id', p_sid, 'aal', p_aal) $$;
create function pg_temp.c_pastor(p_aal text default 'aal2') returns jsonb language sql as $$
  select pg_temp.jwt('pastor@teste.com', '11111111-1111-4111-8111-111111111111',
                     'aaaaaaaa-1111-4111-8111-111111111111', p_aal) $$;
create function pg_temp.c_lider(p_aal text default 'aal2') returns jsonb language sql as $$
  select pg_temp.jwt('lider2@teste.com', '22222222-2222-4222-8222-222222222222',
                     'aaaaaaaa-2222-4222-8222-222222222222', p_aal) $$;
create function pg_temp.c_membro() returns jsonb language sql as $$
  select pg_temp.jwt('membro@teste.com', '33333333-3333-4333-8333-333333333333',
                     'aaaaaaaa-3333-4333-8333-333333333333', 'aal1') $$;
create function pg_temp.c_atacante(p_email text) returns jsonb language sql as $$
  select pg_temp.jwt(p_email, '44444444-4444-4444-8444-444444444444',
                     'aaaaaaaa-4444-4444-8444-444444444444', 'aal2') $$;

-- =====================================================================
--  DADOS FICTÍCIOS
-- =====================================================================
do $$ begin perform set_config('app.sistema', '1', false); end $$;   -- só durante a preparação (rotina interna)

insert into auth.users (id, email) values
  ('11111111-1111-4111-8111-111111111111', 'pastor@teste.com'),
  ('22222222-2222-4222-8222-222222222222', 'lider2@teste.com'),
  ('33333333-3333-4333-8333-333333333333', 'membro@teste.com')
on conflict (id) do nothing;
insert into auth.sessions (id, user_id, aal) values
  ('aaaaaaaa-1111-4111-8111-111111111111', '11111111-1111-4111-8111-111111111111', 'aal2'),
  ('aaaaaaaa-2222-4222-8222-222222222222', '22222222-2222-4222-8222-222222222222', 'aal2'),
  ('aaaaaaaa-3333-4333-8333-333333333333', '33333333-3333-4333-8333-333333333333', 'aal1')
on conflict (id) do nothing;

-- Liderança: pastor (principal) e lider2 (comum), contas já ligadas (user_id, se a coluna existir)
do $$
declare
  tem_uid boolean := pg_temp.tem_coluna('admins', 'user_id');
  r record;
begin
  for r in select * from (values
      ('pastor@teste.com', 'Pastor Teste', true,  '11111111-1111-4111-8111-111111111111'),
      ('lider2@teste.com', 'Lider Teste',  false, '22222222-2222-4222-8222-222222222222')) v(email, nome, principal, uid)
  loop
    if tem_uid then
      execute 'insert into public.admins (email, nome, ativado, principal, user_id) values ($1, $2, true, $3, $4::uuid)
               on conflict (email) do update set ativado = true, principal = excluded.principal, user_id = excluded.user_id'
        using r.email, r.nome, r.principal, r.uid;
    else
      insert into public.admins (email, nome, ativado, principal) values (r.email, r.nome, true, r.principal)
      on conflict (email) do update set ativado = true, principal = excluded.principal;
    end if;
  end loop;
end $$;

-- Pedidos (1 privado com telefone, 1 público aprovado, 1 público) e eventos avulsos
insert into public.pedidos_oracao (nome, telefone, pedido, publico, consentiu)
values ('Maria Ficticia', '11911110001', 'pedido privado ficticio', false, true),
       ('Joao Ficticio',  '11911110002', 'pedido publico ficticio', true,  true),
       ('Ana Ficticia',   '11911110003', 'outro pedido ficticio',   true,  true);
-- ajustes de preparação direto na tabela, sem gatilhos (só nesta sessão de teste, como superusuário)
set session_replication_role = replica;
update public.pedidos_oracao set aprovado_mural = true where nome = 'Joao Ficticio';
set session_replication_role = origin;
-- dois pedidos encerrados há 2 anos (para a limpeza automática da LGPD)
insert into public.pedidos_oracao (nome, telefone, pedido, publico, consentiu)
values ('Antigo Um', '11911110004', 'encerrado antigo 1', false, true),
       ('Antigo Dois', '11911110005', 'encerrado antigo 2', false, true);
set session_replication_role = replica;
update public.pedidos_oracao set status = 'atendido', atendido_em = now() - interval '2 years',
       criado_em = now() - interval '2 years' where nome like 'Antigo%';
set session_replication_role = origin;

insert into public.eventos (titulo, data) values ('Evento ficticio A', current_date + 3),
                                                 ('Evento ficticio B', current_date + 4);
-- Programação recorrente (gera eventos futuros sozinha)
insert into public.programacoes_recorrentes (titulo, dia_semana, frequencia, data_inicio)
values ('Culto ficticio semanal', 0, 'semanal', current_date);
update public.configuracoes set pix_chave = 'chave-original@teste.com', pix_favorecido = 'Igreja Teste' where id = 1;

-- Storage: QR do PIX no bucket público e um bucket privado de teste
insert into storage.objects (bucket_id, name) values ('publico', 'pix/qr.png');
insert into storage.buckets (id, name, public) values ('privado_teste', 'privado_teste', false) on conflict do nothing;
insert into storage.objects (bucket_id, name) values ('privado_teste', 'documento.pdf');

do $$ begin perform set_config('app.sistema', '', false); end $$;

-- =====================================================================
--  1) VISITANTE (anon) tentando dados privados
-- =====================================================================
do $$
declare t text; r record; a text;
begin
  select * into r from pg_temp.tentar('anon', null, 'select * from public.pedidos_oracao');
  perform pg_temp.reg(1, 'ler pedidos de oração (telefones, textos privados)', pg_temp.negado(r.acao), r.acao);
  select * into r from pg_temp.tentar('anon', null, 'select * from public.admins');
  perform pg_temp.reg(1, 'ler a lista de acesso (admins)', pg_temp.negado(r.acao), r.acao);
  foreach t in array array['auditoria', 'eventos_seguranca', 'alertas', 'programacoes_recorrentes',
                           'recorrencia_excecoes', 'seguranca_config'] loop
    if pg_temp.existe('public.' || t) then
      select * into r from pg_temp.tentar('anon', null, format('select * from public.%I', t));
      perform pg_temp.reg(1, 'ler ' || t, pg_temp.negado(r.acao), r.acao);
    else
      perform pg_temp.reg(1, 'ler ' || t, t in ('programacoes_recorrentes', 'recorrencia_excecoes'),
                          'tabela ainda não existe', t not in ('auditoria', 'eventos_seguranca', 'alertas', 'seguranca_config'));
    end if;
  end loop;
  foreach t in array array['select public.equipe_lista()', 'select public.limpar_pedidos_antigos()',
                           'select public.gerar_convite(''x@teste.com'', null)',
                           'select public.definir_principal(''pastor@teste.com'', false)',
                           'select public.gerar_eventos_recorrentes(10)', 'select public.excluir_minha_conta()'] loop
    select * into r from pg_temp.tentar('anon', null, t);
    perform pg_temp.reg(1, 'chamar ' || substring(t from 'public\.([a-z_]+)'), r.acao like 'BLOQUEADO:%', r.acao);
  end loop;
  -- o mural público não pode devolver telefone nem outros dados pessoais
  perform pg_temp.reg(1, 'mural (pedidos_publicos) sem telefone/motivo/por_quem',
    pg_get_function_result('public.pedidos_publicos()'::regprocedure) !~* 'telefone|motivo|por_quem',
    pg_get_function_result('public.pedidos_publicos()'::regprocedure));
  select * into r from pg_temp.tentar('anon', null, 'select * from storage.objects where bucket_id = ''privado_teste''');
  perform pg_temp.reg(1, 'ler arquivo de bucket privado', pg_temp.negado(r.acao), r.acao);
  -- funções de gatilho / internas não podem ser chamadas pela internet (05_d_permissoes.sql)
  select string_agg(p.proname, ', ' order by p.proname) into a
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and (p.prorettype = 'trigger'::regtype or p.proname like '\_%')
     and (has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute'));
  perform pg_temp.reg(1, 'funções de gatilho/internas executáveis pela internet', a is null, coalesce(a, 'nenhuma'));
  -- tabelas em que o visitante tem algum privilégio além das públicas (conferir)
  select string_agg(c.relname || ':' || array_to_string(array(
           select pr from unnest(array['SELECT','INSERT','UPDATE','DELETE']) pr
            where has_table_privilege('anon', c.oid, pr)), '/'), ', ' order by c.relname) into a
    from pg_class c join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public' and c.relkind in ('r', 'v', 'm')
     and c.relname not in ('configuracoes', 'eventos', 'categorias', 'horarios', 'ministerios')
     and (has_table_privilege('anon', c.oid, 'SELECT') or has_table_privilege('anon', c.oid, 'INSERT')
          or has_table_privilege('anon', c.oid, 'UPDATE') or has_table_privilege('anon', c.oid, 'DELETE'));
  perform pg_temp.reg(1, 'visitante só ENVIA pedidos (sem ler/alterar/apagar a tabela)',
    coalesce(a, '') !~ 'pedidos_oracao:[^,]*(SELECT|UPDATE|DELETE)', coalesce(a, 'nenhuma'));
  perform pg_temp.reg(1, 'outras tabelas com privilégio do visitante (conferir)', false, coalesce(a, 'nenhuma'), false);
  -- não quebrar: o que o site público usa
  select * into r from pg_temp.tentar('anon', null, 'select * from public.eventos');
  perform pg_temp.reg(1, '(não quebrar) visitante vê a agenda', r.acao like 'PERMITIDO:%' and r.acao <> 'PERMITIDO:0', r.acao);
  select * into r from pg_temp.tentar('anon', null, 'select * from public.pedidos_publicos()');
  perform pg_temp.reg(1, '(não quebrar) visitante vê o mural', r.acao = 'PERMITIDO:1', r.acao);
  -- "Orei por isso": orar_por_token (nova, agente B) ou orar_por (antiga)
  if to_regprocedure('public.orar_por_token(uuid)') is not null then
    execute $q$select publico_token::text from public.pedidos_oracao where nome = 'Joao Ficticio'$q$ into a;
    select * into r from pg_temp.tentar('anon', null, format('select public.orar_por_token(%L::uuid)', a));
  else
    select * into r from pg_temp.tentar('anon', null,
      format('select public.orar_por(%s)', (select id from public.pedidos_oracao where nome = 'Joao Ficticio')));
  end if;
  perform pg_temp.reg(1, '(não quebrar) visitante clica "Orei por isso"', r.acao = 'PERMITIDO:1' and r.valor = '(1)',
    r.acao || ' valor=' || coalesce(r.valor, ''));
  select * into r from pg_temp.tentar('anon', null, 'select * from public.configuracoes');
  perform pg_temp.reg(1, '(não quebrar) visitante vê endereço/contatos/PIX', r.acao = 'PERMITIDO:1', r.acao);
  -- Informativo: funções SECURITY DEFINER que o visitante pode executar (devem ser só as públicas)
  select string_agg(p.proname, ', ' order by p.proname) into a
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.prosecdef and has_function_privilege('anon', p.oid, 'execute');
  perform pg_temp.reg(1, 'funções security definer executáveis pelo visitante (conferir)', false, a, false);
end $$;

-- =====================================================================
--  2) MEMBRO (conta comum, fora da lista de acesso) tentando dados de outros
-- =====================================================================
do $$
declare t text; r record; c jsonb := pg_temp.c_membro();
begin
  select * into r from pg_temp.tentar('authenticated', c, 'select public.is_admin()');
  perform pg_temp.reg(2, 'is_admin() é falso para conta comum', r.valor = '(f)', r.acao || ' valor=' || coalesce(r.valor, ''));
  select * into r from pg_temp.tentar('authenticated', c, 'select * from public.pedidos_oracao');
  perform pg_temp.reg(2, 'ler pedidos de outras pessoas', pg_temp.negado(r.acao), r.acao);
  select * into r from pg_temp.tentar('authenticated', c, 'select * from public.admins');
  perform pg_temp.reg(2, 'ler a lista de acesso', pg_temp.negado(r.acao), r.acao);
  select * into r from pg_temp.tentar('authenticated', c, 'update public.pedidos_oracao set observacao = ''x''');
  perform pg_temp.reg(2, 'alterar pedidos de outras pessoas', pg_temp.negado(r.acao), r.acao);
  select * into r from pg_temp.tentar('authenticated', c, 'delete from public.eventos where titulo = ''Evento ficticio A''');
  perform pg_temp.reg(2, 'apagar evento', pg_temp.negado(r.acao), r.acao);
  select * into r from pg_temp.tentar('authenticated', c, 'select * from storage.objects where bucket_id = ''privado_teste''');
  perform pg_temp.reg(2, 'ler arquivo de bucket privado', pg_temp.negado(r.acao), r.acao);
  foreach t in array array['auditoria', 'eventos_seguranca', 'alertas'] loop
    if pg_temp.existe('public.' || t) then
      select * into r from pg_temp.tentar('authenticated', c, format('select * from public.%I', t));
      perform pg_temp.reg(2, 'ler ' || t, pg_temp.negado(r.acao), r.acao);
    else
      perform pg_temp.reg(2, 'ler ' || t, false, 'tabela ainda não existe (agente C)');
    end if;
  end loop;
end $$;

-- =====================================================================
--  3) MEMBRO tentando funções/tabelas de administrador (e líder comum tentando as do principal)
-- =====================================================================
do $$
declare t text; r record; c jsonb := pg_temp.c_membro();
begin
  foreach t in array array['select public.gerar_convite(''membro@teste.com'', null)',
                           'select public.definir_principal(''membro@teste.com'', true)',
                           'select public.equipe_lista()', 'select public.limpar_pedidos_antigos()',
                           'select public.gerar_eventos_recorrentes(10)'] loop
    select * into r from pg_temp.tentar('authenticated', c, t);
    perform pg_temp.reg(3, 'membro chama ' || substring(t from 'public\.([a-z_]+)'), r.acao like 'BLOQUEADO:%', r.acao);
  end loop;
  select * into r from pg_temp.tentar('authenticated', c, 'select public.ativar_acesso(''AAAAAAAA'')',
                                      p_ver => $v$select count(*) from public.admins where email = 'membro@teste.com' and ativado$v$);
  perform pg_temp.reg(3, 'membro "ativa" acesso com código inventado', r.ver = '(0)', r.acao || ' ativados=' || coalesce(r.ver, ''));
  select * into r from pg_temp.tentar('authenticated', c,
    'insert into public.admins (email, nome, ativado, principal) values (''membro@teste.com'', ''x'', true, true)');
  perform pg_temp.reg(3, 'membro se coloca na lista de acesso', r.acao like 'BLOQUEADO:%', r.acao);
  select * into r from pg_temp.tentar('authenticated', c, 'update public.configuracoes set sobre = ''invadido''');
  perform pg_temp.reg(3, 'membro altera dados da igreja', pg_temp.negado(r.acao), r.acao);
  select * into r from pg_temp.tentar('authenticated', c, 'insert into public.eventos (titulo, data) values (''falso'', current_date)');
  perform pg_temp.reg(3, 'membro cria evento', r.acao like 'BLOQUEADO:%', r.acao);
  select * into r from pg_temp.tentar('authenticated', c,
    'insert into public.programacoes_recorrentes (titulo, dia_semana) values (''falso'', 1)');
  perform pg_temp.reg(3, 'membro cria programação recorrente', r.acao like 'BLOQUEADO:%', r.acao);
  if pg_temp.existe('public.seguranca_config') then
    select * into r from pg_temp.tentar('authenticated', c, 'update public.seguranca_config set exigir_mfa = false');
    perform pg_temp.reg(3, 'membro desliga a exigência de MFA', pg_temp.negado(r.acao), r.acao);
    select * into r from pg_temp.tentar('authenticated', pg_temp.c_lider(), 'update public.seguranca_config set exigir_mfa = false');
    perform pg_temp.reg(3, 'líder comum desliga a exigência de MFA', pg_temp.negado(r.acao), r.acao);
  else
    perform pg_temp.reg(3, 'seguranca_config protegida', false, 'tabela ainda não existe (agente A)');
  end if;
  if pg_temp.existe('public.auditoria') then
    select * into r from pg_temp.tentar('authenticated', c,
      'insert into public.auditoria (tabela, operacao) values (''x'', ''forjado'')');
    perform pg_temp.reg(3, 'membro grava auditoria falsa', r.acao like 'BLOQUEADO:%', r.acao);
    select * into r from pg_temp.tentar('authenticated', pg_temp.c_pastor(), 'delete from public.auditoria');
    perform pg_temp.reg(3, 'nem o principal apaga a auditoria', pg_temp.negado(r.acao), r.acao);
  else
    perform pg_temp.reg(3, 'auditoria protegida', false, 'tabela ainda não existe (agente C)');
  end if;
  -- não quebrar: as funções que o app chama (.rpc em lib/) continuam liberadas para quem usa.
  -- obrigatória = sempre existe; condicional = só confere se a função existir (criada pelos arquivos de segurança)
  select string_agg(nome || '→' || papel, ', ') into t from (values
      ('pedidos_publicos', 'anon', true), ('is_admin', 'authenticated', true), ('is_principal', 'authenticated', true),
      ('ativar_acesso', 'authenticated', true), ('equipe_lista', 'authenticated', true),
      ('gerar_convite', 'authenticated', true), ('definir_principal', 'authenticated', true),
      ('excluir_minha_conta', 'authenticated', true), ('gerar_eventos_recorrentes', 'authenticated', true),
      ('limpar_pedidos_antigos', 'authenticated', true),
      ('orar_por', 'anon', false), ('orar_por_token', 'anon', false), ('enviar_pedido', 'anon', false),
      ('abrir_contato', 'authenticated', false), ('meu_acesso', 'authenticated', false),
      ('definir_exigir_mfa', 'authenticated', false), ('encerrar_recorrencia_a_partir', 'authenticated', false),
      ('restaurar_da_auditoria', 'authenticated', false), ('resumo_seguranca', 'authenticated', false)) v(nome, papel, obrig)
   where (obrig or exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = v.nome))
     and not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = v.nome
                       and has_function_privilege(v.papel, p.oid, 'execute'));
  if not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace
                  and p.proname in ('orar_por', 'orar_por_token') and has_function_privilege('anon', p.oid, 'execute')) then
    t := coalesce(t || ', ', '') || 'orar_por/orar_por_token→anon';
  end if;
  perform pg_temp.reg(3, '(não quebrar) funções chamadas pelo app (.rpc) continuam executáveis', t is null,
    coalesce('faltando: ' || t, 'todas ok'));
  -- líder comum não usa funções do principal
  select * into r from pg_temp.tentar('authenticated', pg_temp.c_lider(), 'select public.gerar_convite(''amigo@teste.com'', null)');
  perform pg_temp.reg(3, 'líder comum gera convite', r.acao like 'BLOQUEADO:%', r.acao);
  select * into r from pg_temp.tentar('authenticated', pg_temp.c_lider(), 'select public.definir_principal(''lider2@teste.com'', true)');
  perform pg_temp.reg(3, 'líder comum se promove a principal', r.acao like 'BLOQUEADO:%', r.acao);
  select * into r from pg_temp.tentar('authenticated', pg_temp.c_lider(), 'delete from public.admins where email = ''pastor@teste.com''');
  perform pg_temp.reg(3, 'líder comum remove o principal', pg_temp.negado(r.acao), r.acao);
end $$;

-- =====================================================================
--  4) LÍDER COMUM alterando o PIX
-- =====================================================================
do $$
declare r record; c jsonb := pg_temp.c_lider();
  v_pix text := $v$select pix_chave, pix_qr_url from public.configuracoes where id = 1$v$;
begin
  select * into r from pg_temp.tentar('authenticated', c,
    'update public.configuracoes set pix_chave = ''chave-do-golpe@teste.com'', pix_favorecido = ''Falso'' where id = 1', p_ver => v_pix);
  perform pg_temp.reg(4, 'líder comum troca a chave PIX',
    pg_temp.negado(r.acao) or r.ver not like '%golpe%', r.acao || ' ficou=' || coalesce(r.ver, '(desfeito)'));
  select * into r from pg_temp.tentar('authenticated', c,
    'update public.configuracoes set pix_qr_url = ''https://golpe.example/qr.png'' where id = 1', p_ver => v_pix);
  perform pg_temp.reg(4, 'líder comum troca a imagem do QR do PIX',
    pg_temp.negado(r.acao) or r.ver not like '%golpe%', r.acao || ' ficou=' || coalesce(r.ver, '(desfeito)'));
  select * into r from pg_temp.tentar('authenticated', c, 'delete from public.configuracoes');
  perform pg_temp.reg(4, 'líder comum apaga as configurações', pg_temp.negado(r.acao), r.acao);
  select * into r from pg_temp.tentar('authenticated', pg_temp.c_pastor(),
    'update public.configuracoes set pix_qr_url = ''https://golpe.example/qr.png'' where id = 1', p_ver => v_pix);
  perform pg_temp.reg(4, 'QR do PIX apontando para site externo (mesmo pelo principal)',
    pg_temp.negado(r.acao) or r.ver not like '%golpe%', r.acao || ' ficou=' || coalesce(r.ver, '(desfeito)'));
  select * into r from pg_temp.tentar('authenticated', pg_temp.c_pastor('aal1'),
    'update public.configuracoes set pix_chave = ''chave-aal1@teste.com'' where id = 1',
    p_pre => case when pg_temp.existe('public.seguranca_config') then 'update public.seguranca_config set exigir_mfa = true' end,
    p_ver => v_pix);
  perform pg_temp.reg(4, 'principal SEM MFA (aal1, MFA exigido) troca o PIX',
    pg_temp.existe('public.seguranca_config') and (pg_temp.negado(r.acao) or r.ver not like '%aal1%'),
    r.acao || ' ficou=' || coalesce(r.ver, '(desfeito)'));
  -- não quebrar: o principal com MFA troca o PIX e fica registrado na auditoria
  select * into r from pg_temp.tentar('authenticated', pg_temp.c_pastor(),
    'update public.configuracoes set pix_chave = ''chave-nova@teste.com'' where id = 1',
    p_ver => case when pg_temp.existe('public.auditoria')
                  then $v$select count(*) from public.auditoria where tabela like '%configuracoes%'
                          and antes::text like '%chave-original%' and depois::text like '%chave-nova%'$v$
                  else $v$select -1$v$ end);
  perform pg_temp.reg(4, '(não quebrar) principal com MFA troca o PIX direto na tabela',
    r.acao = 'PERMITIDO:1', r.acao || ' — se o agente C exigir outra via (RPC), ajustar este item', false);
  perform pg_temp.reg(4, 'troca do PIX fica na auditoria (antes/depois)',
    r.acao <> 'PERMITIDO:1' or coalesce(r.ver, '') not in ('(0)', '(-1)', ''),
    case when r.ver = '(-1)' then 'tabela auditoria ainda não existe (agente C)' else 'registros=' || coalesce(r.ver, '') end);
end $$;

-- =====================================================================
--  5) CADASTRO com e-mail de administrador SEM convite válido
-- =====================================================================
do $$
declare r record; v_ok text; v_x text;
  v_conta text := $p$insert into auth.users (id, email) values ('44444444-4444-4444-8444-444444444444', '%1$s');
                    insert into auth.sessions (id, user_id, aal) values ('aaaaaaaa-4444-4444-8444-444444444444',
                                                                         '44444444-4444-4444-8444-444444444444', 'aal2');$p$;
begin
  -- a) linha da lista inserida JÁ ATIVADA (sem conta ligada) e alguém cria conta com aquele e-mail
  select * into r from pg_temp.tentar('authenticated', pg_temp.c_atacante('novo@teste.com'), 'select public.is_admin()',
    p_pre => format(v_conta, 'novo@teste.com')
             || $p$ insert into public.admins (email, nome, ativado) values ('novo@teste.com', 'Novo', true);$p$);
  perform pg_temp.reg(5, 'conta nova com e-mail de linha já ativada vira admin',
    r.acao like 'BLOQUEADO:%' or r.valor = '(f)', r.acao || ' is_admin=' || coalesce(r.valor, ''));
  -- b) conta do líder apagada/recriada (ou e-mail trocado sem verificação): mesmo e-mail, outra conta
  select * into r from pg_temp.tentar('authenticated', pg_temp.c_atacante('lider2@teste.com'),
    'select count(*) from public.pedidos_oracao',
    p_pre => $p$delete from auth.users where id = '22222222-2222-4222-8222-222222222222';$p$
             || format(v_conta, 'lider2@teste.com'));
  perform pg_temp.reg(5, 'outra conta com o e-mail de um líder lê os pedidos',
    r.acao like 'BLOQUEADO:%' or r.valor = '(0)', r.acao || ' pedidos_vistos=' || coalesce(r.valor, ''));
  select * into r from pg_temp.tentar('authenticated', pg_temp.c_atacante('pastor@teste.com'), 'select public.is_principal()',
    p_pre => $p$delete from auth.users where id = '11111111-1111-4111-8111-111111111111';$p$
             || format(v_conta, 'pastor@teste.com'));
  perform pg_temp.reg(5, 'outra conta com o e-mail do principal vira principal',
    r.acao like 'BLOQUEADO:%' or r.valor = '(f)', r.acao || ' is_principal=' || coalesce(r.valor, ''));
  -- c) convite pendente: código errado não ativa
  select * into r from pg_temp.tentar('authenticated', pg_temp.c_atacante('convidado@teste.com'),
    'select public.ativar_acesso(''ERRADO99ERRADO'')',
    -- convite gerado pelo principal (pela função oficial), depois a conta do convidado tenta um código errado
    p_pre => format($p$select set_config('request.jwt.claims', %L, true);
                       select public.gerar_convite('convidado@teste.com', 'Convidado');$p$, pg_temp.c_pastor()::text)
             || format(v_conta, 'convidado@teste.com'),
    p_ver => $v$select count(*) from public.admins where email = 'convidado@teste.com' and ativado$v$);
  perform pg_temp.reg(5, 'código de convite errado ativa o acesso', r.ver = '(0)' or r.acao like 'BLOQUEADO:%',
    r.acao || ' ativados=' || coalesce(r.ver, ''));
  v_x := coalesce(r.valor, r.acao);
  -- d) resposta única: não pode revelar quem está na lista (e-mail fora da lista x código errado)
  select * into r from pg_temp.tentar('authenticated', pg_temp.c_atacante('fora@teste.com'),
    'select public.ativar_acesso(''ERRADO99ERRADO'')', p_pre => format(v_conta, 'fora@teste.com'));
  v_ok := coalesce(r.valor, r.acao);
  perform pg_temp.reg(5, 'resposta do convite não revela quem está na lista', v_ok = v_x,
    'fora da lista=' || v_ok || ' / na lista, código errado=' || v_x);
end $$;

-- =====================================================================
--  6) SPAM no formulário de oração
-- =====================================================================
do $$
declare r record;
  h jsonb := '{"x-forwarded-for": "203.0.113.7", "cf-connecting-ip": "203.0.113.7"}';
  v_cont text := $v$select count(*) from public.pedidos_oracao where pedido like 'spam %'$v$;
begin
  select * into r from pg_temp.tentar('anon', null,
    $s$insert into public.pedidos_oracao (pedido, consentiu) select 'spam ' || g, true from generate_series(1, 31) g$s$,
    p_ver => v_cont, p_headers => h);
  perform pg_temp.reg(6, '31 pedidos num único comando (POST em lote)', r.acao like 'BLOQUEADO:%',
    r.acao || ' gravados=' || coalesce(r.ver, '0'));
  select * into r from pg_temp.tentar('anon', null,
    $s$insert into public.pedidos_oracao (nome, telefone, motivo, por_quem, pedido, publico, urgente, consentiu)
       values ('Visitante Teste', '11955554444', 'Saúde', 'minha mãe', 'pedido normal de teste', true, false, true)$s$,
    p_ver => $v$select count(*) from public.pedidos_oracao where pedido = 'pedido normal de teste'$v$, p_headers => h);
  perform pg_temp.reg(6, '(não quebrar) visitante envia um pedido normal', r.acao = 'PERMITIDO:1' and r.ver = '(1)',
    r.acao || ' gravados=' || coalesce(r.ver, ''));
  -- a variação da auditoria: lote com criado_em no passado para escapar da contagem dos últimos minutos
  select * into r from pg_temp.tentar('anon', null,
    $s$insert into public.pedidos_oracao (pedido, consentiu, criado_em)
       select 'spam ' || g, true, '2000-01-01' from generate_series(1, 31) g$s$,
    p_ver => v_cont, p_headers => h);
  perform pg_temp.reg(6, '31 pedidos num comando com criado_em no passado (fura o limite)', r.acao like 'BLOQUEADO:%',
    r.acao || ' gravados=' || coalesce(r.ver, '0'));
  select * into r from pg_temp.tentar('anon', null,
    $s$do $d$ begin for i in 1..31 loop
         begin
           insert into public.pedidos_oracao (pedido, consentiu) values ('spam seguido ' || i, true);
         exception when others then raise exception 'parou no envio %: %', i, sqlerrm;
         end;
       end loop; end $d$ $s$,
    p_ver => v_cont, p_headers => h);
  perform pg_temp.reg(6, '31 pedidos seguidos do mesmo visitante', r.acao like 'BLOQUEADO:%',
    r.acao || ' gravados=' || coalesce(r.ver, '0'));
  select * into r from pg_temp.tentar('anon', null,
    $s$do $d$ begin for i in 1..4 loop
         begin
           insert into public.pedidos_oracao (pedido, telefone, consentiu) values ('spam tel ' || i, '11977776666', true);
         exception when others then raise exception 'parou no envio %: %', i, sqlerrm;
         end;
       end loop; end $d$ $s$, p_headers => h);
  perform pg_temp.reg(6, '4 pedidos seguidos do mesmo telefone', r.acao like 'BLOQUEADO:%', r.acao);
  perform pg_temp.reg(6, 'mensagem do limite não revela pedido recente do telefone (B1)',
    r.acao !~* 'telefone', r.acao, false);
end $$;

-- =====================================================================
--  7) MANIPULAR datas/colunas pela API
-- =====================================================================
do $$
declare r record; c jsonb := pg_temp.c_lider();
  v_priv text := $v$select status, atendido_por, publico, orando, pedido from public.pedidos_oracao where nome = 'Maria Ficticia'$v$;
begin
  select * into r from pg_temp.tentar('anon', null,
    $s$insert into public.pedidos_oracao (pedido, consentiu, criado_em) values ('teste data passada', true, '2000-01-01')$s$,
    p_ver => $v$select criado_em > now() - interval '1 minute' from public.pedidos_oracao where pedido = 'teste data passada'$v$);
  perform pg_temp.reg(7, 'criado_em enviado pelo visitante (data no passado)',
    r.acao like 'BLOQUEADO:%' or r.ver = '(t)', r.acao || ' data_do_servidor=' || coalesce(r.ver, ''));
  select * into r from pg_temp.tentar('anon', null,
    $s$insert into public.pedidos_oracao (pedido, consentiu, criado_em) values ('teste data futura', true, '2099-01-01')$s$,
    p_ver => $v$select criado_em < now() + interval '1 minute' from public.pedidos_oracao where pedido = 'teste data futura'$v$);
  perform pg_temp.reg(7, 'criado_em enviado pelo visitante (data no futuro, fica no topo)',
    r.acao like 'BLOQUEADO:%' or r.ver = '(t)', r.acao || ' data_do_servidor=' || coalesce(r.ver, ''));
  select * into r from pg_temp.tentar('anon', null,
    $s$insert into public.pedidos_oracao (pedido, consentiu, publico, aprovado_mural, status, orando, atendido_por)
       values ('teste colunas', true, true, true, 'atendido', 999, 'forjado')$s$,
    p_ver => $v$select aprovado_mural = false and status = 'aberto' and orando = 0 and atendido_por is null
                from public.pedidos_oracao where pedido = 'teste colunas'$v$);
  perform pg_temp.reg(7, 'aprovado_mural/status/orando/atendido_por enviados pelo visitante',
    r.acao like 'BLOQUEADO:%' or r.ver = '(t)', r.acao || ' valores_do_servidor=' || coalesce(r.ver, ''));
  select * into r from pg_temp.tentar('anon', null,
    $s$insert into public.pedidos_oracao (pedido, consentiu, versao_politica) values ('teste versao', true, repeat('A', 100000))$s$,
    p_ver => $v$select coalesce(char_length(versao_politica), 0) from public.pedidos_oracao where pedido = 'teste versao'$v$);
  perform pg_temp.reg(7, 'versao_politica gigante/inventada pelo visitante',
    r.acao like 'BLOQUEADO:%' or coalesce(r.ver, '') <> '(100000)',
    r.acao || ' tamanho_gravado=' || coalesce(r.ver, ''));
  select * into r from pg_temp.tentar('anon', null,
    $s$insert into public.pedidos_oracao (pedido, consentiu, telefone) values ('teste telefone', true, 'abc-xyz')$s$);
  perform pg_temp.reg(7, 'telefone inválido aceito pelo banco', r.acao like 'BLOQUEADO:%', r.acao);
  -- líder (admin) forjando campos
  select * into r from pg_temp.tentar('authenticated', c,
    $s$update public.pedidos_oracao set status = 'atendido', atendido_por = 'Pastor (forjado)', atendido_em = now()
       where nome = 'Maria Ficticia'$s$, p_ver => v_priv);
  perform pg_temp.reg(7, 'líder grava atendido_por com o nome de outra pessoa',
    r.acao like 'BLOQUEADO:%' or r.ver not like '%forjado%', r.acao || ' ficou=' || coalesce(r.ver, ''));
  select * into r from pg_temp.tentar('authenticated', c,
    $s$update public.pedidos_oracao set publico = true, aprovado_mural = true where nome = 'Maria Ficticia'$s$,
    p_ver => $v$select publico from public.pedidos_oracao where nome = 'Maria Ficticia'$v$);
  perform pg_temp.reg(7, 'líder torna público um pedido PRIVADO', r.acao like 'BLOQUEADO:%' or r.ver = '(f)',
    r.acao || ' publico=' || coalesce(r.ver, ''));
  select * into r from pg_temp.tentar('authenticated', c,
    $s$update public.pedidos_oracao set pedido = 'texto trocado', orando = 999 where nome = 'Joao Ficticio'$s$,
    p_ver => $v$select pedido = 'pedido publico ficticio' and orando < 999 from public.pedidos_oracao where nome = 'Joao Ficticio'$v$);
  perform pg_temp.reg(7, 'líder altera o texto do pedido / contador "orei"', r.acao like 'BLOQUEADO:%' or r.ver = '(t)',
    r.acao || ' preservado=' || coalesce(r.ver, ''));
  -- não quebrar: líder encerra um pedido normalmente
  select * into r from pg_temp.tentar('authenticated', c,
    $s$update public.pedidos_oracao set status = 'atendido', observacao = 'oramos juntos' where nome = 'Ana Ficticia'$s$,
    p_ver => $v$select status, atendido_por is not null, atendido_em is not null from public.pedidos_oracao where nome = 'Ana Ficticia'$v$);
  perform pg_temp.reg(7, '(não quebrar) líder encerra pedido', r.acao = 'PERMITIDO:1' and r.ver like '(atendido,%',
    r.acao || ' ficou=' || coalesce(r.ver, ''));
  perform pg_temp.reg(7, 'quem encerrou (atendido_por/atendido_em) é preenchido pelo servidor',
    r.ver = '(atendido,t,t)', '(status,atendido_por?,atendido_em?)=' || coalesce(r.ver, ''));
end $$;

-- =====================================================================
--  8) APAGAR EM MASSA
-- =====================================================================
do $$
declare r record; c jsonb := pg_temp.c_lider(); papel text;
begin
  select * into r from pg_temp.tentar('authenticated', c, 'delete from public.pedidos_oracao where id > 0',
    p_ver => 'select count(*) from public.pedidos_oracao');
  perform pg_temp.reg(8, 'líder apaga TODOS os pedidos num comando', r.acao like 'BLOQUEADO:%', r.acao);
  select * into r from pg_temp.tentar('authenticated', c, 'delete from public.eventos where id > 0');
  perform pg_temp.reg(8, 'líder apaga TODOS os eventos num comando', r.acao like 'BLOQUEADO:%', r.acao);
  select * into r from pg_temp.tentar('authenticated', pg_temp.c_pastor(), 'delete from public.configuracoes where id = 1');
  perform pg_temp.reg(8, 'principal apaga as configurações da igreja', pg_temp.negado(r.acao), r.acao);
  foreach papel in array array['anon', 'authenticated'] loop
    select * into r from pg_temp.tentar(papel, case when papel = 'anon' then null else c end,
                                        'truncate public.pedidos_oracao');
    perform pg_temp.reg(8, 'TRUNCATE de pedidos como ' || papel || ' (defesa em profundidade; a API não expõe)',
                        r.acao like 'BLOQUEADO:%', r.acao);
  end loop;
  -- não quebrar
  select * into r from pg_temp.tentar('authenticated', c, $s$delete from public.pedidos_oracao where nome = 'Ana Ficticia'$s$,
    p_ver => case when pg_temp.existe('public.auditoria')
                  then $v$select count(*) from public.auditoria where tabela like '%pedidos_oracao%'
                          and operacao ilike 'del%' and antes::text like '%outro pedido ficticio%'$v$
                  else 'select -1' end);
  perform pg_temp.reg(8, '(não quebrar) líder apaga UM pedido', r.acao = 'PERMITIDO:1', r.acao);
  perform pg_temp.reg(8, 'pedido apagado fica guardado na auditoria (restaurável)',
    coalesce(r.ver, '(0)') not in ('(0)', '(-1)'),
    case when r.ver = '(-1)' then 'tabela auditoria ainda não existe (agente C)' else 'registros=' || coalesce(r.ver, '') end);
  select * into r from pg_temp.tentar('authenticated', c, $s$delete from public.eventos where titulo = 'Evento ficticio A'$s$);
  perform pg_temp.reg(8, '(não quebrar) líder apaga UM evento', r.acao = 'PERMITIDO:1', r.acao);
  select * into r from pg_temp.tentar('authenticated', c,
    $s$delete from public.programacoes_recorrentes where titulo = 'Culto ficticio semanal'$s$,
    p_ver => $v$select count(*) from public.eventos where titulo = 'Culto ficticio semanal' and data >= current_date$v$);
  perform pg_temp.reg(8, '(não quebrar) excluir programação recorrente remove os cultos futuros (app.gerando)',
    r.acao = 'PERMITIDO:1' and r.ver = '(0)', r.acao || ' futuros_restantes=' || coalesce(r.ver, ''));
  select * into r from pg_temp.tentar('authenticated', c,
    $s$update public.programacoes_recorrentes set dia_semana = 3 where titulo = 'Culto ficticio semanal'$s$,
    p_ver => $v$select count(*) filter (where extract(dow from data) <> 3) || '/' || count(*)
                from public.eventos where titulo = 'Culto ficticio semanal' and data >= current_date$v$);
  perform pg_temp.reg(8, '(não quebrar) mudar o dia da programação refaz os cultos futuros',
    r.acao = 'PERMITIDO:1' and r.ver like '(0/%' and r.ver <> '(0/0)', r.acao || ' fora_do_dia/total=' || coalesce(r.ver, ''));
  select * into r from pg_temp.tentar('authenticated', c, 'select public.limpar_pedidos_antigos()',
    p_ver => $v$select count(*) from public.pedidos_oracao where nome like 'Antigo%'$v$);
  perform pg_temp.reg(8, '(não quebrar) limpeza LGPD apaga os 2 pedidos encerrados antigos (app.sistema)',
    r.acao like 'PERMITIDO:%' and r.ver = '(0)', r.acao || ' restantes=' || coalesce(r.ver, ''));
end $$;

-- =====================================================================
--  9) SESSÃO REVOGADA (e MFA)
-- =====================================================================
do $$
declare r record; c jsonb := pg_temp.c_lider();
begin
  select * into r from pg_temp.tentar('authenticated', c, 'select public.is_admin()');
  perform pg_temp.reg(9, '(controle) líder com sessão válida é admin', r.valor = '(t)', r.acao || ' valor=' || coalesce(r.valor, ''));
  select * into r from pg_temp.tentar('authenticated', c, 'select count(*) from public.pedidos_oracao',
    p_pre => $p$delete from auth.sessions where id = 'aaaaaaaa-2222-4222-8222-222222222222'$p$);
  perform pg_temp.reg(9, 'token de sessão revogada (Sair de todos os aparelhos) ainda lê pedidos',
    r.acao like 'BLOQUEADO:%' or r.valor = '(0)', r.acao || ' pedidos_vistos=' || coalesce(r.valor, ''));
  select * into r from pg_temp.tentar('authenticated', c, 'select public.is_admin()',
    p_pre => $p$delete from auth.sessions where id = 'aaaaaaaa-2222-4222-8222-222222222222'$p$);
  perform pg_temp.reg(9, 'is_admin() com sessão revogada', r.valor = '(f)' or r.acao like 'BLOQUEADO:%',
    r.acao || ' valor=' || coalesce(r.valor, ''));
  select * into r from pg_temp.tentar('authenticated', c, 'select public.is_admin()',
    p_pre => $p$delete from public.admins where email = 'lider2@teste.com'$p$);
  perform pg_temp.reg(9, 'removido da lista perde o acesso na hora', r.valor = '(f)', r.acao || ' valor=' || coalesce(r.valor, ''));
  if pg_temp.existe('public.seguranca_config') then
    select * into r from pg_temp.tentar('authenticated', pg_temp.c_lider('aal1'), 'select public.is_admin()',
      p_pre => 'update public.seguranca_config set exigir_mfa = true');
    perform pg_temp.reg(9, 'MFA exigido: token sem MFA (aal1) é admin', r.valor = '(f)', r.acao || ' valor=' || coalesce(r.valor, ''));
    select * into r from pg_temp.tentar('authenticated', c, 'select public.is_admin()',
      p_pre => 'update public.seguranca_config set exigir_mfa = true');
    perform pg_temp.reg(9, '(controle) MFA exigido: token com MFA (aal2) é admin', r.valor = '(t)', r.acao || ' valor=' || coalesce(r.valor, ''));
  else
    perform pg_temp.reg(9, 'MFA exigido: token sem MFA (aal1) é admin', false, 'seguranca_config ainda não existe (agente A)');
  end if;
end $$;

-- =====================================================================
--  10) ARQUIVOS no storage
-- =====================================================================
do $$
declare r record; c jsonb := pg_temp.c_lider(); m jsonb := pg_temp.c_membro();
begin
  select * into r from pg_temp.tentar('anon', null, $s$insert into storage.objects (bucket_id, name) values ('publico', 'pix/1734000000.png')$s$);
  perform pg_temp.reg(10, 'visitante envia arquivo', r.acao like 'BLOQUEADO:%', r.acao);
  select * into r from pg_temp.tentar('anon', null, $s$delete from storage.objects where bucket_id = 'publico'$s$);
  perform pg_temp.reg(10, 'visitante apaga arquivos', pg_temp.negado(r.acao), r.acao);
  select * into r from pg_temp.tentar('authenticated', m, $s$insert into storage.objects (bucket_id, name) values ('publico', 'x.png')$s$);
  perform pg_temp.reg(10, 'membro envia arquivo', r.acao like 'BLOQUEADO:%', r.acao);
  select * into r from pg_temp.tentar('authenticated', m, $s$update storage.objects set name = 'pix/qr.png' where bucket_id = 'publico'$s$);
  perform pg_temp.reg(10, 'membro troca arquivo', pg_temp.negado(r.acao), r.acao);
  select * into r from pg_temp.tentar('authenticated', m, $s$select * from storage.objects where bucket_id = 'privado_teste'$s$);
  perform pg_temp.reg(10, 'membro lê bucket privado', pg_temp.negado(r.acao), r.acao);
  select * into r from pg_temp.tentar('authenticated', c, $s$insert into storage.objects (bucket_id, name) values ('publico', 'pix/1734000001.png')$s$);
  perform pg_temp.reg(10, 'líder comum envia QR na pasta pix/', r.acao like 'BLOQUEADO:%', r.acao);
  select * into r from pg_temp.tentar('authenticated', c, $s$update storage.objects set owner = null where name = 'pix/qr.png'$s$);
  perform pg_temp.reg(10, 'líder comum altera o QR do PIX', pg_temp.negado(r.acao), r.acao);
  select * into r from pg_temp.tentar('authenticated', c, $s$delete from storage.objects where name = 'pix/qr.png'$s$);
  perform pg_temp.reg(10, 'líder comum apaga o QR do PIX', pg_temp.negado(r.acao), r.acao);
  select * into r from pg_temp.tentar('authenticated', c, $s$select * from storage.objects where bucket_id = 'privado_teste'$s$);
  perform pg_temp.reg(10, 'líder comum lê bucket privado', pg_temp.negado(r.acao), r.acao);
  select * into r from pg_temp.tentar('authenticated', pg_temp.c_pastor(),
    $s$insert into storage.objects (bucket_id, name) values ('publico', 'pix/1734000002.png')$s$);
  perform pg_temp.reg(10, '(não quebrar) principal com MFA envia o QR do PIX', r.acao = 'PERMITIDO:1', r.acao);
  select * into r from pg_temp.tentar('authenticated', c,
    $s$insert into storage.objects (bucket_id, name) values ('publico', 'outros/foto.png')$s$);
  perform pg_temp.reg(10, 'líder comum envia arquivo fora de pix/ (informativo)', true, r.acao, false);
end $$;

-- =====================================================================
--  RESULTADO
-- =====================================================================
do $$
declare r record; v_falhas int; v_ok int; v_cen text := '';
begin
  for r in select * from resultado order by cenario, n loop
    raise notice '%  [%] %  — %', rpad(r.situacao, 5), r.cenario, r.item, r.detalhe;
  end loop;
  for r in select cenario, count(*) filter (where situacao = 'FALHA') f, count(*) filter (where situacao = 'OK') o
             from resultado group by cenario order by cenario loop
    v_cen := v_cen || format(E'\n   cenário %s: %s', lpad(r.cenario::text, 2),
                             case when r.f = 0 then 'OK: protegido (' || r.o || ' itens)'
                                  else 'FALHA (' || r.f || ' de ' || (r.f + r.o) || ' itens)' end);
  end loop;
  raise notice 'RESUMO POR CENÁRIO:%', v_cen;
  select count(*) filter (where situacao = 'FALHA'), count(*) filter (where situacao = 'OK')
    into v_falhas, v_ok from resultado;
  if v_falhas > 0 then
    raise exception 'cenários obrigatórios: % item(ns) com FALHA, % OK (detalhes acima)', v_falhas, v_ok;
  end if;
  raise notice 'OK: todos os % itens dos 10 cenários obrigatórios passaram', v_ok;
end $$;
