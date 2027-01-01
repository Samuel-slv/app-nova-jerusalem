-- =====================================================================
--  AGENDA 2027 COMPLETA: cole TUDO no Supabase > SQL Editor e clique em Run (uma vez só).
--  Junta, nesta ordem: calendario_geral_2027.sql, retirada de 3 cultos lançados à mão,
--  cultos_nova_jerusalem.sql e horario_dos_cultos.sql.
--  Resultado esperado: geral 116, cultos locais ~300 (datas passadas não entram), horários 7, lançados à mão 0.
-- =====================================================================
-- =====================================================================
--  CALENDÁRIO GERAL AD3 2027 → agenda do app
--  Fonte: PDF "Calendário AD3 2027" (97 dias de programação + 19 datas comemorativas = 116 itens).
--  Como usar: Supabase → SQL Editor → colar TUDO → Run. É para rodar UMA vez: se o calendário já
--  estiver na agenda, ele para sem gravar nada (e sem desfazer ajustes da liderança).
--  Depois deste, rode o cultos_nova_jerusalem.sql.
--
--  Regras definidas pelo dono:
--    • Santa Ceia sempre às 8h15;
--    • Congresso Unificado e programações da UMADA3 e da UMADSA3 entram SEM horário
--      ("Horário a confirmar"): a liderança coloca depois, pelo painel;
--    • Retiro dos Senhores e Culto de Páscoa: local "A confirmar" (a liderança ajusta quando avisarem).
--  Se uma categoria do app tiver sido renomeada, ou se este calendário já estiver na
--  agenda, o script para sem gravar nada e explica o motivo.
--  Desfazer: supabase/dados/calendario_geral_2027_desfazer.sql
-- =====================================================================
begin;
set local app.sistema = '1';  -- só tem efeito com o pacote de segurança

create temp table cg (titulo text, categoria text, data date, hora text, local text, resp text) on commit drop;

-- Campanha de Oração: todo dia, de 3 a 30 de janeiro
insert into cg
select 'Campanha de Oração', 'Outros eventos', d::date, '21:00', 'Sede', 'Diretoria'
from generate_series(date '2027-01-03', date '2027-01-30', interval '1 day') d;

-- Santa Ceia Geral
insert into cg
select 'Santa Ceia', 'Santa Ceia Geral', d, '08:15', 'Sede', 'Diretoria'
from unnest(array['2027-02-07','2027-03-07','2027-04-04','2027-05-02','2027-06-06','2027-07-04',
                  '2027-08-01','2027-09-05','2027-10-03','2027-11-07','2027-12-05']::date[]) d;

-- Congresso Unificado (horário definido por cada congregação)
insert into cg
select 'Congresso Unificado', 'Congresso Unificado', v.d::date, null, v.l, null
from (values ('2027-03-20','Filadélfia'), ('2027-04-10','Ebenézer'), ('2027-05-15','Lírio dos Vales'),
             ('2027-06-26','Monte Sinai'), ('2027-07-24','Príncipe da Paz'), ('2027-08-28','Nova Jerusalém'),
             ('2027-10-30','Betel'), ('2027-11-13','Monte Horebe'), ('2027-12-18','Nova Canaã')) v(d, l);

insert into cg values
  -- Jovens (UMADA3) — sem horário
  ('Vigília UMADA3 e UMADSA3',   'Culto Geral de Jovens',    '2027-02-08', null,    'Sede',        'UMADA3'),
  ('Encontro UMADA3',            'Culto Geral de Jovens',    '2027-03-06', null,    'Sede',        'UMADA3'),
  ('Encontro UMADA3 – Área 1',   'Culto Geral de Jovens',    '2027-04-03', null,    'A confirmar', 'Área 1'),
  ('Encontro UMADA3',            'Culto Geral de Jovens',    '2027-05-01', null,    'Sede',        'UMADA3'),
  ('1º Papo de Namoro – UMADA3', 'Culto Geral de Jovens',    '2027-06-12', null,    'Sede',        'UMADA3'),
  ('EBF – UMADA3',               'Culto Geral de Jovens',    '2027-07-17', null,    'A confirmar', 'UMADA3'),
  ('EBF – UMADA3',               'Culto Geral de Jovens',    '2027-07-18', null,    'A confirmar', 'UMADA3'),
  ('Encontro UMADA3 – Área 2',   'Culto Geral de Jovens',    '2027-08-07', null,    'A confirmar', 'Área 2'),
  ('Congresso UMADA3',           'Culto Geral de Jovens',    '2027-09-17', null,    'Sede',        'UMADA3'),
  ('Congresso UMADA3',           'Culto Geral de Jovens',    '2027-09-18', null,    'Sede',        'UMADA3'),
  ('Congresso UMADA3',           'Culto Geral de Jovens',    '2027-09-19', null,    'Sede',        'UMADA3'),
  ('Encontro UMADA3 – Área 3',   'Culto Geral de Jovens',    '2027-11-06', null,    'A confirmar', 'Área 3'),
  -- Senhoras (UMADSA3) — sem horário
  ('Encontro UMADSA3',           'Culto Geral de Senhoras',  '2027-02-10', null,    'Sede',        'UMADSA3'),
  ('Encontro UMADSA3',           'Culto Geral de Senhoras',  '2027-04-21', null,    'Sede',        'UMADSA3'),
  ('Encontro UMADSA3',           'Culto Geral de Senhoras',  '2027-06-23', null,    'A confirmar', 'UMADSA3'),
  ('Encontro UMADSA3',           'Culto Geral de Senhoras',  '2027-08-11', null,    'A confirmar', 'UMADSA3'),
  ('Congresso UMADSA3',          'Culto Geral de Senhoras',  '2027-10-23', null,    'Sede',        'UMADSA3'),
  ('Congresso UMADSA3',          'Culto Geral de Senhoras',  '2027-10-24', null,    'Sede',        'UMADSA3'),
  ('Aniversário da Pastora',     'Culto Geral de Senhoras',  '2027-11-15', null,    'Sede',        'UMADSA3'),
  ('Encontro UMADSA3',           'Culto Geral de Senhoras',  '2027-12-04', null,    'Sede',        'UMADSA3'),
  -- Senhores
  ('Retiro dos Senhores',        'Culto Geral dos Senhores', '2027-05-01', '08:00', 'A confirmar', 'Senhores'),
  ('Encontro de Senhores',       'Culto Geral dos Senhores', '2027-09-29', '19:00', 'Sede',        'Senhores'),
  ('Congresso dos Senhores',     'Culto Geral dos Senhores', '2027-10-08', '19:00', 'Sede',        'Senhores'),
  ('Congresso dos Senhores',     'Culto Geral dos Senhores', '2027-10-09', '19:00', 'Sede',        'Senhores'),
  -- Crianças
  ('Encontro Kids',              'Crianças',                 '2027-04-12', '19:30', 'Sede',        'Crianças'),
  ('Encontro Kids',              'Crianças',                 '2027-05-10', '19:00', 'A confirmar', 'Crianças'),
  ('Congresso Kids',             'Crianças',                 '2027-10-12', '18:00', 'Sede',        'Crianças'),
  -- Quaternal (a categoria no app se chama "Quartenal")
  ('6ª Quaternal AD3',           'Quartenal',                '2027-04-17', '19:00', 'Sede',        'Diretoria'),
  ('6ª Quaternal AD3',           'Quartenal',                '2027-04-18', '08:15', 'Sede',        'Diretoria'),
  ('7ª Quaternal AD3',           'Quartenal',                '2027-08-21', '19:00', 'Sede',        'Diretoria'),
  ('7ª Quaternal AD3',           'Quartenal',                '2027-08-22', '08:15', 'Sede',        'Diretoria'),
  ('8ª Quaternal AD3',           'Quartenal',                '2027-12-11', '19:00', 'Sede',        'Diretoria'),
  ('8ª Quaternal AD3',           'Quartenal',                '2027-12-12', '08:15', 'Sede',        'Diretoria'),
  -- Cultos gerais
  ('Projetando 2027',            'Culto Geral',              '2027-01-29', '19:30', 'Sede',        'Diretoria'),
  ('Projetando 2027',            'Culto Geral',              '2027-01-30', '19:30', 'Sede',        'Diretoria'),
  ('Culto de Páscoa',            'Culto Geral',              '2027-03-28', '19:00', 'A confirmar', 'Secretaria Geral'),
  ('Aniversário AD3 – 32 anos',  'Culto Geral',              '2027-08-21', '19:00', 'Sede',        'Diretoria'),
  ('Cantata de Natal',           'Culto Geral',              '2027-12-25', null,    'A confirmar', null),
  ('Culto da Virada',            'Culto Geral',              '2027-12-31', null,    'A confirmar', null),
  -- Outros eventos
  ('Encontro da Família',        'Outros eventos',           '2027-02-13', '19:30', 'Sede',        'Família'),
  ('Vigília Obreiros AD3',       'Outros eventos',           '2027-04-16', '21:30', 'Sede',        'Diretoria'),
  ('Conferência EBD',            'Outros eventos',           '2027-05-28', null,    'A confirmar', 'EBD'),
  ('Conferência EBD',            'Outros eventos',           '2027-05-29', null,    'A confirmar', 'EBD'),
  ('Cruzada Evangelística',      'Outros eventos',           '2027-06-05', '19:00', 'A confirmar', 'Superintendência Evangelística'),
  ('Encontro de Casais',         'Outros eventos',           '2027-06-12', '19:00', 'A confirmar', 'Família'),
  ('Cruzada Evangelística',      'Outros eventos',           '2027-09-04', '19:00', 'A confirmar', 'Superintendência Evangelística'),
  ('Conferência EBX',            'Outros eventos',           '2027-11-27', '19:00', 'Sede',        'EBX'),
  ('Vigília de Obreiros',        'Outros eventos',           '2027-12-10', null,    'A confirmar', null),
  ('Aniversário do Pastor',      'Outros eventos',           '2027-12-13', '19:00', 'Sede',        'Diretoria');

-- Datas comemorativas
insert into cg
select v.t, 'Datas comemorativas', v.d::date, null, null, null
from (values ('2027-01-01','Confraternização Universal (Ano Novo)'),
             ('2027-02-08','Carnaval (ponto facultativo)'), ('2027-02-09','Carnaval (ponto facultativo)'),
             ('2027-03-08','Dia Internacional da Mulher'),  ('2027-03-26','Sexta-feira da Paixão'),
             ('2027-05-09','Dia das Mães'),                 ('2027-05-16','Pentecostes'),
             ('2027-06-12','Dia dos Namorados'),            ('2027-06-13','Dia do Pastor e da Pastora Evangélicos'),
             ('2027-06-18','Aniversário das ADs no Brasil (116 anos)'),
             ('2027-07-26','Dia dos Avós'),                 ('2027-08-08','Dia dos Pais'),
             ('2027-09-07','Independência do Brasil (feriado)'),
             ('2027-10-12','Dia das Crianças'),             ('2027-10-31','Reforma Protestante (510 anos)'),
             ('2027-11-15','Proclamação da República (feriado)'),
             ('2027-11-30','Dia Nacional do Evangélico'),   ('2027-12-12','Dia da Bíblia'),
             ('2027-12-25','Natal')) v(d, t);

-- Conferências: se algo não bater, para aqui sem gravar nada
do $$
declare v text;
begin
  if (select count(*) from cg) <> 116 then
    raise exception 'O calendário deveria ter 116 itens e tem %. Nada foi gravado.', (select count(*) from cg);
  end if;
  select string_agg(distinct g.categoria, ', ') into v from cg g
   where g.categoria not in ('Congresso Unificado', 'Datas comemorativas')
     and not exists (select 1 from public.categorias c where lower(c.nome) = lower(g.categoria));
  if v is not null then
    raise exception 'Categoria não encontrada no app: %. Ela foi renomeada? Nada foi gravado.', v;
  end if;
  if exists (select 1 from public.eventos where descricao like '%Calendário geral AD3 2027') then
    raise exception 'O calendário geral 2027 já está na agenda. Nada foi gravado nem alterado. (Só para recomeçar do zero: o calendario_geral_2027_desfazer.sql apaga tudo dele, inclusive os ajustes da liderança.)';
  end if;
end $$;

-- Categorias novas (cores escolhidas para não se confundirem entre si e para o texto branco ficar legível)
insert into public.categorias (nome, cor, ordem)
select v.nome, v.cor, coalesce((select max(ordem) from public.categorias), 0) + v.n
from (values ('Congresso Unificado', '#111827', 1),
             ('Datas comemorativas', '#8A6A5C', 2)) v(nome, cor, n)
where not exists (select 1 from public.categorias c where lower(c.nome) = lower(v.nome));

-- Duas cores antigas eram claras demais para o texto branco. Só muda se ainda for a cor original do app.
update public.categorias set cor = '#C84B00' where nome = 'Culto Geral de Jovens' and upper(cor) = '#EA580C';
update public.categorias set cor = '#946A00' where nome = 'Crianças'              and upper(cor) = '#CA8A04';

insert into public.eventos (titulo, categoria_id, data, hora_inicio, local, descricao, eh_culto)
select g.titulo,
       (select c.id from public.categorias c where lower(c.nome) = lower(g.categoria) order by c.id limit 1),
       g.data, g.hora, g.local,
       case when g.hora is null and g.categoria <> 'Datas comemorativas' then 'Horário a confirmar. ' else '' end
         || coalesce(g.resp || ' · ', '') || 'Calendário geral AD3 2027',
       g.titulo in ('Santa Ceia', 'Culto de Páscoa', 'Culto da Virada')
from cg g
order by g.data, g.hora nulls first;

commit;

-- conferência: total do ano = 97 programações + 19 comemorativas
select coalesce(to_char(date_trunc('month', e.data), 'MM/YYYY'), 'TOTAL') as mes,
       count(*) filter (where c.nome is distinct from 'Datas comemorativas') as programacao,
       count(*) filter (where c.nome = 'Datas comemorativas')                as comemorativas
from public.eventos e left join public.categorias c on c.id = e.categoria_id
where e.descricao like '%Calendário geral AD3 2027'
group by rollup (date_trunc('month', e.data)) order by date_trunc('month', e.data) nulls last;

-- Cultos semanais lançados à mão como evento em 01, 06 e 08/01/2027: saem, porque a programação
-- da congregação já traz esses cultos
begin;
set local app.sistema = '1';
delete from public.eventos
 where recorrencia_id is null and eh_culto
   and (titulo, data) in (('Culto do Ensino', date '2027-01-01'), ('Culto do senhores/senhoras', date '2027-01-06'),
                          ('Culto do Ensino', date '2027-01-08'));
commit;

-- =====================================================================
--  CULTOS DA CONGREGAÇÃO NOVA JERUSALÉM → agenda do app (programações recorrentes)
--  Rode DEPOIS de supabase/dados/calendario_geral_2027.sql (o script confere e para se faltar).
--  Como usar: Supabase → SQL Editor → colar TUDO → Run. É para rodar UMA vez: se
--  os cultos já estiverem cadastrados (ou houver outra programação no mesmo dia e horário), ele para,
--  diz qual é e não grava nada.
--
--  Cria 7 programações semanais (em "Nova Jerusalém", menos o Culto no Lar), que a liderança ajusta pelo painel
--  ("só esta" ou "todas as próximas": data, horário, local...). Visitantes só veem.
--    domingo 19:00  Culto de Domingo
--    domingo 08:30  Escola Bíblica Dominical (não tem nos domingos de Santa Ceia e de Quaternal de manhã)
--    terça   19:30  Culto de Ensino
--    quarta  19:30  Culto de Senhoras e Senhores
--    quinta  19:30  Culto no Lar (a casa muda toda semana: a liderança coloca o local pelo painel)
--    sexta   19:30  Culto de Ensino
--    sábado  19:30  Culto de Jovens          (horários confirmados pelo dono em 01/01/2027)
--  O culto local NÃO entra na agenda quando o calendário geral tem programação no mesmo dia
--  (datas fixas abaixo, tiradas do PDF do calendário geral):
--    • sábado: qualquer programação geral no dia (inclusive Encontros de Área);
--    • domingo de manhã (EBD): só nos domingos de Santa Ceia e de Quaternal (regra do dono);
--    • domingo à noite, terça, quarta, quinta e sexta: programação geral à noite (ou com horário a confirmar).
--  Não contam: a Campanha de Oração de janeiro (21h, na Sede) e as datas comemorativas.
--  Essas datas viram "exceções" da programação: a liderança pode recolocar qualquer uma pelo painel.
--  Desfazer: supabase/dados/cultos_nova_jerusalem_desfazer.sql
-- =====================================================================
begin;
-- carga feita pelo dono no SQL Editor: com o pacote de segurança, libera a trava de "um item por vez"
-- só dentro desta transação (sem o pacote, esta linha não faz nada)
set local app.sistema = '1';

do $$
begin
  if not exists (select 1 from public.eventos where descricao like '%Calendário geral AD3 2027') then
    raise exception 'Rode antes o calendario_geral_2027.sql (o calendário geral ainda não está na agenda). Nada foi gravado.';
  end if;
end $$;

-- categorias da congregação (cores bem diferentes entre si e das "Geral", legíveis com texto branco)
insert into public.categorias (nome, cor, ordem)
select v.nome, v.cor, coalesce((select max(ordem) from public.categorias), 0) + v.n
from (values ('Culto de Domingo',             '#0369A1', 1),
             ('Escola Bíblica Dominical',     '#4A2008', 2),
             ('Culto de Senhoras e Senhores', '#701A75', 3),
             ('Culto de Ensino',              '#4D5700', 4),
             ('Culto de Jovens',              '#0F766E', 5),
             ('Culto no Lar',                 '#004026', 6)) v(nome, cor, n)
where not exists (select 1 from public.categorias c where lower(c.nome) = lower(v.nome));

create temp table nj_regras (titulo text, dia int, hora text, periodo text, descricao text) on commit drop;
insert into nj_regras values
  ('Culto de Domingo',             0, '19:00', 'noite', 'Programação semanal · Congregação Nova Jerusalém'),
  ('Escola Bíblica Dominical',     0, '08:30', 'manha', 'Programação semanal · Congregação Nova Jerusalém'),
  ('Culto de Ensino',              2, '19:30', 'noite', 'Programação semanal · Congregação Nova Jerusalém'),
  ('Culto no Lar',                 4, '19:30', 'noite', 'Programação semanal · Congregação Nova Jerusalém'),
  ('Culto de Senhoras e Senhores', 3, '19:30', 'noite', 'Programação semanal · Congregação Nova Jerusalém'),
  ('Culto de Ensino',              5, '19:30', 'noite', 'Programação semanal · Congregação Nova Jerusalém'),
  ('Culto de Jovens',              6, '19:30', 'dia',   'Programação semanal · Congregação Nova Jerusalém');

-- não mexe em programação que já exista: avisa e para
do $$
declare v text;
begin
  select string_agg(distinct p.titulo || coalesce(' ' || p.hora_inicio, ''), ', ') into v
    from public.programacoes_recorrentes p join nj_regras r
      on lower(p.titulo) = lower(r.titulo) or p.descricao = r.descricao
      or (p.ativo and p.dia_semana = r.dia and p.hora_inicio = r.hora
          and (p.data_fim is null or p.data_fim >= (now() at time zone 'America/Sao_Paulo')::date));
  if v is not null then
    raise exception 'Já existe programação recorrente que bate com os cultos deste arquivo: %. Nada foi gravado nem alterado.', v;
  end if;
end $$;

-- 1) programações (desligadas por enquanto, para as exceções entrarem antes de gerar a agenda)
insert into public.programacoes_recorrentes
  (titulo, categoria_id, eh_culto, hora_inicio, local, descricao, frequencia, dia_semana, data_inicio, ativo)
select r.titulo,
       (select c.id from public.categorias c where lower(c.nome) = lower(r.titulo) order by c.id limit 1),
       true, r.hora, case when r.titulo = 'Culto no Lar' then 'Casa a confirmar' else 'Nova Jerusalém' end, r.descricao, 'semanal', r.dia, date '2027-01-01', false
from nj_regras r;

-- 2) exceções: dias de 2027 em que o calendário geral tem programação no mesmo período (conferido
--    contra o PDF; a lista é fixa porque vários horários gerais ainda serão definidos pelas congregações)
with excecoes (titulo, datas) as (values
  ('Culto de Domingo', array['2027-03-28', '2027-09-19', '2027-10-24']::date[]),
  ('Culto de Ensino', array['2027-10-12', '2027-01-29', '2027-04-16', '2027-05-28', '2027-09-17', '2027-10-08', '2027-12-10', '2027-12-31']::date[]),
  ('Culto de Jovens', array['2027-01-30', '2027-02-13', '2027-03-06', '2027-03-20', '2027-04-03', '2027-04-10', '2027-04-17', '2027-05-01', '2027-05-15', '2027-05-29', '2027-06-05', '2027-06-12', '2027-06-26', '2027-07-17', '2027-07-24', '2027-08-07', '2027-08-21', '2027-08-28', '2027-09-04', '2027-09-18', '2027-10-09', '2027-10-23', '2027-10-30', '2027-11-06', '2027-11-13', '2027-11-27', '2027-12-04', '2027-12-11', '2027-12-18', '2027-12-25']::date[]),
  ('Culto de Senhoras e Senhores', array['2027-02-10', '2027-04-21', '2027-06-23', '2027-08-11', '2027-09-29']::date[]),
  ('Escola Bíblica Dominical', array['2027-02-07', '2027-03-07', '2027-04-04', '2027-04-18', '2027-05-02', '2027-06-06', '2027-07-04', '2027-08-01', '2027-08-22', '2027-09-05', '2027-10-03', '2027-11-07', '2027-12-05', '2027-12-12']::date[])
)
insert into public.recorrencia_excecoes (recorrencia_id, data)
select p.id, d
from excecoes x
join public.programacoes_recorrentes p
  on p.titulo = x.titulo and p.descricao = 'Programação semanal · Congregação Nova Jerusalém'
cross join lateral unnest(x.datas) d
on conflict do nothing;

-- 3) liga as programações e gera a agenda do ano inteiro (o cron diário continua completando depois)
update public.programacoes_recorrentes set ativo = true
 where descricao = 'Programação semanal · Congregação Nova Jerusalém' and not ativo;
select public._gerar_recorrencias(365, p.id)
  from public.programacoes_recorrentes p where p.descricao = 'Programação semanal · Congregação Nova Jerusalém' and p.ativo;

commit;

-- conferência: cultos da congregação por mês em 2027 (305 no ano, se rodar em 01/01/2027; datas que já
-- passaram não são criadas). "outros" = eventos que já estavam na agenda: confira se algum ficou repetido.
select to_char(date_trunc('month', e.data), 'MM/YYYY') as mes,
       count(*) filter (where p.id is not null and e.titulo = 'Culto de Domingo')             as domingo_noite,
       count(*) filter (where p.id is not null and e.titulo = 'Escola Bíblica Dominical')     as ebd,
       count(*) filter (where p.id is not null and p.dia_semana = 2) as terca,
       count(*) filter (where p.id is not null and p.dia_semana = 3) as quarta,
       count(*) filter (where p.id is not null and p.dia_semana = 4) as quinta,
       count(*) filter (where p.id is not null and p.dia_semana = 5) as sexta,
       count(*) filter (where p.id is not null and e.titulo = 'Culto de Jovens')              as sabado,
       count(*) filter (where p.id is null and coalesce(e.descricao, '') not like '%Calendário geral AD3 2027') as outros
from public.eventos e
left join public.programacoes_recorrentes p
  on p.id = e.recorrencia_id and p.descricao = 'Programação semanal · Congregação Nova Jerusalém'
where e.data between date '2027-01-01' and date '2027-12-31'
group by date_trunc('month', e.data) order by date_trunc('month', e.data);
-- Horário dos Cultos (tela do app) da Congregação Nova Jerusalém. Não duplica se rodar de novo.
insert into public.horarios (dia_semana, titulo, hora, descricao)
select v.dia, v.titulo, v.hora, v.obs
from (values (0, 'Escola Bíblica Dominical',     '08:30', 'Não tem nos domingos de Santa Ceia Geral e de Quaternal pela manhã'),
             (0, 'Culto de Domingo',             '19:00', null),
             (2, 'Culto de Ensino',              '19:30', null),
             (3, 'Culto de Senhoras e Senhores', '19:30', null),
             (4, 'Culto no Lar',                 '19:30', 'Na casa de um irmão: veja o local em Eventos da semana'),
             (5, 'Culto de Ensino',              '19:30', null),
             (6, 'Culto de Jovens',              '19:30', 'Não tem nos sábados com programação do calendário geral')) v(dia, titulo, hora, obs)
where not exists (select 1 from public.horarios h where h.dia_semana = v.dia and lower(h.titulo) = lower(v.titulo));
select dia_semana, hora, titulo from public.horarios order by dia_semana, hora;

-- RESULTADO FINAL
select (select count(*) from public.eventos where descricao like '%Calendário geral AD3 2027') as calendario_geral,
       (select count(*) from public.eventos where descricao = 'Programação semanal · Congregação Nova Jerusalém'
                                              and data <= date '2027-12-31') as cultos_locais,
       (select count(*) from public.horarios) as horario_dos_cultos,
       (select count(*) from public.eventos where data between date '2027-01-01' and date '2027-12-31'
          and recorrencia_id is null and coalesce(descricao, '') not like '%Calendário geral AD3 2027') as lancados_a_mao;
