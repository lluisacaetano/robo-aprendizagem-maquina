# Regra sem filtro

## Objetivo

Medir a regra DMI/ADX sozinha, com o modelo desligado. É a referência que isola o valor do Random Forest.

## Configuração

WIN$, M15, OHLC de 1 minuto, de 02/01/2023 a 30/10/2026, depósito de R$ 20.000. `InpModoFiltro` desligado.

## Resultado

| | Sem custos | Com custos |
|---|---|---|
| Operações | 2.672 | 2.672 |
| Lucro líquido | R$ 14.995,80 | R$ 6.979,80 |
| Fator de lucro | 1,11 | 1,05 |
| Rebaixamento máximo | R$ 4.108,80 | R$ 4.989,60 |
| Fator de recuperação | 3,41 | 1,40 |

Acerto de 34,8% contando só operações com lucro (52,0% no relatório, que inclui o zero a zero). Por ano, com custos, o fator de lucro foi 1,09, 1,03, 0,96 e 1,10.

## Arquivos

- `parametros.set`: parâmetros diferentes do padrão
- `relatorio.htm`: relatório do Testador de Estratégias, com os gráficos ao lado
- `operacoes.csv`: cada operação, com e sem custos
- `sinais.csv`: cada candidato avaliado, com as 17 variáveis
- `diario.txt`: linhas do robô e do Testador no diário
