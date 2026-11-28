# Lote fixo

## Objetivo

Mostrar o tamanho de lote parametrizável.

## Configuração

WIN$, M15, OHLC de 1 minuto, de 03/08/2026 a 30/10/2026, depósito de R$ 20.000. Modelo desligado, `InpModoLote` fixo e `InpLote=3`.

## Resultado

As 96 operações saíram com 3 contratos. Com o lote maior, os limites diários em % do capital passam a ser atingidos com movimentos menores que o stop e o alvo: a trava diária agiu 62 vezes no período. Por isso o resultado deste teste não é comparável ao dos testes com 1 contrato.

## Arquivos

- `parametros.set`: parâmetros diferentes do padrão
- `relatorio.htm`: relatório do Testador de Estratégias, com os gráficos ao lado
- `operacoes.csv`: cada operação, com e sem custos
- `sinais.csv`: cada candidato avaliado, com as 17 variáveis
- `diario.txt`: linhas do robô e do Testador no diário
