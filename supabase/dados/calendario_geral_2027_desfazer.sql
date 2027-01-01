-- Desfaz supabase/dados/calendario_geral_2027.sql: apaga só os eventos cuja descrição termina com
-- "Calendário geral AD3 2027", inclusive os que a liderança já tiver ajustado (horário, local).
-- As categorias e as cores ficam (dá para mudar pela tela).
begin;
set local app.sistema = '1';
delete from public.eventos where descricao like '%Calendário geral AD3 2027';
commit;
