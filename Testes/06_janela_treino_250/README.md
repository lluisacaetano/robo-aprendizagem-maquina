# Robustez: treino de 250 pregões

## Objetivo

Relatar o resultado com uma janela de treino mais longa.

## Configuração

WIN$, M15, OHLC de 1 minuto, de 02/01/2023 a 30/10/2026, depósito de R$ 20.000. Filtro otimizado com `InpPregoesTreino=250`. O histórico local começa em junho de 2022, então o primeiro treino só acontece em 22/02/2023; até lá o robô não opera.

## Resultado

| | Sem custos | Com custos |
|---|---|---|
| Operações | 907 | 907 |
| Lucro líquido | R$ 6.880,20 | R$ 4.111,20 |
| Fator de lucro | 1,15 | 1,09 |
| Rebaixamento máximo | R$ 2.597,80 | R$ 3.120,20 |
| Fator de recuperação | 2,37 | 1,32 |

42 de 47 ciclos aprovados. O lucro e o fator de lucro ficam próximos dos da janela de 90 pregões, mas o rebaixamento é maior.

## Arquivos

- `parametros.set`: parâmetros diferentes do padrão
- `relatorio.htm`: relatório do Testador de Estratégias, com os gráficos ao lado
- `operacoes.csv`: cada operação, com e sem custos
- `ciclos.csv`: parâmetros escolhidos, validação, AUC e importância das variáveis em cada ciclo
- `sinais.csv`: cada candidato avaliado, com as 17 variáveis, P e a decisão
- `diario.txt`: linhas do robô e do Testador no diário
