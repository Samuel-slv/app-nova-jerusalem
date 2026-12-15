-- Remove APENAS os exemplos cadastrados na instalação, se ainda estiverem exatamente iguais.
-- Qualquer horário ou ministério que a liderança tenha editado ou criado é mantido.
delete from public.horarios h
using (values
  (0, 'Escola Bíblica Dominical', '09:00'),
  (0, 'Culto da Família',         '18:00'),
  (3, 'Culto de Doutrina',        '19:30'),
  (5, 'Culto de Oração',          '19:30')
) v(dia, titulo, hora)
where h.dia_semana = v.dia and h.titulo = v.titulo and h.hora = v.hora and h.descricao is null;

delete from public.ministerios m
using (values
  ('Louvor',            'Ministério de música e louvor.'),
  ('Círculo de Oração', 'Irmãs que se reúnem para orar pela igreja.'),
  ('Jovens',            'Mocidade da congregação.'),
  ('Crianças',          'Ministério infantil e escola bíblica das crianças.'),
  ('Senhores',          'Ministério dos varões.')
) v(nome, descricao)
where m.nome = v.nome and m.descricao = v.descricao
  and m.lider is null and m.contato is null and m.reunioes is null;
