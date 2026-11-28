# Referência: corte simples por horário

## Objetivo

Verificar quanto do ganho do modelo vem só de evitar entradas tardias. A variável que mais pesa no Random Forest é o horário do sinal, então comparamos com a regra sem modelo e com entradas apenas até 12:00.

## Configuração

WIN$, M15, OHLC de 1 minuto, de 02/01/2023 a 30/10/2026, depósito de R$ 20.000. Modelo desligado e `InpHoraFim=12:00`. Rodamos um único horário de corte, sem procurar o melhor.

## Resultado

| | Sem custos | Com custos |
|---|---|---|
| Operações | 1.820 | 1.820 |
| Lucro líquido | R$ 15.351,80 | R$ 9.891,80 |
| Fator de lucro | 1,16 | 1,10 |
| Rebaixamento máximo | R$ 3.979,60 | R$ 4.129,60 |
| Fator de recuperação | 3,66 | 2,40 |

Com custos, o corte por horário tem fator de recuperação maior que o dos dois filtros (2,25 e 1,88) e mais que o dobro do lucro líquido. O filtro padrão ainda tem fator de lucro maior (1,15) e menos da metade do rebaixamento. Por ano, o fator de lucro foi 1,09, 1,15, 1,04 e 1,12: é a única versão acima de 1 nos quatro anos.

## Arquivos

- `parametros.set`: parâmetros diferentes do padrão
- `relatorio.htm`: relatório do Testador de Estratégias, com os gráficos ao lado
- `operacoes.csv`: cada operação, com e sem custos
- `sinais.csv`: cada candidato avaliado, com as 17 variáveis
- `diario.txt`: linhas do robô e do Testador no diário
