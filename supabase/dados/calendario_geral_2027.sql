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
