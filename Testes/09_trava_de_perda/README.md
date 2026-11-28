# Limite diário de perda

## Objetivo

Mostrar o limite de perda diária agindo.

## Configuração

WIN$, M15, OHLC de 1 minuto, de 03/08/2026 a 30/10/2026, depósito de R$ 20.000. Modelo desligado, `InpPerdaMaxDiaPct=0.5` (R$ 100 no início) e diário detalhado.

## Resultado

O limite foi atingido em 50 pregões. O diário registra `TRAVA DIARIA | perda maxima atingida`, a posição aberta é fechada e o robô para até o pregão seguinte. Exemplo: em 03/08/2026 às 10:18, com R$ −105,40 contra o limite de R$ −100,00. O resultado em aberto entra na conta, então a trava pode fechar a posição antes do stop.

## Arquivos

- `parametros.set`: parâmetros diferentes do padrão
- `relatorio.htm`: relatório do Testador de Estratégias, com os gráficos ao lado
- `operacoes.csv`: cada operação, com e sem custos
- `sinais.csv`: cada candidato avaliado, com as 17 variáveis
- `diario.txt`: linhas do robô e do Testador no diário
