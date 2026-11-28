# Filtro otimizado

## Objetivo

Medir o robô como proposto: a cada ciclo, 78 combinações de parâmetros são avaliadas na validação e a melhor opera os 20 pregões seguintes.

## Configuração

WIN$, M15, OHLC de 1 minuto, de 02/01/2023 a 30/10/2026, depósito de R$ 20.000. `InpModoFiltro` otimizado (padrão do robô).

## Resultado

| | Sem custos | Com custos |
|---|---|---|
| Operações | 813 | 813 |
| Lucro líquido | R$ 6.562,40 | R$ 4.108,40 |
| Fator de lucro | 1,15 | 1,09 |
| Rebaixamento máximo | R$ 2.074,20 | R$ 2.182,20 |
| Fator de recuperação | 3,01 | 1,88 |

Dos 48 ciclos, 40 tiveram alguma combinação aprovada; nos outros 8 o robô não operou. O filtro superou a regra sem filtro em 23 dos 48. Nos ciclos aprovados, o fator de lucro médio na validação foi 1,90, bem acima do que se viu fora da amostra.

## Arquivos

- `parametros.set`: parâmetros diferentes do padrão
- `relatorio.htm`: relatório do Testador de Estratégias, com os gráficos ao lado
- `operacoes.csv`: cada operação, com e sem custos
- `ciclos.csv`: parâmetros escolhidos, validação, AUC e importância das variáveis em cada ciclo
- `sinais.csv`: cada candidato avaliado, com as 17 variáveis, P e a decisão
- `diario.txt`: linhas do robô e do Testador no diário
