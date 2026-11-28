# Demonstração do filtro, com diário detalhado

## Objetivo

Deixar visível, no diário, o treino do modelo e a decisão dele sobre cada candidato. É o teste que usamos para mostrar o robô funcionando.

## Configuração

WIN$, M15, OHLC de 1 minuto, de 03/08/2026 a 30/10/2026, depósito de R$ 20.000. Filtro otimizado e diário detalhado.

## Resultado

O robô treina no primeiro pregão (`[CICLO 1]`: 1.797 candidatos em 120 pregões, treino em 4,4 s) e retreina a cada 20 pregões. No período, o modelo aceitou 66 candidatos e recusou 644; cada decisão aparece como `[FILTRO] ... aceita pelo modelo: P 0.61 >= p* 0.550` ou `recusada`. O resultado destes três meses (fator de lucro 0,82 sem custos, em 66 operações) é uma amostra pequena; a avaliação está nos testes 01 a 03.

## Arquivos

- `parametros.set`: parâmetros diferentes do padrão
- `relatorio.htm`: relatório do Testador de Estratégias, com os gráficos ao lado
- `operacoes.csv`: cada operação, com e sem custos
- `ciclos.csv`: parâmetros escolhidos, validação, AUC e importância das variáveis em cada ciclo
- `sinais.csv`: cada candidato avaliado, com as 17 variáveis, P e a decisão
- `diario.txt`: linhas do robô e do Testador no diário
