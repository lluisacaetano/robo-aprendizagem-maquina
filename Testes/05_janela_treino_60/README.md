# Robustez: treino de 60 pregões

## Objetivo

Relatar o resultado com uma janela de treino mais curta. Na proposta nos comprometemos a rodar outras janelas sem escolher a melhor depois.

## Configuração

WIN$, M15, OHLC de 1 minuto, de 02/01/2023 a 30/10/2026, depósito de R$ 20.000. Filtro otimizado com `InpPregoesTreino=60`.

## Resultado

| | Sem custos | Com custos |
|---|---|---|
| Operações | 916 | 916 |
| Lucro líquido | R$ 5.460,80 | R$ 2.700,80 |
| Fator de lucro | 1,11 | 1,05 |
| Rebaixamento máximo | R$ 3.253,60 | R$ 3.730,60 |
| Fator de recuperação | 1,57 | 0,72 |

44 de 48 ciclos aprovados. O fator de recuperação fica abaixo do da regra sem filtro (1,40).

## Arquivos

- `parametros.set`: parâmetros diferentes do padrão
- `relatorio.htm`: relatório do Testador de Estratégias, com os gráficos ao lado
- `operacoes.csv`: cada operação, com e sem custos
- `ciclos.csv`: parâmetros escolhidos, validação, AUC e importância das variáveis em cada ciclo
- `sinais.csv`: cada candidato avaliado, com as 17 variáveis, P e a decisão
- `diario.txt`: linhas do robô e do Testador no diário
