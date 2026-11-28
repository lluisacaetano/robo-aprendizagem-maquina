# Terceira tentativa: entradas até 12:00 com filtro otimizado

## Objetivo

Terceira tentativa, de outro tipo: em vez de mudar o que o modelo aprende, mudamos a estratégia. O horário vira regra fixa, com entradas só até 12:00, e o Random Forest treina e filtra apenas os sinais da manhã. Comparado com o teste 07 (mesma regra, sem modelo), mede o que o modelo acrescenta além do horário. O rótulo é o original.

## Configuração

WIN$, M15, OHLC de 1 minuto, de 02/01/2023 a 30/10/2026, depósito de R$ 20.000. Filtro otimizado com `InpHoraFim=12:00`.

## Resultado

| | Sem custos | Com custos |
|---|---|---|
| Operações | 743 | 743 |
| Lucro líquido | R$ 4.637,20 | R$ 2.408,20 |
| Fator de lucro | 1,12 | 1,06 |
| Rebaixamento máximo | R$ 2.228,00 | R$ 2.486,00 |
| Fator de recuperação | 1,97 | 0,97 |

Pior que a mesma regra sem modelo (teste 07: fator de lucro 1,10 e recuperação 2,40, com custos) e pior que o filtro padrão do teste 18. Dos 48 ciclos, 42 foram aprovados, com fator de lucro médio de 1,87 na validação; fora da amostra a curva completa ficou em 1,06. A AUC fora da amostra teve média de 0,58.

## Arquivos

- `parametros.set`: parâmetros diferentes do padrão
- `relatorio.htm`: relatório do Testador de Estratégias, com os gráficos ao lado
- `operacoes.csv`: cada operação, com e sem custos
- `ciclos.csv`: parâmetros escolhidos, validação, AUC e importância das variáveis em cada ciclo
- `sinais.csv`: cada candidato avaliado, com as 17 variáveis, P e a decisão
- `diario.txt`: linhas do robô e do Testador no diário
