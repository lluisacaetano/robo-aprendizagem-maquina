# Cata-vento Seletivo

Robô de day trade para o Mini Índice (WIN$) em MQL5, com um Random Forest que escolhe quais sinais operar.

Trabalho Final da disciplina **Modelagem e Projeto de Algoritmos para o Mercado Financeiro**, Prof. Dr. Alexandre Pimenta.
Autoras: **Luisa Caetano Araujo** e **Raíssa Faria Ferreira**.

## O que é

O robô tem duas camadas. Uma regra de tendência com DMI/ADX propõe as entradas, e gera candidatos em excesso de propósito. Um Random Forest avalia cada candidato e o robô só entra quando a fração de árvores que votam em "bate o alvo antes do stop" alcança um limiar.

O modelo é treinado **dentro do MetaTrader 5**, pelo próprio robô, com a biblioteca ALGLIB que acompanha a plataforma. Não usamos Python nem arquivo externo. O treino acontece em janela móvel: a cada 20 pregões o robô monta os exemplos dos 120 pregões anteriores, escolhe os parâmetros, retreina e opera os 20 pregões seguintes. Por isso um único backtest no Testador de Estratégias já é o teste fora da amostra completo.

## Estrutura do repositório

```
MQL5/Experts/CataVento_Seletivo.mq5    o robô, em um único arquivo
Documentacao/
  Enunciado_Proposta.pdf               enunciado da primeira etapa
  Enunciado_Trabalho_Final.pdf         enunciado desta etapa
  Auditoria/                           medições que fizemos antes de propor (ALGLIB e dados do WIN$)
Proposta/                              texto da proposta entregue na primeira etapa
Apresentacao/Proposta/                 slides da proposta (HTML e PDF)
Testes/                                uma pasta por teste, com descrição, parâmetros, relatório, CSVs e diário
```

## Como o robô funciona

### 1. A regra propõe

Avaliamos a regra só na barra de 15 minutos já fechada.

| | Condição |
|---|---|
| Candidato de compra | DI+ > DI−, ADX ≥ 20 e ADX subindo |
| Candidato de venda | DI− > DI+, ADX ≥ 20 e ADX subindo |
| Filtros operacionais | entre 09:15 e 17:00, sem posição aberta, limites do dia livres |

É a regra do nosso Trabalho 01 (ADX Cata-vento), com o ADX mínimo baixado de 25 para 20. Baixamos para gerar mais candidatos e deixar a seleção com o modelo.

### 2. O modelo escolhe

Para cada candidato calculamos 17 variáveis, todas com dados anteriores ao sinal:

| Grupo | Variáveis |
|---|---|
| Tendência | ADX, inclinação do ADX em 3 barras, DI+ − DI− |
| Volatilidade | ATR ÷ preço, percentil do ATR em 20 pregões, amplitude do dia em ATRs |
| Momento | retorno de 1, 4 e 16 barras, em ATRs |
| Posição no dia | distância à VWAP, posição entre máxima e mínima, gap de abertura |
| Fluxo | volume ÷ média do mesmo horário em 20 pregões |
| Calendário | minutos desde a abertura, dia da semana |
| Sinal | sentido, candidatos já ocorridos no dia |

Tudo que tem direção é multiplicado pelo sentido da operação (+1 compra, −1 venda), então um único modelo serve aos dois lados.

O rótulo vem do método das três barreiras: simulamos cada candidato em barras de 1 minuto com as mesmas saídas do robô. Vale 1 se a operação sai no alvo e 0 se sai no stop, no zero a zero ou no encerramento. Quando a mesma barra de 1 minuto toca alvo e stop, contamos como stop.

O Random Forest tem 100 árvores e semente fixa. Como só cerca de 12% dos candidatos batem o alvo, replicamos os exemplos positivos no treino até equilibrar as classes. A saída P é a fração de árvores que votam na classe 1: ela ordena os sinais, mas não é a probabilidade real de bater o alvo.

### 3. Janela móvel

```
|------ treino: 90 pregões ------|-- validação: 30 --|- opera 20 -|
                    |------ treino: 90 pregões ------|-- validação: 30 --|- opera 20 -|
```

A cada ciclo o robô:

1. treina uma floresta nos 90 pregões para cada uma das 6 configurações (fração do treino por árvore 0,20, 0,35 ou 0,50; 4 ou 8 variáveis por divisão);
2. opera os candidatos da validação com cada um dos 13 limiares de 0,40 a 0,70, com custos, e mede o fator de recuperação (lucro líquido ÷ rebaixamento máximo);
3. descarta as combinações com menos de 20 operações ou fator de lucro abaixo de 1,05;
4. retreina a melhor combinação nos 120 pregões e opera os 20 seguintes com esse modelo congelado.

Se nenhuma das 78 combinações cumpre os mínimos, o robô não opera naquele ciclo.

### 4. Saídas e gestão de risco

| | Regra |
|---|---|
| Stop loss | 1,5 × ATR(14), enviado junto com a ordem |
| Take profit | 3,0 × ATR(14), enviado junto com a ordem |
| Zero a zero | o stop vai para o preço de entrada depois de 1,5 × ATR a favor |
| Encerramento | toda posição é fechada às 17:30 |
| Tamanho | por risco (0,25% do capital, 0,50% se P ≥ 0,65, de 1 a 5 contratos) ou lote fixo |
| Limites diários | perda de 1,5% do capital, ganho de 3%, 4 operações, 3 stops seguidos |

## Parâmetros

Todos os valores abaixo são `input` e podem ser alterados sem tocar no código.

| Grupo | Parâmetro | Padrão |
|---|---|---|
| Regra | `InpDMIPeriodo`, `InpADXMinimo` | 12, 20 |
| Saídas | `InpATRPeriodo`, `InpStopATR`, `InpAlvoATR`, `InpTravaZeroAZero`, `InpGatilhoATR` | 14, 1,5, 3,0, ligada, 1,5 |
| Saídas fixas | `InpStopPontos`, `InpAlvoPontos`, `InpGatilhoPontos` | 0 (usa o ATR) |
| Tamanho | `InpModoLote`, `InpLote`, `InpRiscoBasePct`, `InpRiscoFortePct`, `InpPSinalForte`, `InpLoteMaximo` | por risco, 1, 0,25, 0,50, 0,65, 5 |
| Horários | `InpHoraInicio`, `InpHoraFim`, `InpHoraFechamento` | 09:15, 17:00, 17:30 |
| Limites diários | `InpGanhoMaxDiaPct`, `InpPerdaMaxDiaPct`, `InpMaxOperacoesDia`, `InpMaxStopsSeguidos` | 3,0, 1,5, 4, 3 |
| Modelo | `InpModoFiltro` | otimizado |
| Modelo | `InpCriterioRotulo` | alvo |
| Modelo | `InpPregoesTreino`, `InpPregoesValidacao`, `InpPregoesExecucao` | 90, 30, 20 |
| Modelo | `InpArvores`, `InpSemente` | 100, 42 |
| Modelo padrão | `InpLimiarPadrao`, `InpFracaoPadrao`, `InpVariaveisPadrao` | 0,50, 0,35, 4 |
| Modelo otimizado | `InpMinOperacoesVal`, `InpMinFatorLucroVal`, `InpCustoOperacao` | 20, 1,05, R$ 3 |
| Execução | `InpMagic`, `InpSimboloOrdens`, `InpLogDetalhado`, `InpRotulo` | 20263, vazio, ligado, vazio |

`InpModoFiltro` tem três valores, e é com eles que fazemos a comparação pedida no enunciado:

- **Desligado:** opera todo candidato da regra.
- **Padrão:** Random Forest com parâmetros fixos (p* 0,50, fração 0,35, 4 variáveis), sem busca.
- **Otimizado:** parâmetros escolhidos na validação a cada ciclo.

## Como rodar

1. Copie `MQL5/Experts/CataVento_Seletivo.mq5` para a pasta `MQL5/Experts` do MetaTrader 5 e compile no MetaEditor (F7). A ALGLIB já vem com a plataforma, em `MQL5/Include/Math/Alglib`.
2. No Testador de Estratégias (Ctrl+R), escolha o robô, o símbolo `WIN$`, o período `M15` e a modelagem **OHLC de 1 minuto**.
3. Para repetir os nossos testes: de 02/01/2023 a 31/10/2026, depósito de R$ 20.000, alavancagem 1:1.
4. Escolha o modo em `InpModoFiltro` e inicie. O robô treina sozinho no primeiro pregão, com o histórico anterior à data inicial, e retreina a cada 20 pregões.

Ao fim do teste o robô grava três arquivos na pasta comum de arquivos do terminal: `sinais` (cada candidato avaliado, com as 17 variáveis, P e a decisão), `operacoes` (cada operação, com e sem custos) e `ciclos` (parâmetros escolhidos, métricas da validação, AUC e importância das variáveis em cada ciclo).

## Resultados

WIN$, M15, de 02/01/2023 a 30/10/2026, R$ 20.000, 957 pregões e 48 ciclos de retreino. O teste começa já com modelo, porque o primeiro treino usa os 120 pregões anteriores a 2023.

### Como saem do Testador (sem custos)

| | Operações | Lucro líquido | Fator de lucro | Rebaixamento máximo | Fator de recuperação | Acerto |
|---|---|---|---|---|---|---|
| Regra sem filtro | 2.672 | R$ 14.995,80 | 1,11 | R$ 4.108,80 (12,69%) | 3,41 | 34,8% |
| Filtro padrão | 604 | R$ 6.179,00 | 1,21 | R$ 1.738,80 (8,55%) | 3,33 | 30,8% |
| Filtro otimizado | 813 | R$ 6.562,40 | 1,15 | R$ 2.074,20 (10,20%) | 3,01 | 31,9% |

O acerto acima conta só as operações com lucro. O relatório do Testador mostra 52,0%, 54,0% e 52,6%, porque inclui as saídas no zero a zero entre as vencedoras.

### Com custos (R$ 3 por contrato por operação)

O Testador não cobra corretagem nem derrapagem, então o robô refaz as contas no fim do teste com R$ 0,50 por contrato por lado mais um tick de derrapagem por lado. É esta tabela que usamos para concluir.

| | Operações | Lucro líquido | Fator de lucro | Rebaixamento máximo | Fator de recuperação |
|---|---|---|---|---|---|
| Regra sem filtro | 2.672 | R$ 6.979,80 | 1,05 | R$ 4.989,60 | 1,40 |
| Filtro padrão | 604 | R$ 4.364,00 | 1,15 | R$ 1.942,80 | 2,25 |
| Filtro otimizado | 813 | R$ 4.108,40 | 1,09 | R$ 2.182,20 | 1,88 |

Fator de lucro por ano, com custos:

| | 2023 | 2024 | 2025 | 2026 |
|---|---|---|---|---|
| Regra sem filtro | 1,09 | 1,03 | 0,96 | 1,10 |
| Filtro padrão | 0,92 | 1,19 | 1,60 | 1,01 |
| Filtro otimizado | 1,04 | 1,27 | 1,18 | 0,99 |

### O que os números dizem

**O filtro cumpre o que propusemos em parte.** Na proposta, a hipótese se confirmaria se o filtro superasse a regra sem filtro em fator de recuperação na curva completa e na maioria dos ciclos.

- Na curva completa, o filtro supera: 1,88 (otimizado) e 2,25 (padrão) contra 1,40. O rebaixamento cai para menos da metade e o fator de lucro sobe.
- Na maioria dos ciclos, só o filtro padrão supera: 27 de 48. O otimizado supera em 23 de 48, contando como não superados os 8 ciclos em que ele não operou.
- O lucro líquido em reais é menor com o filtro, porque ele opera entre um quarto e um terço das vezes. O ganho está no risco, não no lucro total.

**A otimização não ajudou.** O filtro com parâmetros fixos foi melhor que o otimizado em fator de lucro, rebaixamento e recuperação. Nos ciclos aprovados, o fator de lucro médio na validação foi 1,90; fora da amostra, a curva completa ficou em 1,09. A escolha entre 78 combinações em 30 pregões se ajustou ao ruído da validação, que era o risco que Bailey et al. (2014) descrevem e que tentamos conter com a grade pequena.

**O modelo ordena os sinais, e sabemos por quê.** A AUC fora da amostra, medida em cada ciclo nos 20 pregões que o modelo operou sem nunca ter visto, teve média 0,68 e ficou acima de 0,5 em todos os ciclos. A variável que mais pesa, de longe, é `minutos_abertura` (queda média de 0,07 na AUC ao ser embaralhada; a segunda, `candidatos_no_dia`, fica em 0,015). O modelo aprendeu sobretudo que um sinal tardio não tem tempo de andar 3 ATR até as 17:30. Isso é consequência direta do rótulo: fechar com lucro no encerramento conta como 0.

**Um corte simples por horário faz quase o mesmo, e em parte melhor.** Como o horário é o que mais pesa no modelo, rodamos a regra sem modelo com entradas só até 12:00 (teste 07). Escolhemos um único horário, sem procurar o melhor.

| Com custos | Operações | Lucro líquido | Fator de lucro | Rebaixamento máximo | Fator de recuperação |
|---|---|---|---|---|---|
| Regra sem filtro | 2.672 | R$ 6.979,80 | 1,05 | R$ 4.989,60 | 1,40 |
| Regra com entradas até 12:00 | 1.820 | R$ 9.891,80 | 1,10 | R$ 4.129,60 | 2,40 |
| Filtro padrão | 604 | R$ 4.364,00 | 1,15 | R$ 1.942,80 | 2,25 |
| Filtro otimizado | 813 | R$ 4.108,40 | 1,09 | R$ 2.182,20 | 1,88 |

O corte por horário tem o maior fator de recuperação e mais que o dobro do lucro dos filtros, e é a única versão com fator de lucro acima de 1 nos quatro anos (1,09, 1,15, 1,04 e 1,12). O filtro padrão mantém o maior fator de lucro e menos da metade do rebaixamento. A nossa leitura é que a maior parte do que o Random Forest entrega poderia ser obtida com uma regra de uma linha, e que o valor que sobra para o modelo está em reduzir o rebaixamento.

**O resultado do filtro otimizado depende do tamanho da janela.** Na proposta nos comprometemos a rodar outras janelas só para relatar, sem escolher a melhor depois.

| Treino, com custos | Operações | Lucro líquido | Fator de lucro | Rebaixamento máximo | Fator de recuperação |
|---|---|---|---|---|---|
| 60 pregões | 916 | R$ 2.700,80 | 1,05 | R$ 3.730,60 | 0,72 |
| 90 pregões (proposta) | 813 | R$ 4.108,40 | 1,09 | R$ 2.182,20 | 1,88 |
| 250 pregões | 907 | R$ 4.111,20 | 1,09 | R$ 3.120,20 | 1,32 |

As três janelas dão lucro com custos, mas só a de 90 pregões supera a regra sem filtro em fator de recuperação (1,40). Em 2026 as janelas de 60 e de 250 ficaram abaixo de 1 (0,90 e 0,93).

**Nenhuma versão com modelo é consistente ano a ano.** Cada uma tem um ano próximo de 1 ou abaixo. A margem continua fina depois dos custos.

**O código faz o que diz.** Com o modelo desligado e os parâmetros do Trabalho 01, o robô repetiu o resultado do robô antigo no mesmo símbolo e período: 383 operações, R$ 1.567,00 e fator de lucro de 1,27 nos dois (teste 08). Com a mesma semente, duas execuções do filtro otimizado deram as mesmas 813 operações (teste 04).

### Segunda tentativa: mudar o rótulo

Depois de ver os resultados acima, testamos uma mudança no que o modelo aprende. É uma segunda tentativa, feita com conhecimento do resultado da primeira, e por isso a relatamos separada e com o número que deu.

**A ideia.** O rótulo da proposta vale 1 só quando a operação sai no alvo de 3 ATR. Uma operação que fecha com lucro às 17:30 conta como erro, e o modelo acabou aprendendo o horário. Criamos o parâmetro `InpCriterioRotulo` com uma segunda opção: o rótulo vale 1 quando a operação termina com lucro depois dos custos, por qualquer saída. O padrão do robô continua sendo o rótulo original.

**O resultado.** Piorou.

| Com custos | Operações | Lucro líquido | Fator de lucro | Rebaixamento máximo | Fator de recuperação | AUC fora da amostra |
|---|---|---|---|---|---|---|
| Regra sem filtro | 2.672 | R$ 6.979,80 | 1,05 | R$ 4.989,60 | 1,40 | — |
| Filtro padrão, rótulo alvo | 604 | R$ 4.364,00 | 1,15 | R$ 1.942,80 | 2,25 | 0,68 |
| Filtro padrão, rótulo lucro | 1.347 | R$ −3.408,20 | 0,95 | R$ 7.809,60 | −0,44 | 0,55 |
| Filtro otimizado, rótulo alvo | 813 | R$ 4.108,40 | 1,09 | R$ 2.182,20 | 1,88 | 0,68 |
| Filtro otimizado, rótulo lucro | 914 | R$ −2.747,40 | 0,95 | R$ 4.759,20 | −0,58 | 0,55 |

**O que aprendemos com isso.**

- Com o rótulo original, a AUC de 0,68 vinha quase toda de uma coisa fácil de prever: se ainda há tempo no pregão para o preço andar 3 ATR. Quando a pergunta passa a ser "esta operação dá lucro?", a AUC cai para 0,55 e fica abaixo de 0,5 em um a cada quatro ou cinco ciclos.
- As 17 variáveis quase não distinguem a operação lucrativa da perdedora. A importância do horário caiu de 0,069 para 0,014 e nenhuma outra variável passou de 0,012.
- Prever se há lucro não é prever quanto. O filtro com o rótulo novo acerta mais operações (40% contra 31%), mas escolhe muitos ganhos pequenos no encerramento e continua levando os stops inteiros.
- O ganho do filtro original não vinha de o modelo reconhecer bons sinais, e sim de ele preferir os sinais do começo do pregão. Isso combina com o teste 07, em que o corte simples por horário entrega resultado parecido.

### Terceira tentativa: o horário como regra

A terceira tentativa é de outro tipo. Em vez de mudar o que o modelo aprende, mudamos a estratégia: as entradas ficam limitadas a até 12:00, como no teste 07, e o Random Forest treina e filtra só os sinais da manhã, com o rótulo original. A pergunta é direta: tirando o horário da conta, o modelo ainda acrescenta alguma coisa? Não exigiu alteração no código, só o parâmetro `InpHoraFim`.

| Com custos, entradas até 12:00 | Operações | Lucro líquido | Fator de lucro | Rebaixamento máximo | Fator de recuperação | AUC fora da amostra |
|---|---|---|---|---|---|---|
| Sem modelo | 1.820 | R$ 9.891,80 | 1,10 | R$ 4.129,60 | 2,40 | — |
| Filtro padrão | 520 | R$ 3.845,80 | 1,14 | R$ 2.121,80 | 1,81 | 0,58 |
| Filtro otimizado | 743 | R$ 2.408,20 | 1,06 | R$ 2.486,00 | 0,97 | 0,58 |

**O que aprendemos com isso.**

- Além do horário, o modelo acrescenta pouco. O filtro padrão sobe o fator de lucro de 1,10 para 1,14 e corta o rebaixamento pela metade, mas faz isso operando menos de um terço das vezes; o lucro e o fator de recuperação caem.
- A AUC confirma: restrito à manhã, o modelo fica em 0,58, contra 0,68 quando via o dia inteiro. A diferença era o horário.
- O filtro padrão com entradas até 12:00 foi a única versão com modelo que ficou acima de 1 nos quatro anos (1,04, 1,29, 1,09 e 1,16), assim como a regra sem modelo do teste 07.
- A otimização a cada ciclo voltou a atrapalhar: 1,87 de fator de lucro na validação e 1,06 fora da amostra.

### Resumo das três tentativas

| Com custos | Fator de lucro | Rebaixamento máximo | Fator de recuperação | Lucro líquido |
|---|---|---|---|---|
| Regra sem filtro | 1,05 | R$ 4.989,60 | 1,40 | R$ 6.979,80 |
| Proposta: filtro otimizado | 1,09 | R$ 2.182,20 | 1,88 | R$ 4.108,40 |
| Proposta com parâmetros fixos: filtro padrão | 1,15 | R$ 1.942,80 | 2,25 | R$ 4.364,00 |
| 2ª tentativa: rótulo por lucro, filtro padrão | 0,95 | R$ 7.809,60 | −0,44 | R$ −3.408,20 |
| Regra com entradas até 12:00, sem modelo | 1,10 | R$ 4.129,60 | 2,40 | R$ 9.891,80 |
| 3ª tentativa: entradas até 12:00, filtro padrão | 1,14 | R$ 2.121,80 | 1,81 | R$ 3.845,80 |

Quem busca o maior retorno ajustado ao risco fica com a regra de entradas até 12:00, sem modelo. Quem busca o menor rebaixamento fica com o filtro padrão. Em nenhuma das tentativas a otimização a cada ciclo superou os parâmetros fixos.

Todas essas versões foram avaliadas no mesmo período. Quanto mais variantes testamos, maior a chance de a melhor delas ser sorte, e por isso relatamos todas, e não só a que deu o melhor número.

## Testes

Cada pasta em `Testes/` tem um `README.md` com objetivo, configuração e resultado, os parâmetros usados (`parametros.set`), o relatório do Testador (`relatorio.htm` e gráficos), os CSVs gravados pelo robô e o trecho do diário (`diario.txt`).

Os testes 01 a 07 são de desempenho e cobrem todo o período. Os testes 08 a 15 conferem o funcionamento: regra, stop e alvo, travas diárias, lote e validação dos parâmetros. Os testes 16 e 17 são a segunda tentativa, com o rótulo por lucro. Os testes 18 e 19 são a terceira, com o horário como regra.

| Pasta | O que verifica | Resultado |
|---|---|---|
| `01_regra_sem_filtro` | A regra sozinha, com o modelo desligado | 2.672 operações, fator de lucro 1,11 (1,05 com custos) |
| `02_filtro_padrao` | Random Forest com parâmetros fixos | 604 operações, fator de lucro 1,21 (1,15 com custos) |
| `03_filtro_otimizado` | Random Forest com parâmetros escolhidos a cada ciclo | 813 operações, fator de lucro 1,15 (1,09 com custos) |
| `04_reprodutibilidade` | Segunda execução do teste 03, com a mesma semente | As 813 operações e os parâmetros escolhidos em cada ciclo são idênticos |
| `05_janela_treino_60` | Filtro otimizado com 60 pregões de treino em vez de 90 | 916 operações, fator de lucro 1,11 (1,05 com custos), recuperação 0,72 com custos |
| `06_janela_treino_250` | Filtro otimizado com 250 pregões de treino | 907 operações, fator de lucro 1,15 (1,09 com custos), recuperação 1,32 com custos |
| `07_referencia_por_horario` | Regra sem modelo, com entradas só até 12:00 | 1.820 operações, fator de lucro 1,16 (1,10 com custos), recuperação 2,40 com custos |
| `08_conferencia_trabalho01` | Modelo desligado e parâmetros do Trabalho 01, contra o robô antigo | 383 operações e R$ 1.567,00 nos dois robôs: resultados idênticos |
| `09_trava_de_ganho` | Limite diário de ganho em 0,5% do capital | Atingido em 58 pregões; fecha a posição e para até o dia seguinte |
| `10_trava_de_perda` | Limite diário de perda em 0,5% do capital | Atingido em 50 pregões; fecha a posição e para até o dia seguinte |
| `11_limites_de_operacoes` | 4 operações por dia, 3 stops seguidos, zero a zero e encerramento | Todos registrados no diário; as 179 ordens saíram com stop e alvo |
| `12_lote_fixo` | Lote fixo de 3 contratos | As 96 operações saíram com 3 contratos |
| `13_lote_por_risco` | Lote por risco com R$ 100 mil | De 1 a 5 contratos, conforme o ATR e o P do modelo |
| `14_parametros_invalidos` | Seis parâmetros inválidos | O robô recusa os seis na inicialização, com o motivo no diário |
| `15_demonstracao_do_filtro` | Três meses com diário detalhado | Treino, retreino e cada decisão do modelo visíveis no diário (66 aceitos, 644 recusados) |
| `16_rotulo_lucro_padrao` | Segunda tentativa: filtro padrão com rótulo por lucro | 1.347 operações, fator de lucro 1,01 (0,95 com custos): pior que o original |
| `17_rotulo_lucro_otimizado` | Segunda tentativa: filtro otimizado com rótulo por lucro | 914 operações, fator de lucro 1,00 (0,95 com custos): pior que o original |
| `18_manha_filtro_padrao` | Terceira tentativa: entradas até 12:00 com filtro padrão | 520 operações, fator de lucro 1,21 (1,14 com custos), recuperação 1,81 com custos |
| `19_manha_filtro_otimizado` | Terceira tentativa: entradas até 12:00 com filtro otimizado | 743 operações, fator de lucro 1,12 (1,06 com custos), recuperação 0,97 com custos |

## Decisões

**Random Forest, e não as outras técnicas.** O problema é de classificação com poucos exemplos: 120 pregões rendem cerca de 1.700 candidatos parecidos entre si. Uma rede LSTM tenderia a decorar ruído com essa amostra. Um algoritmo genético otimizaria parâmetros fixos sem olhar o contexto de cada operação, que é justamente o que queríamos usar.

**Tudo dentro do MetaTrader.** Treinar em Python e exportar em ONNX deixaria o modelo congelado. Como a proposta depende de retreino a cada 20 pregões, o treino precisava acontecer na plataforma. Medimos antes de propor: a ALGLIB treina uma floresta com 5.000 linhas em menos de 5 segundos. Nos testes, cada ciclo completo do modo otimizado (8 florestas e a simulação da validação) levou cerca de 4 segundos.

**A regra e as saídas ficam fixas.** Só otimizamos o filtro. Otimizar a regra junto mudaria o rótulo a cada tentativa e multiplicaria as combinações testadas.

**Três modos de filtro.** O enunciado pede a comparação entre parâmetros padrão e otimizados. Acrescentamos o modo desligado porque é ele que isola o valor do modelo.

**Função objetivo em reais.** Escolhemos os parâmetros pelo fator de recuperação das operações filtradas, com custos, e não pela acurácia. Um modelo pode acertar muito e ainda perder dinheiro.

**Sem erro out-of-bag.** Com as réplicas da classe minoritária, o out-of-bag da ALGLIB deixa de ser uma estimativa honesta. Em teste com dados aleatórios ele mostrou 7,5% quando o erro real era 50%. Usamos só a validação, que não tem réplicas.

**Importância por permutação.** A versão da ALGLIB distribuída com o MetaTrader não expõe a importância das variáveis pela interface pública. Medimos de outro jeito: embaralhamos uma variável por vez na validação e registramos quanto a AUC cai. A medida usa dados que a floresta não viu.

**Custos calculados pelo robô.** O Testador não aplica custo no modo que usamos. O robô refaz as contas ao fim do teste e grava as duas versões de cada operação, para que os números com custo não dependam de configuração manual.

**Limite de ganho diário.** A proposta só tinha limite de perda. O enunciado desta etapa pede os dois, e definimos o de ganho em 3% do capital, o dobro do de perda. Com um contrato ele raramente é atingido.

**Tamanho da posição.** Mantivemos a fórmula por risco da proposta como padrão e acrescentamos o lote fixo. Com R$ 20 mil a fórmula dá 1 contrato em quase todas as operações (5 de 2.672 saíram com 2), como já tínhamos previsto na proposta.

**Uma única função para as variáveis.** O treino e a operação calculam as 17 variáveis pela mesma função, sobre a mesma estrutura de dados. É o que garante que o modelo veja ao vivo o que viu no treino.

**Modelo gravado só na conta.** Fora do Testador, o robô grava o modelo de cada ciclo e o recarrega se o terminal for reiniciado, para não retreinar no meio de um ciclo. No Testador cada execução começa sem modelo.

**Símbolo de ordens separado.** A série contínua `WIN$` serve para os indicadores, mas não é negociável. Em conta real as ordens vão para o contrato vigente, informado em `InpSimboloOrdens`.

## Limitações

- O rótulo original trata como erro a operação que fecha com lucro no encerramento. Na medição que fizemos antes de propor, 27,7% dos candidatos estão nesse caso. Testamos a alternativa (rótulo por lucro) e ela foi pior; não testamos um rótulo que leve em conta o tamanho do resultado, como o ganho esperado em ATR.
- O corte por horário do teste 07 usa um único valor (12:00), escolhido sem busca. Não medimos outros horários, para não trocar um ajuste excessivo por outro.
- Testamos três tentativas e algumas variações de janela no mesmo período de dados. Não há um período separado, nunca visto, para confirmar a versão que se saiu melhor.
- Os custos são uma estimativa fixa de R$ 3 por contrato. A modelagem OHLC de 1 minuto não reproduz a fila de ordens nem a derrapagem real.
- O limite de perda diária da simulação de validação considera só resultado realizado; o robô em operação considera também o resultado em aberto.
- O período tem 48 ciclos. É suficiente para ver o padrão, mas pouco para afirmar que a diferença entre o filtro padrão e o otimizado se repetiria.
- A conferência contra o Trabalho 01 usou uma cópia local do contrato WINV26, que venceu e saiu do cadastro da corretora. A cópia cobre de 15/04 a 21/08/2026, menos que o contrato original.

## Referências

- BAILEY, D. H.; BORWEIN, J. M.; LÓPEZ DE PRADO, M.; ZHU, Q. J. Pseudo-mathematics and financial charlatanism. *Notices of the AMS*, v. 61, n. 5, 2014.
- BREIMAN, L. Random Forests. *Machine Learning*, v. 45, n. 1, 2001.
- LÓPEZ DE PRADO, M. *Advances in Financial Machine Learning*. Wiley, 2018.
- PARDO, R. *The Evaluation and Optimization of Trading Strategies*. 2. ed. Wiley, 2008.
- WILDER, J. W. *New Concepts in Technical Trading Systems*. Trend Research, 1978.

A lista completa está no texto da proposta, em `Proposta/`.
