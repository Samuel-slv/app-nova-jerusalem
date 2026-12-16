"""Confere as versões travadas no pubspec.lock.

  python3 ci/verificar_lock.py <lock_de_referencia> <lock_gerado>

- Sem lock de referência (o repositório ainda não tem pubspec.lock): só lista as versões e avisa
  para commitar o pubspec.lock (ele é publicado como artefato da execução).
- Com referência: FALHA se algum pacote mudou de versão "major" (para 0.x, mudança no segundo número,
  como no ^ do Dart) ou sumiu/apareceu um pacote direto; mudanças menores são só listadas.
Sem dependências externas (lê o YAML simples do pubspec.lock por expressão regular).
"""
import os
import re
import sys


def ler(caminho):
    pacotes = {}
    atual = None
    em_pacotes = False
    with open(caminho, encoding="utf-8") as f:
        for linha in f:
            if re.match(r"^packages:\s*$", linha):
                em_pacotes = True
                continue
            if re.match(r"^\S", linha):
                em_pacotes = False
            if not em_pacotes:
                continue
            m = re.match(r"^  ([A-Za-z0-9_]+):\s*$", linha)
            if m:
                atual = m.group(1)
                pacotes[atual] = {"versao": None, "tipo": None}
                continue
            m = re.match(r'^    version:\s*"?([^"\s]+)"?\s*$', linha)
            if m and atual:
                pacotes[atual]["versao"] = m.group(1)
            m = re.match(r'^    dependency:\s*"?([^"]+?)"?\s*$', linha)
            if m and atual:
                pacotes[atual]["tipo"] = m.group(1)
    return pacotes


def compat(v):
    """Parte que não pode mudar: '2' em 2.8.1; '0.19' em 0.19.0."""
    n = re.findall(r"\d+", v or "")
    if not n:
        return v
    return n[0] if n[0] != "0" else ".".join(n[:2])


def main():
    ref, novo = sys.argv[1], sys.argv[2]
    atual = ler(novo)
    print(f"{len(atual)} pacotes no {novo}:")
    for nome in sorted(atual):
        p = atual[nome]
        if p["tipo"] and p["tipo"].startswith("direct"):
            print(f"  {nome:28} {p['versao']}  ({p['tipo']})")
    if not os.path.exists(ref):
        print("\nAVISO: o repositório ainda não tem pubspec.lock. Baixe o artefato 'pubspec-lock' desta "
              "execução e commite na raiz do projeto para travar as versões.")
        return 0
    antes = ler(ref)
    erros, avisos = [], []
    for nome in sorted(set(antes) | set(atual)):
        a, d = antes.get(nome), atual.get(nome)
        if a is None:
            (erros if d["tipo"] and d["tipo"].startswith("direct") else avisos).append(f"novo pacote {nome} {d['versao']}")
        elif d is None:
            avisos.append(f"pacote removido {nome} {a['versao']}")
        elif a["versao"] != d["versao"]:
            msg = f"{nome}: {a['versao']} -> {d['versao']}"
            (erros if compat(a["versao"]) != compat(d["versao"]) else avisos).append(msg)
    for m in avisos:
        print("  aviso:", m)
    if erros:
        print("\nERRO: mudança de versão MAJOR (ou dependência direta nova) em relação ao pubspec.lock do repositório:")
        for m in erros:
            print("  -", m)
        print("Atualize de propósito: rode 'flutter pub upgrade --major-versions' localmente, teste e commite o pubspec.lock.")
        return 1
    print("\npubspec.lock OK: nenhuma mudança de versão major.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
