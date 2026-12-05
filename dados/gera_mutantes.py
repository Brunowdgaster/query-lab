#!/usr/bin/env python3
"""gera_mutantes.py — gera os mutantes do jq/alcance.jq, em build/.

## Por que um arquivo, e não um heredoc no verifica.sh

Porque a asserção de contagem é o que faz o teste de mutação valer algo, e ela
precisa de lógica de verdade. Uma mutação que **não muta** devolve verde sem
informação — é pior que mutação nenhuma, porque parece prova.

Aconteceu neste portfólio: no `p08`, o `sed` que deveria apagar um ajudante
acabou renomeando-o, mantendo a semântica antiga sob outro nome. O verde era
vazio.

Daí cada mutação abaixo exigir **exatamente uma** ocorrência do texto que
substitui, e o programa falhar em voz alta caso contrário.
"""

import io
import os
import sys

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

MUTANTES = [
    # Não espelhar a aresta. A amizade não é dirigida; guardar um sentido só
    # torna metade do grafo inalcançável -- mas SÓ quando a travessia precisa
    # descer de id, e é por isso que o teste parte da Gabi, e não da Ana.
    ("m1_sem_espelho",
     "    .[$e.a] += [$e.b]\n    | .[$e.b] += [$e.a]);",
     "    .[$e.a] += [$e.b]);"),

    # Não controlar o ciclo. O conjunto tem 1-2-4-6-5-3-1.
    ("m2_sem_visto",
     "| ($candidatos | map(select(. as $c | ($e.visto | has($c)) | not))) as $novos",
     "| $candidatos as $novos"),

    # Off-by-one no limite de saltos. A Gabi está a 4 de propósito.
    ("m3_offbyone",
     ".salto >= $maxsaltos or",
     ".salto > $maxsaltos or"),
]


def main():
    alvo = os.path.join(RAIZ, "jq", "alcance.jq")
    s = io.open(alvo, encoding="utf-8").read()
    saida = os.path.join(RAIZ, "build")
    os.makedirs(saida, exist_ok=True)

    for nome, velho, novo in MUTANTES:
        n = s.count(velho)
        if n != 1:
            print("o mutante %s casou %d vezes, e nao 1.\n"
                  "Uma mutacao que nao muta devolve verde sem informacao, "
                  "entao isto e falha e nao aviso." % (nome, n),
                  file=sys.stderr)
            return 1
        mutado = s.replace(velho, novo, 1)
        if mutado == s:
            print("o mutante %s nao alterou nada" % nome, file=sys.stderr)
            return 1
        io.open(os.path.join(saida, nome + ".jq"), "w",
                encoding="utf-8", newline="\n").write(mutado)

    return 0


if __name__ == "__main__":
    sys.exit(main())
