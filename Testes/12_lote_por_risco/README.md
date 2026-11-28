# Lote por risco

## Objetivo

Mostrar a fórmula de tamanho por risco variando o número de contratos, o que não acontece com R$ 20 mil.

## Configuração

WIN$, M15, OHLC de 1 minuto, de 03/08/2026 a 30/10/2026, depósito de R$ 100.000. Filtro otimizado, `InpModoLote` por risco e diário detalhado.

## Resultado

| Contratos | Operações |
|---|---|
| 1 | 41 |
| 2 | 11 |
| 3 | 7 |
| 4 | 6 |
| 5 | 2 |

O tamanho varia com o ATR do sinal e com o P do modelo (0,25% do capital, ou 0,50% quando P ≥ 0,65), sempre entre 1 e 5.

## Arquivos

- `parametros.set`: parâmetros diferentes do padrão
- `relatorio.htm`: relatório do Testador de Estratégias, com os gráficos ao lado
- `operacoes.csv`: cada operação, com e sem custos
- `ciclos.csv`: parâmetros escolhidos, validação, AUC e importância das variáveis em cada ciclo
- `sinais.csv`: cada candidato avaliado, com as 17 variáveis, P e a decisão
- `diario.txt`: linhas do robô e do Testador no diário
