# Atualizações do banco

O arquivo `supabase/banco.sql` é sempre a versão completa e pode ser rodado de novo
a qualquer momento: ele **não apaga** eventos, pedidos nem configurações já cadastrados.

Quando o app ganhar uma funcionalidade nova que mude o banco:
1. o `banco.sql` é atualizado;
2. se for preciso uma ação única (ex.: limpar dados antigos), ela fica aqui, numerada
   (`002_...sql`, `003_...sql`) e roda **uma vez só**, depois do `banco.sql`.

| Arquivo | Data | O que faz |
|---|---|---|
| 002_remove_exemplos.sql | 15/12/2026 | Remove os horários e ministérios de exemplo (só se continuarem iguais aos exemplos) |
| 005_login_por_usuario.sql | 01/01/2027 | Login por nome de usuário com senha inicial. Já incluído no banco.sql |
| 008_nivel_lider.sql | 01/01/2027 | Nível Líder, renomear administrador e contas do dono fora da lista. Rodar depois do 005 |
