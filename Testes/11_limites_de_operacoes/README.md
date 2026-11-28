# Limites de operações, zero a zero e encerramento

## Objetivo

Mostrar o limite de 4 operações por dia, a parada após 3 stops seguidos, a trava no zero a zero e o encerramento às 17:30.

## Configuração

WIN$, M15, OHLC de 1 minuto, de 03/08/2026 a 30/10/2026, depósito de R$ 20.000. Modelo desligado, limites de ganho e de perda desligados (para não agirem antes dos outros) e diário detalhado.

## Resultado

No diário:

- `limite de 4 operacoes por dia atingido`: 3 ocorrências registradas
- `3 stops seguidos: sem novas entradas ate o proximo pregao`: 2 ocorrências (por exemplo, 17/09/2026 às 12:00)
- `ZERO A ZERO | stop movido para a entrada`: 74 operações
- `POSICAO FECHADA | motivo: horario de encerramento`: 54 operações

O diário só repete um motivo de recusa quando ele muda, por isso a contagem de recusas é menor que o número de barras recusadas. Toda ordem do relatório tem stop e alvo preenchidos.

## Arquivos

- `parametros.set`: parâmetros diferentes do padrão
- `relatorio.htm`: relatório do Testador de Estratégias, com os gráficos ao lado
- `operacoes.csv`: cada operação, com e sem custos
- `sinais.csv`: cada candidato avaliado, com as 17 variáveis
- `diario.txt`: linhas do robô e do Testador no diário
