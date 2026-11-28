# Filtro com parâmetros padrão

## Objetivo

Medir o Random Forest com parâmetros fixos (p* 0,50, fração 0,35, 4 variáveis por divisão), sem busca a cada ciclo.

## Configuração

WIN$, M15, OHLC de 1 minuto, de 02/01/2023 a 30/10/2026, depósito de R$ 20.000. `InpModoFiltro` padrão.

## Resultado

| | Sem custos | Com custos |
|---|---|---|
| Operações | 604 | 604 |
| Lucro líquido | R$ 6.179,00 | R$ 4.364,00 |
| Fator de lucro | 1,21 | 1,15 |
| Rebaixamento máximo | R$ 1.738,80 | R$ 1.942,80 |
| Fator de recuperação | 3,33 | 2,25 |

Foram 48 ciclos de retreino. O filtro superou a regra sem filtro em fator de recuperação em 27 deles. A AUC fora da amostra teve média de 0,68.

## Arquivos

- `parametros.set`: parâmetros diferentes do padrão
- `relatorio.htm`: relatório do Testador de Estratégias, com os gráficos ao lado
- `operacoes.csv`: cada operação, com e sem custos
- `ciclos.csv`: parâmetros escolhidos, validação, AUC e importância das variáveis em cada ciclo
- `sinais.csv`: cada candidato avaliado, com as 17 variáveis, P e a decisão
- `diario.txt`: linhas do robô e do Testador no diário
