# Parâmetros inválidos

## Objetivo

Conferir que o robô recusa parâmetros sem sentido logo na inicialização, com a mensagem do motivo, em vez de operar com eles.

## Configuração

Seis execuções no Testador, cada uma com um parâmetro inválido. WIN$, M15, outubro de 2026.

## Resultado

Nos seis casos o robô não iniciou e registrou o motivo no diário.

| Pasta | Parâmetro | Mensagem no diário |
|---|---|---|
| `stop_zero` | `InpStopATR=0` | Parametro invalido: os multiplos de stop e de alvo devem ser maiores que zero. |
| `hora` | `InpHoraInicio=9h15` | Parametro invalido: horario fora do formato HH:MM. |
| `fim_antes` | `InpHoraInicio=17:00 e InpHoraFim=09:15` | Parametro invalido: a primeira entrada deve ser anterior a ultima. |
| `adx` | `InpADXMinimo=150` | Parametro invalido: o ADX minimo deve ficar entre 0 e 100. |
| `so_stop_fixo` | `InpStopPontos=150, sem alvo em pontos` | Parametro invalido: para saidas fixas, informe stop E alvo em pontos (ou deixe os dois em 0). |
| `limite_neg` | `InpPerdaMaxDiaPct=-1` | Parametro invalido: os limites diarios nao podem ser negativos (use 0 para desligar). |

## Arquivos

Cada subpasta tem o `parametros.set` usado e o `diario.txt` com a recusa.
