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
