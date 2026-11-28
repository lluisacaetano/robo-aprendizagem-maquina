# Segunda tentativa: rótulo por lucro, filtro otimizado

## Objetivo

Segunda tentativa, feita depois de ver os resultados dos testes 01 a 07. O rótulo original conta como erro a operação que fecha com lucro no encerramento, e o modelo aprendeu sobretudo o horário do sinal. Aqui o rótulo vale 1 quando a operação termina com lucro depois dos custos, por qualquer saída. Queríamos saber se, com a pergunta certa, o modelo escolheria melhor.

## Configuração

WIN$, M15, OHLC de 1 minuto, de 02/01/2023 a 30/10/2026, depósito de R$ 20.000. Filtro otimizado com `InpCriterioRotulo` em lucro.

## Resultado

| | Sem custos | Com custos |
|---|---|---|
| Operações | 914 | 914 |
| Lucro líquido | R$ −5,40 | R$ −2.747,40 |
| Fator de lucro | 1,00 | 0,95 |
| Rebaixamento máximo | R$ 3.699,20 | R$ 4.759,20 |
| Fator de recuperação | 0,00 | −0,58 |

Também pior que o rótulo original (1,09 com custos) e que a regra sem filtro (1,05). Dos 48 ciclos, 41 foram aprovados na validação, com fator de lucro médio de 2,08 na validação; fora da amostra a curva completa ficou em 0,95. A AUC fora da amostra teve média de 0,55.

## Arquivos

- `parametros.set`: parâmetros diferentes do padrão
- `relatorio.htm`: relatório do Testador de Estratégias, com os gráficos ao lado
- `operacoes.csv`: cada operação, com e sem custos
- `ciclos.csv`: parâmetros escolhidos, validação, AUC e importância das variáveis em cada ciclo
- `sinais.csv`: cada candidato avaliado, com as 17 variáveis, P e a decisão
- `diario.txt`: linhas do robô e do Testador no diário
