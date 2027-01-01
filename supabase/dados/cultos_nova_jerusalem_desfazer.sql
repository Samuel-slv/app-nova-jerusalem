-- Desfaz supabase/dados/cultos_nova_jerusalem.sql: apaga as 6 programações da congregação e todos os
-- cultos gerados por elas, inclusive os já passados e os ajustados pela liderança. As categorias ficam.
-- Também serve para a versão antiga do arquivo (descrição só "Congregação Nova Jerusalém").
begin;
set local app.sistema = '1';
create temp table nj_apagar on commit drop as
select id from public.programacoes_recorrentes
 where descricao = 'Programação semanal · Congregação Nova Jerusalém'
    or (descricao = 'Congregação Nova Jerusalém'
        and titulo in ('Culto de Domingo', 'Escola Bíblica Dominical', 'Culto de Senhoras e Senhores',
                       'Culto de Ensino', 'Culto de Jovens'));
delete from public.eventos
 where recorrencia_id in (select id from nj_apagar) or descricao = 'Programação semanal · Congregação Nova Jerusalém';
delete from public.programacoes_recorrentes where id in (select id from nj_apagar);
commit;
