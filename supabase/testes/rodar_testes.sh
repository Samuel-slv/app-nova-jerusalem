#!/usr/bin/env bash
# =====================================================================
#  Testes automáticos de segurança do banco (dados 100% fictícios)
#
#  Monta um banco local igual ao do Supabase (simulado):
#    1) supabase/testes/mock_supabase.sql   (papéis anon/authenticated, auth.*, storage.*)
#    2) supabase/banco.sql                   (com e-mail fictício no lugar de SEU-EMAIL-AQUI)
#    3) supabase/seguranca/*.sql             (em ordem numérica: 01_, 02_, ... 05_)
#  e roda cada supabase/testes/*_teste.sql num banco NOVO (cópia do modelo), com ON_ERROR_STOP.
#  Mostra um resumo OK/FALHA e sai com código diferente de 0 se algum teste falhar.
#
#  Uso:   supabase/testes/rodar_testes.sh [filtro]
#         PULAR_SEGURANCA=1 supabase/testes/rodar_testes.sh   (só banco.sql, sem supabase/seguranca/)
#         (filtro opcional: só roda os testes cujo nome contém o texto)
#  Conexão (variáveis padrão do psql): PGHOST, PGPORT, PGUSER, PGPASSWORD.
#    Padrão local: PGHOST=/tmp/pgd PGPORT=5544 PGUSER=postgres
#    No GitHub Actions: PGHOST=localhost PGPORT=5432 PGUSER=postgres PGPASSWORD=postgres
#  O usuário precisa ser superusuário (cria bancos e papéis). NUNCA aponte para o Supabase real.
# =====================================================================
set -uo pipefail

export PGHOST="${PGHOST:-/tmp/pgd}"
export PGPORT="${PGPORT:-5544}"
export PGUSER="${PGUSER:-postgres}"
export PGDATABASE=postgres

RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TESTES="$RAIZ/supabase/testes"
MODELO="${TESTE_BANCO_MODELO:-seg_modelo_$$}"
FILTRO="${1:-}"
EMAIL_FICTICIO="pastor@teste.com"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"; psql -X -q -c "drop database if exists $MODELO" >/dev/null 2>&1 || true' EXIT

# Proteção: recusa rodar contra um host do Supabase
case "$PGHOST" in
  *supabase.co*|*pooler*) echo "RECUSADO: PGHOST aponta para o Supabase. Use só um Postgres local/de teste."; exit 2;;
esac

PSQL=(psql -X -q -v ON_ERROR_STOP=1)

psql -X -q -Atc "select 1" >/dev/null 2>&1 || { echo "ERRO: não consegui conectar no Postgres ($PGHOST:$PGPORT, usuário $PGUSER)"; exit 2; }

# Papéis são globais no servidor: criados pelo mock (se não existirem).
echo "== Montando banco modelo ($MODELO)"
psql -X -q -c "set client_min_messages=warning" -c "drop database if exists $MODELO" -c "create database $MODELO" >/dev/null || exit 2

aplicar() {   # aplicar <arquivo> <rótulo>
  if ! "${PSQL[@]}" -d "$MODELO" -f "$1" >"$TMP/aplicar.log" 2>&1; then
    echo "FALHA ao aplicar $2"; grep -v "^NOTICE\|^WARNING\|^HINT\|^DETAIL" "$TMP/aplicar.log" | tail -20
    exit 1
  fi
  echo "   aplicado: $2"
}

aplicar "$TESTES/mock_supabase.sql" "supabase/testes/mock_supabase.sql"
sed "s/SEU-EMAIL-AQUI@gmail.com/$EMAIL_FICTICIO/g" "$RAIZ/supabase/banco.sql" > "$TMP/banco.sql"
aplicar "$TMP/banco.sql" "supabase/banco.sql (e-mail fictício $EMAIL_FICTICIO)"

shopt -s nullglob
SEG=( "$RAIZ"/supabase/seguranca/*.sql )
# PULAR_SEGURANCA=1: só o banco.sql (para gerar a evidência "antes da correção")
[ "${PULAR_SEGURANCA:-0}" = "1" ] && SEG=()
if [ ${#SEG[@]} -gt 0 ]; then
  while IFS= read -r f; do
    aplicar "$f" "supabase/seguranca/$(basename "$f")"
  done < <(printf '%s\n' "${SEG[@]}" | sort -V)
fi
# Rodar o banco.sql de novo por cima tem que funcionar (ele é idempotente e é rodado a cada atualização)
if [ "${PULAR_IDEMPOTENCIA:-0}" != "1" ]; then
  aplicar "$TMP/banco.sql" "supabase/banco.sql (2ª vez: idempotência)"
  for f in $( [ ${#SEG[@]} -gt 0 ] && printf '%s\n' "${SEG[@]}" | sort -V); do aplicar "$f" "supabase/seguranca/$(basename "$f") (2ª vez)"; done
fi

# ---------- Testes ----------
OK=0; FALHA=0; RESUMO=""
for t in "$TESTES"/*_teste.sql; do
  [ -f "$t" ] || continue
  nome="$(basename "$t")"
  [ -n "$FILTRO" ] && [[ "$nome" != *"$FILTRO"* ]] && continue
  banco="seg_t_$$_$(echo "$nome" | tr -c 'a-z0-9' '_' | cut -c1-30)"
  psql -X -q -c "set client_min_messages=warning" -c "drop database if exists $banco" -c "create database $banco template $MODELO" >/dev/null || exit 2
  if "${PSQL[@]}" -d "$banco" -f "$t" >"$TMP/$nome.log" 2>&1; then
    OK=$((OK+1)); RESUMO+=$'\n'"  OK     $nome"
    echo "== OK     $nome"
    grep -E "OK:|AVISO" "$TMP/$nome.log" | sed 's/^.*NOTICE: */     /' | head -60
  else
    FALHA=$((FALHA+1)); RESUMO+=$'\n'"  FALHA  $nome"
    echo "== FALHA  $nome"
    grep -v "^\s*$" "$TMP/$nome.log" | sed 's/^psql:[^ ]* /     /; s/^.*NOTICE: */     /' | tail -400
  fi
  psql -X -q -c "drop database if exists $banco" >/dev/null 2>&1 || true
done

echo
echo "================ RESUMO ================$RESUMO"
echo "  total: $((OK+FALHA))  ok: $OK  falha: $FALHA"
[ $((OK+FALHA)) -eq 0 ] && { echo "Nenhum teste encontrado"; exit 1; }
[ "$FALHA" -eq 0 ]
