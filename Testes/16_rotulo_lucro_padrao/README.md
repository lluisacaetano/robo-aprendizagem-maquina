# Segunda tentativa: rótulo por lucro, filtro padrão

## Objetivo

Segunda tentativa, feita depois de ver os resultados dos testes 01 a 07. O rótulo original conta como erro a operação que fecha com lucro no encerramento, e o modelo aprendeu sobretudo o horário do sinal. Aqui o rótulo vale 1 quando a operação termina com lucro depois dos custos, por qualquer saída. Queríamos saber se, com a pergunta certa, o modelo escolheria melhor.

## Configuração

WIN$, M15, OHLC de 1 minuto, de 02/01/2023 a 30/10/2026, depósito de R$ 20.000. Filtro padrão com `InpCriterioRotulo` em lucro.

## Resultado

| | Sem custos | Com custos |
|---|---|---|
| Operações | 1.347 | 1.347 |
| Lucro líquido | R$ 632,80 | R$ −3.408,20 |
| Fator de lucro | 1,01 | 0,95 |
| Rebaixamento máximo | R$ 5.964,60 | R$ 7.809,60 |
| Fator de recuperação | 0,10 | −0,44 |

O resultado piorou em relação ao rótulo original (fator de lucro de 1,15 com custos) e à regra sem filtro (1,05). Com o rótulo novo, cerca de 40% dos candidatos são positivos, contra 12% no original. A AUC fora da amostra caiu de 0,68 para 0,55, e ficou abaixo de 0,5 em 10 dos 47 ciclos medidos. A importância do horário caiu de 0,069 para 0,014, e nenhuma outra variável ocupou o lugar.

## Arquivos

- `parametros.set`: parâmetros diferentes do padrão
- `relatorio.htm`: relatório do Testador de Estratégias, com os gráficos ao lado
- `operacoes.csv`: cada operação, com e sem custos
- `ciclos.csv`: parâmetros escolhidos, validação, AUC e importância das variáveis em cada ciclo
- `sinais.csv`: cada candidato avaliado, com as 17 variáveis, P e a decisão
- `diario.txt`: linhas do robô e do Testador no diário
