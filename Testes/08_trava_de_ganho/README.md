# Limite diário de ganho

## Objetivo

Mostrar o limite de ganho diário agindo.

## Configuração

WIN$, M15, OHLC de 1 minuto, de 03/08/2026 a 30/10/2026, depósito de R$ 20.000. Modelo desligado, `InpGanhoMaxDiaPct=0.5` (R$ 100 no início) e diário detalhado.

## Resultado

O limite foi atingido em 58 pregões. Em cada um o diário registra `TRAVA DIARIA | ganho maximo atingido`, a posição aberta é fechada e não há nova entrada até o pregão seguinte. Exemplo: em 03/08/2026 às 09:57, com R$ 114,40 de resultado contra o limite de R$ 100,00. O limite é recalculado a cada pregão sobre o saldo do dia.

## Arquivos

- `parametros.set`: parâmetros diferentes do padrão
- `relatorio.htm`: relatório do Testador de Estratégias, com os gráficos ao lado
- `operacoes.csv`: cada operação, com e sem custos
- `sinais.csv`: cada candidato avaliado, com as 17 variáveis
- `diario.txt`: linhas do robô e do Testador no diário
