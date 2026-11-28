# Reprodutibilidade

## Objetivo

Conferir que, com a semente fixa, dois testes iguais dão o mesmo resultado.

## Configuração

Mesma configuração do teste `03_filtro_otimizado`, rodada de novo.

## Resultado

As 813 operações em `operacoes.csv` são idênticas às do teste 03, linha a linha. Em `ciclos.csv`, os parâmetros escolhidos, as métricas de validação, as AUCs e as importâncias também são idênticos; só muda a coluna com o tempo de treino.

## Arquivos

- `parametros.set`: parâmetros diferentes do padrão
- `relatorio.htm`: relatório do Testador de Estratégias, com os gráficos ao lado
- `operacoes.csv`: cada operação, com e sem custos
- `ciclos.csv`: parâmetros escolhidos, validação, AUC e importância das variáveis em cada ciclo
- `sinais.csv`: cada candidato avaliado, com as 17 variáveis, P e a decisão
- `diario.txt`: linhas do robô e do Testador no diário
