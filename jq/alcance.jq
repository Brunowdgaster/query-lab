# alcance.jq -- "quem esta a ate 3 saltos de amizade de Ana?", no modelo
# DOCUMENTO.
#
#     jq -n -f jq/alcance.jq \
#        --rawfile pessoas dados/pessoas.csv \
#        --rawfile amizades dados/amizades.csv
#
#     # e, para exercer o espelhamento da aresta:
#     jq -n -f jq/alcance.jq --arg nome_inicio Gabi ...
#
# ## Por que jq entra num projeto sobre modelos de dados
#
# O projeto compara o mesmo grafo em tres modelos: relacional (SQL), grafo
# (Cypher) e RDF (SPARQL). Faltava o quarto, que e o mais comum em producao
# hoje e nao estava no plano: o DOCUMENTO.
#
# E o jq e o caso extremo dele. Nao ha:
#
#   * esquema -- nada declara que `amizades` tem `a` e `b`;
#   * indice -- nenhuma estrutura e pre-construida;
#   * otimizador -- o programa roda como escrito;
#   * `EXPLAIN` -- nao ha plano para explicar, porque nao ha plano.
#
# Os outros arquivos deste projeto trazem `EXPLAIN` de cada motor. Este nao
# traz, e a AUSENCIA e a informacao: no modelo documento o desempenho e uma
# consequencia do codigo que alguem escreveu, nao de uma decisao que o motor
# tomou.
#
# ## As tres dificuldades do SQL reaparecem, e e isso que prova a tese
#
# O `sql/alcance.sql` lista tres coisas que o Cypher resolve sozinho e o SQL
# nao: espelhar a aresta, controlar o ciclo, contar os saltos.
#
# Todas as tres reaparecem aqui, num paradigma que nao tem nada a ver com SQL.
# Isso e o argumento central do projeto medido de novo: a dificuldade esta no
# MODELO DE DADOS, nao na sintaxe. Qualquer modelo sem travessia nativa paga as
# mesmas tres contas.
#
# E o jq acrescenta uma quarta:
#
#   4. NAO HA ESTADO MUTAVEL. Nao da para marcar um no como visitado num
#      conjunto que persiste; o conjunto tem de ser passado adiante a cada
#      passo. O `until` abaixo carrega um objeto {visto, fronteira, salto}
#      porque e o unico jeito de ter memoria num pipeline de transformacao.
#
# ## O contraste com o bc, no p13
#
# O `bc` nao tem string, e por isso o shell recorta o registro e o bc so
# calcula. O jq TEM string, e faz o trabalho todo: ele parseia o proprio CSV.
#
# Nenhuma ferramenta auxiliar entra aqui -- nem `cut`, nem `awk`, nem Python.
# Isso importa porque sem isso a comparacao mediria o shell, e nao o jq.
#
# ## Versao
#
# Escrito para jq >= 1.6: usa `--rawfile`, `transpose`, `until` e `INDEX`-like
# reducao, todos presentes desde 1.6. Medido em 1.8.1.

# --------------------------------------------------------------------------
# CSV -> lista de objetos, em jq puro.
#
# O cabecalho da as chaves. `transpose` casa cabecalho com campos, e isso e
# honestamente o que um `csv` de verdade NAO faz: nao ha tratamento de campo
# com virgula entre aspas, porque estes dados nao tem, e fingir um parser
# completo seria afirmar mais do que foi feito.
# --------------------------------------------------------------------------
def csv2obj:
  split("\n")
  | map(select(length > 0))
  | (.[0] | split(",")) as $cabecalho
  | .[1:]
  | map(split(",") | [$cabecalho, .] | transpose | map({(.[0]): .[1]}) | add);

# --------------------------------------------------------------------------
# DIFICULDADE 1: espelhar a aresta.
#
# A amizade nao e dirigida e o CSV guarda um sentido. Em SQL isso custa dois
# JOIN ou um UNION por passo; aqui custa gravar as duas direcoes ao montar a
# adjacencia. O custo mudou de lugar, nao desapareceu.
#
# `.[$k] += [$v]` funciona com a chave ausente porque `null + [x]` e `[x]` em
# jq -- medido, nao suposto.
# --------------------------------------------------------------------------
def adjacencia($arestas):
  reduce $arestas[] as $e ({};
    .[$e.a] += [$e.b]
    | .[$e.b] += [$e.a]);

# --------------------------------------------------------------------------
# DIFICULDADES 2, 3 e 4: ciclo, contagem de saltos e ausencia de estado.
#
# O `visto` e um objeto id -> salto, e ele e a defesa contra TRES coisas ao
# mesmo tempo:
#
#   * o ciclo (1-2-4-6-5-3-1 existe nestes dados, e sem `visto` o laco nao
#     termina);
#   * a repeticao -- o Fabio e alcancavel por DOIS caminhos de 3 saltos
#     (1-2-4-6 e 1-3-5-6), e sem deduplicacao ele sairia duas vezes;
#   * o salto MINIMO -- so a primeira vez que um no e visto conta, e e por
#     isso que `visto` nunca e sobrescrito.
#
# O `until` para por duas razoes, e as duas importam: alcancou o limite de
# saltos, OU a fronteira secou. A segunda e o que impede o laco infinito se o
# limite fosse grande; a primeira e o que da a resposta pedida.
# --------------------------------------------------------------------------
def alcance($adj; $inicio; $maxsaltos):
  { visto: { ($inicio): 0 }, fronteira: [$inicio], salto: 0 }
  | until(
      .salto >= $maxsaltos or (.fronteira | length) == 0;
      . as $e
      | ([ $e.fronteira[] as $n | ($adj[$n] // [])[] ] | unique) as $candidatos
      # `has` precisa da chave como argumento, e dentro de `map` o `.` e o
      # candidato -- entao a ligacao explicita `. as $c` e obrigatoria.
      # Sem ela, `$e.visto | has(tostring)` aplicaria tostring a `visto`.
      | ($candidatos | map(select(. as $c | ($e.visto | has($c)) | not))) as $novos
      | { visto: ($e.visto + (reduce $novos[] as $n ({}; .[$n] = $e.salto + 1))),
          fronteira: $novos,
          salto: ($e.salto + 1) }
    )
  | .visto;

# --------------------------------------------------------------------------
# A consulta.
# --------------------------------------------------------------------------
($pessoas | csv2obj) as $pessoas_obj
| ($amizades | csv2obj) as $arestas
| ($pessoas_obj | map({ (.id): .nome }) | add) as $nome_de
# O no inicial e PARAMETRO, e nao "Ana" fixo no codigo.
#
# Nao e generalidade gratuita: foi medido que comecar pela Ana faz a guarda de
# espelhamento da aresta nunca ser exercida. A Ana tem o menor id, o esquema
# relacional deste projeto declara `CHECK (a < b)`, e portanto TODA travessia a
# partir dela sobe de id -- nenhuma aresta e atravessada ao contrario.
#
# Comecar pela Gabi torna o espelho carga util, e e assim que a suite prova
# que ele esta sendo exercido.
# `$ARGS.named`, e nao `$nome_inicio` direto: o jq exige que TODO `$var`
# exista em tempo de COMPILACAO, e sem `--arg` o programa nao compila --
# nao e que a variavel fique nula, e que `jq: 1 compile error` aborta antes
# de ler uma linha dos dados. `$ARGS.named` sempre existe, e e por isso que
# o jq tem esse objeto.
| ($ARGS.named.nome_inicio // "Ana") as $quem
| ($pessoas_obj | map(select(.nome == $quem)) | .[0].id) as $ana
| adjacencia($arestas) as $adj
| alcance($adj; $ana; 3)
| to_entries
# salto 0 e a propria Ana, e a pergunta e "quem esta a ate 3 saltos DELA".
# Incluir a origem seria uma resposta diferente, e as outras sete
# implementacoes tambem a excluem.
| map(select(.value > 0))
| map({ nome: $nome_de[.key], saltos: .value })
| sort_by(.saltos, .nome)
