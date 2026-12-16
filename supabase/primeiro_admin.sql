-- =====================================================================
--  PRIMEIRO ADMINISTRADOR (DONO) — rodar UMA vez, no Supabase > SQL Editor
--
--  Use só quando a Lista de acesso estiver sem dono (instalação nova).
--  Passo a passo:
--   1. Rode antes o banco.sql inteiro.
--   2. No app: cadeado no topo > "Primeiro acesso" > o seu e-mail + uma senha forte
--      (o código pode ficar vazio). O app avisa que a conta foi criada e ainda não está liberada.
--   3. Troque o e-mail na linha marcada abaixo e rode este arquivo.
--   4. Volte ao app e use "Entrar". Cadastre a verificação em 2 etapas (autenticador) quando o app pedir.
--
--  Segurança: este script recusa o e-mail de exemplo, só funciona se a CONTA já existir
--  (ele liga a lista ao ID da conta, não ao e-mail) e não roda se já houver um dono.
-- =====================================================================
do $$
declare
  v_email text := lower(btrim('COLOQUE-SEU-EMAIL-AQUI@gmail.com'));   -- <<< TROQUE AQUI
  v_nome  text := 'Pastor';                                           -- nome que aparece na lista
  v_uid   uuid;
  v_n     int;
begin
  if v_email like 'coloque-seu-email%' or v_email like 'seu-email-aqui%'
     or v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
    raise exception 'Troque o e-mail de exemplo pelo e-mail real do administrador (linha marcada "TROQUE AQUI").';
  end if;

  if exists (select 1 from public.admins where dono) then
    raise exception 'Já existe um dono na Lista de acesso. Este script é de uso único; '
                    'para trocar o dono, faça a alteração manualmente com cuidado.';
  end if;

  select count(*), (array_agg(u.id))[1] into v_n, v_uid from auth.users u where lower(u.email) = v_email;
  if v_n = 0 then
    raise exception 'Ainda não existe conta para %. Faça o "Primeiro acesso" no app (crie a senha) e rode de novo.', v_email;
  end if;
  if v_n > 1 then
    raise exception 'Há mais de uma conta com o e-mail %. Confira em Authentication > Users.', v_email;
  end if;

  if exists (select 1 from public.admins where user_id = v_uid and email <> v_email) then
    raise exception 'Esta conta já está ligada a outra linha da Lista de acesso.';
  end if;
  if exists (select 1 from public.admins where email = v_email and user_id is not null and user_id <> v_uid) then
    raise exception 'Este e-mail da lista já está ligado a outra conta.';
  end if;

  insert into public.admins (email, nome, ativado, principal, dono, user_id, convite_hash, convite_expira, tentativas)
  values (v_email, v_nome, true, true, true, v_uid, null, null, 0)
  on conflict (email) do update
    set ativado = true, principal = true, dono = true, user_id = v_uid,
        convite_hash = null, convite_expira = null, tentativas = 0;

  perform public.registrar_evento_seguranca('primeiro_admin', v_email, jsonb_build_object('user_id', v_uid));
  raise notice 'Pronto: % agora é administrador principal e dono. Entre no app com "Entrar".', v_email;
end $$;
