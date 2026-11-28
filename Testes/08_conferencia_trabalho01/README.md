# Conferência contra o robô do Trabalho 01

## Objetivo

Conferir o código da regra, das ordens e das travas. Com o modelo desligado e os parâmetros do Trabalho 01, o robô novo tem de repetir as operações do robô antigo.

## Configuração

O contrato WINV26 venceu e saiu do cadastro da corretora. Usamos `WINV26_LOCAL`, a cópia local do contrato, que vai de 15/04/2026 a 21/08/2026 (1.831 barras de M15). Depósito de R$ 100.000. Parâmetros: ADX mínimo 25, saídas fixas de 150 e 375 pontos, trava após 150 pontos, última entrada às 16:30, 1 contrato, limites diários de 0,5% e 0,3% do capital, sem limite de operações nem de stops seguidos. O robô do Trabalho 01 foi rodado no mesmo símbolo e período, com o arquivo de parâmetros que entregamos.

## Resultado

| | Cata-vento Seletivo | Robô do Trabalho 01 |
|---|---|---|
| Operações | 383 | 383 |
| Compras / vendas | 200 / 183 | 200 / 183 |
| Lucro líquido | R$ 1.567,00 | R$ 1.567,00 |
| Fator de lucro | 1,27 | 1,27 |
| Rebaixamento máximo do saldo | R$ 450,00 | R$ 450,00 |

Os dois relatórios coincidem em todas as linhas que comparamos. Os números são menores que os 533 operações e 1,36 da entrega do Trabalho 01 porque a cópia local cobre menos pregões que o contrato original.

## Arquivos

- `parametros.set`: parâmetros diferentes do padrão
- `relatorio.htm`: relatório do Testador de Estratégias, com os gráficos ao lado
- `operacoes.csv`: cada operação, com e sem custos
- `sinais.csv`: cada candidato avaliado, com as 17 variáveis
- `diario.txt`: linhas do robô e do Testador no diário
- `referencia_trabalho01.htm`: relatório do robô do Trabalho 01 no mesmo símbolo e período
