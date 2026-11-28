# Terceira tentativa: entradas até 12:00 com filtro padrão

## Objetivo

Terceira tentativa, de outro tipo: em vez de mudar o que o modelo aprende, mudamos a estratégia. O horário vira regra fixa, com entradas só até 12:00, e o Random Forest treina e filtra apenas os sinais da manhã. Comparado com o teste 07 (mesma regra, sem modelo), mede o que o modelo acrescenta além do horário. O rótulo é o original.

## Configuração

WIN$, M15, OHLC de 1 minuto, de 02/01/2023 a 30/10/2026, depósito de R$ 20.000. Filtro padrão com `InpHoraFim=12:00`.

## Resultado

| | Sem custos | Com custos |
|---|---|---|
| Operações | 520 | 520 |
| Lucro líquido | R$ 5.405,80 | R$ 3.845,80 |
| Fator de lucro | 1,21 | 1,14 |
| Rebaixamento máximo | R$ 2.052,80 | R$ 2.121,80 |
| Fator de recuperação | 2,39 | 1,81 |

Contra a mesma regra sem modelo (teste 07: 1.820 operações, R$ 9.891,80, fator de lucro 1,10, rebaixamento de R$ 4.129,60 e recuperação 2,40, com custos), o filtro sobe um pouco o fator de lucro e corta o rebaixamento pela metade, mas opera menos de um terço das vezes e a recuperação cai. Por ano, o fator de lucro com custos foi 1,04, 1,29, 1,09 e 1,16. A AUC fora da amostra teve média de 0,58, contra 0,68 quando o modelo via o dia inteiro, e ficou abaixo de 0,5 em 11 dos 47 ciclos medidos.

## Arquivos

- `parametros.set`: parâmetros diferentes do padrão
- `relatorio.htm`: relatório do Testador de Estratégias, com os gráficos ao lado
- `operacoes.csv`: cada operação, com e sem custos
- `ciclos.csv`: parâmetros escolhidos, validação, AUC e importância das variáveis em cada ciclo
- `sinais.csv`: cada candidato avaliado, com as 17 variáveis, P e a decisão
- `diario.txt`: linhas do robô e do Testador no diário
