-- 003 · 16/12/2026 · Repetição por período no formulário de evento
-- Regras com data de fim ("próximos 3/6/12 meses") geram todas as datas de uma vez.
-- Seguro rodar mais de uma vez (só troca a função). Já incluído no banco.sql.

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

