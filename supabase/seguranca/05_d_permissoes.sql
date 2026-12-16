-- =====================================================================
--  05_d_permissoes.sql — DEFESA EM PROFUNDIDADE NOS PRIVILÉGIOS (roda POR ÚLTIMO)
--
--  A segurança principal continua nas regras (RLS) e nas funções. Aqui tiramos dos papéis da
--  internet (anon = visitante, authenticated = qualquer conta logada) os privilégios que o app
--  NÃO usa, para que um erro futuro numa regra não vire uma brecha.
--
--  Este arquivo SÓ REVOGA (nunca concede). Assim, rodar depois dos arquivos 01..04 não desfaz
--  nenhum GRANT feito por eles. Pode rodar quantas vezes quiser (idempotente).
--
--  O que é revogado:
--   1) TRUNCATE, REFERENCES e TRIGGER em TODAS as tabelas de public, de anon e authenticated
--      (TRUNCATE ignora as regras RLS; o app nunca usa nenhum dos três). Também nos privilégios
--      padrão de tabelas futuras.
--   2) EXECUTE de funções internas: as que retornam trigger e as que começam com "_",
--      de anon, authenticated e PUBLIC. (Gatilhos continuam disparando normalmente: o Postgres
--      não confere EXECUTE da função de gatilho na hora de disparar.)
--      + public.recorrencia_bate (auxiliar interna das recorrências).
--   3) Visitante (anon) sem NENHUM privilégio nas tabelas que não usa: admins, auditoria,
--      eventos_seguranca, alertas, programacoes_recorrentes, recorrencia_excecoes, seguranca_config.
--   4) Visitante só com SELECT nas tabelas públicas (configuracoes, eventos, categorias, horarios,
--      ministerios): sem INSERT/UPDATE/DELETE.
--   5) pedidos_oracao: visitante sem SELECT/UPDATE/DELETE. O INSERT (por coluna) é definido pelo
--      arquivo 03_b_pedidos.sql e NÃO é tocado aqui (revogar INSERT da tabela apagaria também os
--      grants por coluna).
--   6) auditoria / eventos_seguranca: ninguém da internet altera ou apaga (UPDATE/DELETE).
-- =====================================================================

-- 1) TRUNCATE / REFERENCES / TRIGGER fora, em todas as tabelas (e visões) do schema public
do $$
declare t record;
begin
  for t in select c.relname from pg_class c join pg_namespace n on n.oid = c.relnamespace
            where n.nspname = 'public' and c.relkind in ('r', 'p', 'v', 'm', 'f') loop
    execute format('revoke truncate, references, trigger on table public.%I from anon, authenticated', t.relname);
  end loop;
end $$;

-- ... e nas tabelas que forem criadas depois (privilégios padrão do dono atual, no Supabase: postgres)
do $$
begin
  alter default privileges in schema public revoke truncate, references, trigger on tables from anon, authenticated;
exception when others then
  raise warning 'privilégios padrão não alterados (%): rode como o dono das tabelas', sqlerrm;
end $$;

-- 2) Funções internas e de gatilho: ninguém da internet chama direto
do $$
declare f record;
begin
  for f in select p.oid::regprocedure as assinatura
             from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public'
              and p.prokind = 'f'
              and (p.prorettype = 'trigger'::regtype
                   or p.proname like '\_%'
                   or p.proname in ('recorrencia_bate')) loop
    execute format('revoke execute on function %s from public, anon, authenticated', f.assinatura);
  end loop;
end $$;

-- 3) Visitante sem nenhum privilégio nas tabelas internas / da liderança
do $$
declare t text;
begin
  foreach t in array array['admins', 'auditoria', 'eventos_seguranca', 'alertas',
                           'programacoes_recorrentes', 'recorrencia_excecoes', 'seguranca_config'] loop
    if to_regclass('public.' || t) is not null then
      execute format('revoke all on table public.%I from anon', t);
    end if;
  end loop;
end $$;

-- 4) Tabelas públicas: visitante só LÊ
do $$
declare t text;
begin
  foreach t in array array['configuracoes', 'eventos', 'categorias', 'horarios', 'ministerios'] loop
    if to_regclass('public.' || t) is not null then
      execute format('revoke insert, update, delete on table public.%I from anon', t);
    end if;
  end loop;
end $$;

-- 5) Pedidos de oração: visitante não lê, não altera e não apaga.
--    ATENÇÃO: NÃO revogar INSERT aqui — o envio anônimo usa o INSERT por coluna definido em 03_b_pedidos.sql.
revoke select, update, delete on table public.pedidos_oracao from anon;

-- 6) Trilhas de auditoria: ninguém da internet altera/apaga (contrato: só inserção pelas funções do servidor)
do $$
declare t text;
begin
  foreach t in array array['auditoria', 'eventos_seguranca'] loop
    if to_regclass('public.' || t) is not null then
      execute format('revoke update, delete on table public.%I from anon, authenticated', t);
    end if;
  end loop;
end $$;

-- Conferência (não altera nada): as funções que o app chama (.rpc em lib/) continuam executáveis por
-- quem precisa. Se algo aparecer aqui, algum arquivo tirou uma permissão que o app usa.
-- (obrig = false: só confere se a função existir)
do $$
declare
  r record;
  v_falta text := '';
begin
  for r in select * from (values
      ('pedidos_publicos', 'anon', true), ('is_admin', 'authenticated', true), ('is_principal', 'authenticated', true),
      ('ativar_acesso', 'authenticated', true), ('equipe_lista', 'authenticated', true),
      ('gerar_convite', 'authenticated', true), ('definir_principal', 'authenticated', true),
      ('excluir_minha_conta', 'authenticated', true), ('gerar_eventos_recorrentes', 'authenticated', true),
      ('limpar_pedidos_antigos', 'authenticated', true),
      ('orar_por', 'anon', false), ('orar_por_token', 'anon', false), ('enviar_pedido', 'anon', false),
      ('abrir_contato', 'authenticated', false), ('meu_acesso', 'authenticated', false),
      ('definir_exigir_mfa', 'authenticated', false), ('encerrar_recorrencia_a_partir', 'authenticated', false),
      ('restaurar_da_auditoria', 'authenticated', false), ('resumo_seguranca', 'authenticated', false)) v(nome, papel, obrig) loop
    if not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = r.nome) then
      if r.obrig then v_falta := v_falta || format(E'\n  - %s não existe', r.nome); end if;
    elsif not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = r.nome
                        and has_function_privilege(r.papel, p.oid, 'execute')) then
      v_falta := v_falta || format(E'\n  - %s sem EXECUTE para %s', r.nome, r.papel);
    end if;
  end loop;
  if v_falta <> '' then
    raise warning 'Conferir permissões usadas pelo app:%', v_falta;
  end if;
end $$;
