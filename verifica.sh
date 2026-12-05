#!/usr/bin/env bash
# verifica.sh — a suíte do p10-query-lab.
#
# A tese do projeto é que a MESMA pergunta, respondida em oito linguagens
# sobre três modelos de dados, tem de dar a MESMA resposta. Este script é o
# que torna isso verificável em vez de afirmado.
#
# Nunca `set -e`: ele aborta no primeiro `[ ]` falso e a suíte vira "para no
# primeiro erro" em vez de "relata todos". Cada caso checa seu próprio
# retorno.
set -uo pipefail

cd "$(dirname "$0")"

# `build/` e ignorado pelo git. Criar aqui: esta falha aconteceu no p13 e no
# p05, porque o diretorio existia na minha maquina de trabalho anterior e a
# suite dependia disso sem dar para notar.
mkdir -p build

OK=0
FALHOU=0
PULADO=0

# QLAB_EXIGE=1 transforma todo "pulado" em FALHA.
#
# Local, pular e certo: o projeto depende de bancos que nao cabem em qualquer
# maquina. No CI, pular e PERIGOSO -- se o Postgres nao subir, a suite
# passaria verde tendo verificado um terco do que diz verificar, e o log
# esconderia isso entre os ok.
#
# E a mesma licao do job do AutoHotkey no p12: falhar ALTO quando a
# dependencia nao apareceu, em vez de deixar o teste reportar a ausencia como
# se fosse resultado.
EXIGE="${QLAB_EXIGE:-0}"

verde()    { printf '\033[32m%s\033[0m' "$1"; }
vermelho() { printf '\033[31m%s\033[0m' "$1"; }
cinza()    { printf '\033[90m%s\033[0m' "$1"; }

passa()  { printf '  %s    %s\n' "$(verde ok)" "$1"; OK=$((OK+1)); }
falha()  { printf '  %s %s\n' "$(vermelho FALHA)" "$1"; FALHOU=$((FALHOU+1)); }
pula() {
    if [ "$EXIGE" = "1" ]; then
        printf '  %s  %s\n' "$(vermelho FALHA)" "$1 (QLAB_EXIGE=1)"
        FALHOU=$((FALHOU+1))
    else
        printf '  %s  %s\n' "$(cinza pulado)" "$1"
        PULADO=$((PULADO+1))
    fi
}

# `dispensa` e um pulado que NAO falha nem sob QLAB_EXIGE=1 -- e existe para
# exatamente um caso.
#
# A JUSTIFICATIVA MUDOU, e a versao anterior esta aqui porque o erro e
# instrutivo:
#
#   ERA: "a imagem do Oracle tem 13,8 GB e o runner do GitHub tem cerca de
#   14 GB de disco, entao nao cabe". A primeira metade era medida; a segunda
#   eu afirmei de memoria.
#
#   O CI mede o disco num passo proprio -- que eu escrevi para dar EVIDENCIA a
#   essa afirmacao -- e o resultado foi 91 GB LIVRES. A imagem cabe com folga,
#   e o passo imprimiu o aviso de reavaliar que eu havia deixado nele.
#
#   E AGORA: o PL/SQL roda no CI, num job SEPARADO (`plsql`). A dispensa vale
#   para o job das consultas, onde baixar 13,8 GB atrasaria a verificacao das
#   outras sete linguagens e faria uma falha de rede aparecer como falha
#   delas.
#
# A licao e a de sempre neste projeto: a medicao que eu criei para confirmar o
# que eu dizia refutou o que eu dizia.
#
# A alternativa seria baixar o EXIGE para todos os pulados, e seria pior: o
# EXIGE existe porque uma suite que passa verde tendo verificado um terco do
# que promete e mais perigosa que uma que falha.
#
# Entao a dispensa:
#
#   * exige `QL_SEM_ORACLE=1`, posta explicitamente por quem roda;
#   * imprime "dispensado" e nao "pulado", com o motivo na linha;
#   * e e CONTADA separadamente no resumo, para nao se esconder entre os ok.
#
# Localmente, sem a variavel, o Oracle ausente volta a ser um pulado normal --
# e com QLAB_EXIGE=1 volta a ser falha.
DISPENSADO=0
dispensa() {
    printf '  %s  %s\n' "$(cinza dispensado)" "$1"
    DISPENSADO=$((DISPENSADO+1))
}

secao() { printf '\n%s\n' "$(cinza "$1")"; }

# `tem` existe para a suíte PULAR, e não falhar, quando um motor não está
# instalado. É deliberado: o p10 depende de bancos que não cabem todos em
# qualquer máquina, e uma suíte que falha por ausência de Oracle não
# distingue "quebrou" de "não tem".
tem() { command -v "$1" >/dev/null 2>&1; }

printf '\n%s\n' '=============================================================='
printf '%s\n' 'query-lab — a mesma pergunta, oito linguagens'
printf '%s\n' '=============================================================='

# ---------------------------------------------------------------------------
secao 'python/referencia.py — a resposta de referência'

if ! tem python3; then
    pula 'python3 ausente: a referência não pode ser conferida'
else
    saida=$(python3 python/referencia.py alcance 2>&1); ret=$?
    if [ $ret -eq 0 ] && printf '%s' "$saida" | grep -q '5 pessoa'; then
        passa 'alcance a 3 saltos acha 5 pessoas'
    else
        falha "alcance: retorno=$ret"
    fi

    # Gabi esta a 4 saltos e TEM de ficar fora. E o teste que o limite de 3
    # existe para fazer: um off-by-one na contagem a incluiria.
    if ! printf '%s' "$saida" | grep -q 'Gabi'; then
        passa 'Gabi (4 saltos) fica fora do limite de 3'
    else
        falha 'Gabi apareceu dentro do limite de 3'
    fi

    # Joao, Kelly e Lucas estao em componente separado: nenhum caminho.
    if ! printf '%s' "$saida" | grep -qE 'Joao|Kelly|Lucas'; then
        passa 'o componente desconexo fica fora'
    else
        falha 'alguem do componente desconexo apareceu'
    fi

    saida=$(python3 python/referencia.py caminho 2>&1); ret=$?
    if [ $ret -eq 0 ] && printf '%s' "$saida" | grep -q '4 saltos'; then
        passa 'menor caminho até Gabi tem 4 saltos'
    else
        falha "caminho: retorno=$ret"
    fi

    # A referencia gravada tem de ser IGUAL a recalculada. Se divergir, o
    # arquivo esperado esta velho -- e todas as outras implementacoes estariam
    # sendo conferidas contra uma resposta obsoleta.
    atual=$(python3 python/referencia.py alcance --json 2>/dev/null)
    if [ "$atual" = "$(cat dados/esperado/alcance.json)" ]; then
        passa 'dados/esperado/alcance.json está em dia'
    else
        falha 'o esperado gravado divergiu: rode --gravar'
    fi
fi

# ---------------------------------------------------------------------------
secao 'sql/ — SQL ANSI, o MESMO arquivo em dois motores'

esperado_sql='Bruno|1
Carla|1
Diego|2
Elisa|2
Fabio|3'

if ! tem sqlite3; then
    pula 'sqlite3 ausente'
else
    db=$(mktemp -u).db
    if sqlite3 "$db" < sql/esquema.sql 2>/dev/null \
       && sqlite3 "$db" < sql/carga.sql 2>/dev/null; then
        passa 'o esquema ANSI carrega no SQLite'
    else
        falha 'o esquema não carregou no SQLite'
    fi

    obtido=$(sqlite3 -noheader -list "$db" < sql/alcance.sql 2>&1)
    if [ "$obtido" = "$esperado_sql" ]; then
        passa 'o CTE recursivo bate com a referência (SQLite)'
    else
        falha "SQLite divergiu: $(printf '%s' "$obtido" | tr '\n' ' ')"
    fi
    rm -f "$db"
fi

if ! tem psql; then
    pula 'psql ausente'
elif ! sudo -n -u postgres psql -tAc 'select 1' >/dev/null 2>&1; then
    pula 'postgres não responde (service postgresql start)'
else
    pg() { sudo -n -u postgres psql -q -v ON_ERROR_STOP=1 -d qlab "$@"; }

    sudo -n -u postgres psql -q -c 'DROP DATABASE IF EXISTS qlab' \
        -c 'CREATE DATABASE qlab' >/dev/null 2>&1

    if pg -f sql/esquema.sql >/dev/null 2>&1 \
       && pg -f sql/carga.sql >/dev/null 2>&1; then
        passa 'o MESMO esquema carrega no PostgreSQL, sem alteração'
    else
        falha 'o esquema não carregou no PostgreSQL'
    fi

    obtido=$(sudo -n -u postgres psql -tA -F'|' -d qlab -f sql/alcance.sql 2>&1)
    if [ "$obtido" = "$esperado_sql" ]; then
        passa 'o MESMO .sql dá a MESMA resposta no PostgreSQL'
    else
        falha "PostgreSQL divergiu: $(printf '%s' "$obtido" | tr '\n' ' ')"
    fi

    # -----------------------------------------------------------------------
    secao 'plpgsql/ — a procedure, e a atomicidade'

    if pg -f plpgsql/transferir.sql >/dev/null 2>&1; then
        passa 'a procedure compila'
    else
        falha 'a procedure não compila'
    fi

    # O retorno capturado ANTES de qualquer cano: medir `$?` depois de um
    # `| grep` mede o grep. Esse erro ja apareceu tres vezes neste portfolio.
    saida=$(pg -f plpgsql/testa.sql 2>&1); ret=$?
    if [ $ret -eq 0 ] && printf '%s' "$saida" | grep -q '8 passaram, 0 falharam'; then
        passa 'os 8 testes da procedure passam'
    else
        falha "testes da procedure: retorno=$ret"
        printf '%s\n' "$saida" | sed 's/^/        /' | tail -6
    fi

    # QL004 e capturavel por WHEN OTHERS, e P0004 (assert_failure) nao e.
    # Este teste existe porque a primeira versao usava P0001..P0004 achando
    # que a classe P0 era livre -- e tres das quatro colisoes passaram nos
    # testes, porque o teste conferia o mesmo codigo errado.
    if ! grep -q "ERRCODE = 'P000" plpgsql/transferir.sql; then
        passa 'nenhum ERRCODE da classe P0 (colidiria com os do PostgreSQL)'
    else
        falha 'voltou a usar P0***: P0004 é assert_failure e WHEN OTHERS não pega'
    fi
fi

# ---------------------------------------------------------------------------
secao 'dados/ — as duas fontes do dominio concordam?'

# Este teste existe porque elas JA divergiram: `saldo_inicial` foi
# acrescentado ao esquema SQL e esquecido no CSV, e tres implementacoes
# passaram a rodar com um dominio diferente das outras sem que nada acusasse.
# O sintoma apareceu so quando o Kuzu achou 3 campos onde o esquema prometia
# 4 -- por acidente, nao por verificacao.
if ! tem python3; then
    pula 'python3 ausente'
else
    saida=$(python3 python/confere_carga.py 2>&1); ret=$?
    if [ $ret -eq 0 ]; then
        passa 'dados/*.csv e sql/carga.sql declaram o mesmo dominio'
    else
        falha 'as duas fontes do dominio divergem'
        printf '%s\n' "$saida" | sed 's/^/        /' | tail -6
    fi
fi

# ---------------------------------------------------------------------------
# Os tres motores embarcados vivem num venv, porque o Ubuntu 26.04 marca o
# Python do sistema como externally-managed (PEP 668) e recusa `pip install`
# global. O venv e gitignorado: ele e ambiente, nao codigo.
PY=.venv/bin/python

secao 'cypher/ — travessia como primitiva da linguagem'

if [ ! -x "$PY" ]; then
    pula 'venv ausente: python3 -m venv .venv && .venv/bin/pip install kuzu rdflib graphql-core owlrl'
elif ! "$PY" -c 'import kuzu' 2>/dev/null; then
    pula 'kuzu ausente no venv'
else
    obtido=$("$PY" cypher/roda.py alcance --json 2>&1)
    if [ "$obtido" = "$(cat dados/esperado/alcance.json)" ]; then
        passa 'Cypher da a MESMA resposta, byte a byte'
    else
        falha "Cypher divergiu: $(printf '%s' "$obtido" | tr -d ' \n' | head -c 90)"
    fi

    # O caminho e VALIDADO, nao comparado: medido que `SHORTEST` e `ALL
    # SHORTEST` devolvem caminhos DIFERENTES e os dois corretos, porque o
    # menor caminho nao e unico. Comparar literalmente testaria a ordem
    # interna do motor e reprovaria resposta certa.
    if "$PY" cypher/roda.py caminho --json 2>/dev/null \
         | python3 python/valida_caminho.py --saltos 4 --rotulo Cypher; then
        :
    else
        FALHOU=$((FALHOU+1))
    fi
    OK=$((OK+1))
fi

secao 'sparql/ — property path, e a inferencia que os outros nao fazem'

if [ ! -x "$PY" ] || ! "$PY" -c 'import rdflib' 2>/dev/null; then
    pula 'rdflib ausente no venv'
else
    obtido=$("$PY" sparql/roda.py alcance --json 2>&1)
    if [ "$obtido" = "$(cat dados/esperado/alcance.json)" ]; then
        passa 'SPARQL da a MESMA resposta, byte a byte'
    else
        falha "SPARQL divergiu: $(printf '%s' "$obtido" | tr -d ' \n' | head -c 90)"
    fi

    # SPARQL 1.1 NAO tem caminho limitado: `{1,3}` e erro de sintaxe, porque o
    # quantificador saiu da recomendacao final. Este teste trava a afirmacao:
    # se uma versao futura do rdflib aceitar, o teste falha e o README precisa
    # ser corrigido -- em vez de ficar desatualizado em silencio.
    if "$PY" -c '
import sys, rdflib
g = rdflib.Graph()
g.parse(data="@prefix : <http://e/> . :a :p :b .", format="turtle")
try:
    g.query("SELECT ?x WHERE { <http://e/a> <http://e/p>{1,3} ?x }")
    sys.exit(1)
except Exception:
    sys.exit(0)
' 2>/dev/null; then
        passa 'SPARQL 1.1 recusa {1,3}, como o padrao manda'
    else
        falha 'o motor ACEITOU {1,3}: o README afirma que o padrao nao tem'
    fi

    # A inferencia tem de MUDAR a resposta, senao nao demonstra nada. A
    # primeira versao punha o fato deduzido a 6 saltos da origem, longe demais
    # para entrar no limite de 3, e a resposta nao mudava.
    saida=$("$PY" sparql/roda.py inferencia --json 2>&1)
    if printf '%s' "$saida" | grep -q '"Joao"' \
       && printf '%s' "$saida" | grep -q '"Kelly"'; then
        passa 'a inferencia traz Joao e Kelly por DEDUCAO'
    else
        falha 'a inferencia nao mudou a resposta'
    fi
fi

secao 'graphql/ — o que o modelo NAO expressa'

if [ ! -x "$PY" ] || ! "$PY" -c 'import graphql' 2>/dev/null; then
    pula 'graphql-core ausente no venv'
else
    # A "saida 2" acerta, e e justamente o ponto: ela acerta porque a
    # travessia roda em Python.
    obtido=$("$PY" graphql/roda.py alcance --json 2>&1)
    if [ "$obtido" = "$(cat dados/esperado/alcance.json)" ]; then
        passa 'o campo alcance() acerta -- resolvendo em Python'
    else
        falha 'o campo alcance() divergiu'
    fi

    # A "saida 1" tem de ERRAR, e o teste verifica o erro ESPERADO. Se o
    # aninhamento a mao passasse a dar a resposta certa, a tese do README
    # estaria errada e este teste e que avisaria.
    saida=$("$PY" graphql/roda.py aninhado --json 2>&1)
    if printf '%s' "$saida" | grep -q '"tem_a_origem": true'; then
        passa 'o aninhamento a mao traz a ORIGEM de volta (ciclo)'
    else
        falha 'o aninhamento nao reproduziu o ciclo que o README descreve'
    fi

    if printf '%s' "$saida" | grep -q '"ciclos": [1-9]'; then
        passa 'e tem caminho com repeticao, que nenhum tipo impede'
    else
        falha 'nenhum ciclo no aninhamento: o README descreve outro resultado'
    fi

    # A selecao rica tem de funcionar: e o lado em que GraphQL GANHA, e
    # mostrar so o lado em que ele perde seria escolher a prova.
    if "$PY" graphql/roda.py selecao --json 2>/dev/null \
         | grep -q '"saldo": 834.75'; then
        passa 'a selecao rica traz 3 formas de dados numa requisicao'
    else
        falha 'a selecao rica falhou'
    fi
fi

# ---------------------------------------------------------------------------
secao 'jq/ — o modelo DOCUMENTO, sem esquema, sem índice, sem EXPLAIN'

# O projeto compara relacional, grafo e RDF. Faltava o quarto modelo, que e o
# mais comum em producao hoje e nao estava no plano: o DOCUMENTO.
#
# O jq e o caso extremo dele -- sem esquema, sem indice, sem otimizador e sem
# EXPLAIN. As outras secoes trazem o plano de cada motor; esta nao traz, e a
# ausencia e a informacao: aqui o desempenho e consequencia do codigo que
# alguem escreveu, nao de uma decisao que o motor tomou.
if ! tem jq; then
    pula 'jq ausente'
else
    JQA="--rawfile pessoas dados/pessoas.csv --rawfile amizades dados/amizades.csv"

    # 1. A MESMA RESPOSTA, byte a byte -- este projeto compara com `diff`, e
    #    nao com tolerancia, porque a pergunta tem UMA resposta certa.
    # shellcheck disable=SC2086
    if jq -n -f jq/alcance.jq $JQA > build/jq_alcance.json 2> build/jq.err; then
        if diff -q dados/esperado/alcance.json build/jq_alcance.json > /dev/null; then
            passa 'jq == o esperado, byte a byte (modelo documento, zero esquema)'
        else
            falha 'o jq divergiu da resposta esperada'
            diff dados/esperado/alcance.json build/jq_alcance.json | head -6 | sed 's/^/        /'
        fi
    else
        falha 'o jq falhou'
        head -4 build/jq.err | sed 's/^/        /'
    fi

    # 2. NENHUMA FERRAMENTA AUXILIAR: o jq parseia o proprio CSV.
    #
    #    Nao e detalhe. No p13 o `bc` nao tem string, e o shell TEM de recortar
    #    o registro. Se aqui houvesse `cut` ou `awk` no caminho, a comparacao
    #    mediria o shell e nao o jq.
    if grep -qE '^[^#]*\b(cut|awk|sed|python|perl)\b' jq/alcance.jq; then
        falha 'o jq/alcance.jq invoca ferramenta externa — mediria o shell'
    else
        passa 'o jq parseia o próprio CSV: nenhum cut/awk/python no caminho'
    fi

    # 3. AS MUTACOES.
    #
    #    O sql/alcance.sql declara TRES dificuldades que o Cypher resolve
    #    sozinho: espelhar a aresta, controlar o ciclo, contar os saltos.
    #    Todas reaparecem em jq, num paradigma sem relacao com SQL -- e isso e
    #    a tese do projeto medida outra vez: a dificuldade esta no MODELO, nao
    #    na sintaxe. Cada uma ganha um mutante que TEM de quebrar.
    if ! python3 dados/gera_mutantes.py; then
        falha 'não consegui gerar os mutantes do jq'
    else
        # 3a. O CICLO. O grafo tem ciclo (1-2-4-6-5-3-1); sem `visto` a
        #     resposta sai errada e a propria Ana reaparece.
        # shellcheck disable=SC2086
        timeout 60 jq -n -f build/m2_sem_visto.jq $JQA > build/m2.json 2>&1
        if diff -q dados/esperado/alcance.json build/m2.json > /dev/null 2>&1; then
            falha 'sem o controle de ciclo a resposta não mudou — a guarda não é exercida'
        elif grep -q '"Ana"' build/m2.json; then
            passa 'sem o controle de ciclo, a própria Ana reaparece na resposta'
        else
            passa 'sem o controle de ciclo a resposta quebra'
        fi

        # 3b. A CONTAGEM. A Gabi esta a QUATRO saltos de proposito, e um
        #     off-by-one a inclui.
        # shellcheck disable=SC2086
        timeout 60 jq -n -f build/m3_offbyone.jq $JQA > build/m3.json 2>&1
        if grep -q '"Gabi"' build/m3.json; then
            passa 'o off-by-one no limite de saltos inclui a Gabi (que está a 4)'
        else
            falha 'o off-by-one não mudou a resposta — o limite não é exercido'
        fi

        # 3c. O ESPELHAMENTO -- e aqui ha um achado sobre o CORPUS do projeto,
        #     e nao sobre o jq.
        #
        #     Partindo da Ana, remover o espelho NAO MUDA NADA. Medido, e nao
        #     so em jq: o mesmo mutante aplicado ao sql/alcance.sql tambem nao
        #     muda nada.
        #
        #     A causa: a Ana tem o MENOR id e o esquema declara
        #     `CHECK (a < b)`. Toda aresta aponta para id maior, por
        #     RESTRICAO, entao toda travessia a partir dela sobe -- e nenhuma
        #     aresta e atravessada ao contrario.
        #
        #     A dificuldade numero 1 que o projeto declara nunca era exercida
        #     por NENHUMA implementacao. Partindo da Gabi (id 7) o espelho e
        #     carga util: 7 pessoas com ele, 2 sem.
        # shellcheck disable=SC2086
        timeout 60 jq -n -f build/m1_sem_espelho.jq $JQA > build/m1_ana.json 2>&1
        if diff -q dados/esperado/alcance.json build/m1_ana.json > /dev/null 2>&1; then
            passa 'partindo da Ana, remover o espelho NÃO muda nada (achado, não defeito)'
            echo '        A Ana tem o menor id e o esquema declara CHECK (a < b):'
            echo '        toda travessia a partir dela sobe de id, e nenhuma aresta'
            echo '        e atravessada ao contrario. Medido tambem no SQL.'
        else
            falha 'o espelho passou a importar partindo da Ana — o corpus mudou'
        fi

        # shellcheck disable=SC2086
        certo=$(timeout 60 jq -n -f jq/alcance.jq --arg nome_inicio Gabi $JQA | jq -r 'length' 2>/dev/null)
        # shellcheck disable=SC2086
        mut=$(timeout 60 jq -n -f build/m1_sem_espelho.jq --arg nome_inicio Gabi $JQA | jq -r 'length' 2>/dev/null)
        if [ "$certo" = "7" ] && [ "$mut" = "2" ]; then
            passa "partindo da Gabi o espelho vale $certo pessoas contra $mut — a guarda É exercida"
        else
            falha "partindo da Gabi esperava 7 contra 2, e deu $certo contra $mut"
        fi
    fi

    # 4. VALIDACAO CRUZADA entre dois modelos de dados, numa pergunta que o
    #    corpus nao cobria.
    dbg=build/gabi.db
    rm -f "$dbg"
    if tem sqlite3 && sqlite3 "$dbg" < sql/esquema.sql 2>/dev/null && sqlite3 "$dbg" < sql/carga.sql 2>/dev/null; then
        # `sql/carga.sql`, e nao um `.import` do CSV. A primeira tentativa
        # usava `.import`, e as linhas que eu quis inserir foram RECUSADAS em
        # silencio pelo `CHECK (a < b)`. Com o stderr suprimido, o banco ficou
        # com duas arestas em vez de quatro e a consulta respondeu sem erro --
        # foi assim que o achado apareceu, e e tambem como ele quase passou
        # por outra coisa.
        sed "s/nome = 'Ana'/nome = 'Gabi'/" sql/alcance.sql > build/sql_gabi.sql
        sqlite3 -noheader -list "$dbg" < build/sql_gabi.sql 2>/dev/null | tr '|' '/' | sort > build/sql_gabi.txt
        # shellcheck disable=SC2086
        jq -n -f jq/alcance.jq --arg nome_inicio Gabi $JQA | jq -r '.[] | "\(.nome)/\(.saltos)"' | sort > build/jq_gabi.txt
        if [ -s build/sql_gabi.txt ] && diff -q build/sql_gabi.txt build/jq_gabi.txt > /dev/null 2>&1; then
            passa 'partindo da Gabi, jq (documento) == SQL (relacional), pessoa a pessoa'
        else
            falha 'jq e SQL discordam partindo da Gabi'
            diff build/sql_gabi.txt build/jq_gabi.txt | head -6 | sed 's/^/        /'
        fi
    else
        pula 'validação cruzada jq×SQL partindo da Gabi (sqlite ausente)'
    fi
fi
# ---------------------------------------------------------------------------
secao 'tsql/ — T-SQL no SQL Server, e o que o dialeto cobra'

# O gate tem DOIS niveis, e os dois sao necessarios: `docker` pode existir sem
# o daemon responder (e, no WSL2, o daemon morre junto com a VM -- medido: o
# conteiner some 9 s depois de a VM reiniciar, com exit 255 e sem mensagem).
# Testar so o comando daria FALHA onde o certo e PULAR.
if ! tem docker || ! docker info >/dev/null 2>&1; then
    pula 'docker ausente ou sem daemon: T-SQL precisa do contêiner do SQL Server'
    pula 'tsql/transferir.sql (os 11 casos)'
elif ! docker image inspect mcr.microsoft.com/mssql/server:2022-latest >/dev/null 2>&1      && [ "${QL_BAIXA_IMAGENS:-0}" != 1 ]; then
    # A imagem tem ~1,5 GB. Baixar sem avisar, de dentro de uma suite de
    # teste, seria gastar a banda de quem rodou sem pedir -- entao a suite
    # PULA e diz como habilitar.
    pula 'imagem do SQL Server ausente (~1,5 GB): QL_BAIXA_IMAGENS=1 para baixar'
    pula 'tsql/transferir.sql (os 11 casos)'
else
    # O retorno capturado ANTES de qualquer cano, como no plpgsql: medir `$?`
    # depois de um `| grep` mede o grep. Esse erro ja apareceu tres vezes
    # neste portfolio.
    saida=$(bash tsql/roda.sh 2>&1); ret=$?

    # O esquema ANSI rodando no TERCEIRO motor e uma afirmacao que
    # `sql/esquema.sql` faz no proprio cabecalho. Aqui ela e VERIFICADA: se o
    # arquivo precisasse de uma linha de T-SQL, a carga nao completaria.
    if printf '%s' "$saida" | grep -q '(12 rows affected)'; then
        passa 'o MESMO sql/esquema.sql e sql/carga.sql rodam no SQL Server, sem alteração'
    else
        falha 'o esquema ANSI não carregou no SQL Server'
    fi

    if [ $ret -eq 0 ] && printf '%s' "$saida" | grep -q '11 passaram, 0 falharam'; then
        passa 'os 11 casos da procedure T-SQL passam (7 iguais ao PL/pgSQL + 4 do dialeto)'
    else
        falha "testes da procedure T-SQL: retorno=$ret"
        printf '%s
' "$saida" | sed 's/^/        /' | tail -8
    fi

    # Os numeros de erro do usuario TEM de ser >= 50000 no SQL Server, e isso
    # e verificado no ARQUIVO e nao so no motor: um `THROW 4002` compila e
    # falha apenas na execucao, com mensagem que nao menciona a fronteira.
    if ! grep -qE 'THROW +[0-9]{1,4},' tsql/transferir.sql; then
        passa 'todo THROW usa número >= 50000 (abaixo disso pertence ao SQL Server)'
    else
        falha 'há THROW com número < 50000: esses são reservados ao motor'
    fi
fi

# ---------------------------------------------------------------------------
secao 'plsql/ — PL/SQL no Oracle, o mais estrito dos três'

if ! tem docker || ! docker info >/dev/null 2>&1; then
    pula 'docker ausente ou sem daemon: PL/SQL precisa do contêiner do Oracle'
    pula 'plsql/transferir.sql (os 11 casos)'
elif [ "${QL_SEM_ORACLE:-0}" = 1 ]; then
    dispensa 'Oracle: 13,8 GB de imagem rodam no job `plsql`, separado deste'
    dispensa 'plsql/transferir.sql (os 11 casos) — verificado lá, não aqui'
elif ! docker image inspect container-registry.oracle.com/database/free:latest >/dev/null 2>&1 \
     && [ "${QL_BAIXA_IMAGENS:-0}" != 1 ]; then
    pula 'imagem do Oracle ausente (13,8 GB): QL_BAIXA_IMAGENS=1 para baixar'
    pula 'plsql/transferir.sql (os 11 casos)'
else
    # A tradução da carga é testada ANTES do banco, porque ela é Python puro e
    # uma falha nela apareceria, dentro do banco, como "dado faltando" -- com
    # mensagem sobre regra de negócio em vez de sobre a tradução.
    n_inserts=$(python3 plsql/traduz_carga.py | grep -c '^INSERT')
    if [ "$n_inserts" = 33 ]; then
        passa 'traduz_carga.py deriva as 33 linhas de sql/carga.sql (o Oracle não aceita VALUES multilinha)'
    else
        falha "traduz_carga.py derivou $n_inserts linhas, esperado 33"
    fi

    saida=$(bash plsql/roda.sh 2>&1); ret=$?

    if [ $ret -eq 0 ] && printf '%s' "$saida" | grep -q '11 passaram, 0 falharam'; then
        passa 'os 11 casos da procedure PL/SQL passam (7 iguais aos outros + 4 do dialeto)'
    else
        falha "testes da procedure PL/SQL: retorno=$ret"
        printf '%s\n' "$saida" | sed 's/^/        /' | tail -10
    fi

    # A faixa do usuário no Oracle é -20000..-20999, e sair dela faz o próprio
    # RAISE_APPLICATION_ERROR estourar com ORA-21000 -- medido no caso 9.
    #
    # Verificado no ARQUIVO e não só no motor, porque um código fora da faixa
    # COMPILA e falha apenas quando aquele caminho executa: um erro de regra
    # de negócio rara ficaria quebrado sem ninguém ver.
    fora=$(grep -oE 'RAISE_APPLICATION_ERROR\(\s*-[0-9]+' plsql/transferir.sql \
           | grep -oE '[0-9]+' \
           | awk '$1 < 20000 || $1 > 20999' | wc -l)
    if [ "$fora" = 0 ]; then
        passa 'todo RAISE_APPLICATION_ERROR está na faixa -20000..-20999'
    else
        falha "há $fora RAISE_APPLICATION_ERROR fora da faixa do usuário (daria ORA-21000)"
    fi
fi

printf '\n%s\n' '=============================================================='
resumo="$(verde "$OK") passaram, $FALHOU falharam"
[ "$PULADO" -gt 0 ]     && resumo="$resumo, $(cinza "$PULADO") pulado(s)"
[ "$DISPENSADO" -gt 0 ] && resumo="$resumo, $(cinza "$DISPENSADO") dispensado(s)"
printf '  %s\n' "$resumo"
printf '%s\n\n' '=============================================================='

[ "$FALHOU" -eq 0 ]
