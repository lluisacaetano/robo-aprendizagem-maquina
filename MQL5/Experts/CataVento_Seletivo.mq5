//+------------------------------------------------------------------+
//|                                          CataVento_Seletivo.mq5  |
//|                                                                  |
//|  Trabalho Final - Modelagem e Projeto de Algoritmos para o       |
//|  Mercado Financeiro - Prof. Alexandre Pimenta                    |
//|  Luisa Caetano Araujo e Raissa Faria Ferreira                    |
//|                                                                  |
//|  Nosso robo de day trade para o mini indice (WIN$), em barras    |
//|  de 15 minutos. Nos o dividimos em duas camadas:                 |
//|                                                                  |
//|   1. A REGRA propoe. DI+ e DI- dao o lado, o ADX da a licenca    |
//|      (ADX no minimo e subindo). Cada barra fechada em que a      |
//|      regra dispara e um CANDIDATO a entrada.                     |
//|   2. O MODELO escolhe. Um Random Forest (ALGLIB) estima, para    |
//|      cada candidato, a fracao de arvores P que vota em "bate o   |
//|      alvo antes do stop". O robo so entra se P >= p*.            |
//|                                                                  |
//|  Treinamos o modelo DENTRO do MetaTrader, em janela movel:       |
//|  ele treina em 90 pregoes, escolhemos os parametros nos 30       |
//|  seguintes, retreinamos nos 120 e operamos os 20 pregoes         |
//|  seguintes. Depois tudo avanca 20 pregoes. Nada do periodo       |
//|  operado entra no treino do modelo que o operou.                 |
//|                                                                  |
//|  Toda ordem sai com Stop Loss e Take Profit, medidos em ATR. O   |
//|  robo respeita janela de horario, encerramento no fim do pregao  |
//|  e limites diarios de ganho, perda, operacoes e stops seguidos.  |
//+------------------------------------------------------------------+
#property copyright "Luisa Caetano Araujo e Raissa Faria Ferreira"
#property version   "1.00"
#property description "Cata-vento Seletivo: a regra DMI/ADX propoe as entradas e um"
#property description "Random Forest, retreinado em janela movel dentro do MetaTrader,"
#property description "escolhe quais operar. Day trade no mini indice, com stop e alvo"
#property description "em ATR, zero a zero, limites diarios e encerramento no pregao."

#include <Trade/Trade.mqh>
#include <Math/Alglib/alglib.mqh>

//+------------------------------------------------------------------+
//| Tipos                                                            |
//+------------------------------------------------------------------+
// O que o Random Forest faz com os candidatos da regra. Criamos os tres
// modos para a comparacao pedida no enunciado: a mesma regra sem modelo,
// com o modelo nos parametros padrao e com o modelo otimizado.
enum ENUM_MODO_FILTRO {
   FILTRO_DESLIGADO,  // Desligado: opera todo candidato da regra
   FILTRO_PADRAO,     // Padrao: Random Forest com parametros fixos
   FILTRO_OTIMIZADO   // Otimizado: parametros escolhidos na validacao a cada ciclo
};

// O que conta como acerto no treino do modelo.
enum ENUM_CRITERIO_ROTULO {
   ROTULO_ALVO,    // Alvo: 1 so quando a operacao sai no alvo (proposta original)
   ROTULO_LUCRO    // Lucro: 1 quando a operacao termina com lucro apos os custos
};

enum ENUM_MODO_LOTE {
   LOTE_FIXO,       // Fixo: sempre a quantidade informada
   LOTE_POR_RISCO   // Por risco: contratos pelo risco em % do capital
};

// Como o candidato terminou na simulacao das tres barreiras.
enum ENUM_SAIDA {
   SAIDA_STOP,      // bateu o stop original
   SAIDA_ALVO,      // bateu o alvo: e o unico caso com rotulo 1
   SAIDA_ZERO,      // voltou ao preco de entrada depois da trava
   SAIDA_HORARIO    // chegou ao horario de encerramento
};

#define N_VARIAVEIS 17

// Um candidato: a barra em que a regra disparou, com as variaveis que o
// modelo enxerga e o desfecho que a operacao teria tido.
struct Candidato {
   datetime   entrada;             // abertura da barra de entrada
   datetime   saida;               // minuto em que a operacao terminou
   int        pregao;              // posicao do pregao dentro da janela (0 = mais antigo)
   int        sentido;             // +1 compra, -1 venda
   int        rotulo;              // 1 se saiu no alvo, 0 nos demais casos
   ENUM_SAIDA tipo_saida;
   double     pontos;              // resultado em pontos, no sentido da operacao
   double     p;                   // fracao de votos do modelo em avaliacao
   double     x[N_VARIAVEIS];
};

// Barras do grafico com os indicadores alinhados, da mais antiga para a
// mais recente. Fizemos o treino e a operacao lerem as variaveis desta mesma
// estrutura, pela mesma funcao: e o que garante que o modelo veja ao vivo
// exatamente o que viu no treino.
struct Serie {
   int      n;
   MqlRates barra[];
   double   adx[];
   double   di_mais[];
   double   di_menos[];
   double   atr[];
   int      dia[];      // AAAAMMDD de cada barra
   int      minuto[];   // minutos desde a meia-noite
};

// Resultado de uma simulacao de operacoes sobre candidatos ja rotulados.
struct Desempenho {
   int    operacoes;
   double liquido;        // R$, ja com custos
   double fator_lucro;
   double rebaixamento;   // maior queda da curva, em R$
   double recuperacao;    // liquido / rebaixamento: a funcao objetivo
};

//+------------------------------------------------------------------+
//| Parametros de entrada                                            |
//+------------------------------------------------------------------+
input group "Regra de entrada (DMI / ADX)"
input int    InpDMIPeriodo = 12;     // Periodos do DMI (DI+, DI- e ADX)
input double InpADXMinimo  = 20.0;   // ADX minimo para a regra gerar um candidato

input group "Saidas (em multiplos do ATR)"
input int    InpATRPeriodo     = 14;    // Periodos do ATR
input double InpStopATR        = 1.5;   // Stop Loss = este multiplo do ATR
input double InpAlvoATR        = 3.0;   // Take Profit = este multiplo do ATR
input bool   InpTravaZeroAZero = true;  // Mover o stop para a entrada apos andar a favor
input double InpGatilhoATR     = 1.5;   // Multiplos do ATR a favor que acionam a trava

input group "Saidas fixas em pontos - SO para conferir com o Trabalho 01"
// Com stop e alvo em pontos (os dois maiores que zero), as saidas deixam de
// usar o ATR. Usamos isto para conferir o codigo: com o modelo desligado e
// os parametros do Trabalho 01, o robo tem de repetir as operacoes dele.
input double InpStopPontos    = 0;   // [FIXO] Stop Loss em pontos - 0 usa o ATR
input double InpAlvoPontos    = 0;   // [FIXO] Take Profit em pontos - 0 usa o ATR
input double InpGatilhoPontos = 0;   // [FIXO] Pontos a favor que acionam a trava

input group "Tamanho da posicao"
input ENUM_MODO_LOTE InpModoLote     = LOTE_POR_RISCO;  // Como definir a quantidade de contratos
input double InpLote                 = 1.0;        // [FIXO] Contratos por operacao
input double InpRiscoBasePct         = 0.25;       // [RISCO] Risco por operacao, % do capital
input double InpRiscoFortePct        = 0.50;       // [RISCO] Risco quando P >= limite de sinal forte
input double InpPSinalForte          = 0.65;       // [RISCO] P a partir do qual o sinal e forte
input double InpLoteMaximo           = 5.0;        // [RISCO] Teto de contratos por operacao

input group "Horarios (HH:MM, hora do servidor)"
input string InpHoraInicio     = "09:15";  // Primeira entrada permitida
input string InpHoraFim        = "17:00";  // Ultima entrada permitida
input string InpHoraFechamento = "17:30";  // Encerramento: fecha toda posicao aberta

input group "Limites diarios"
input double InpGanhoMaxDiaPct   = 3.0;    // Ganho maximo diario (% do capital) - 0 desliga
input double InpPerdaMaxDiaPct   = 1.5;    // Perda maxima diaria (% do capital) - 0 desliga
input int    InpMaxOperacoesDia  = 4;      // Maximo de operacoes por dia - 0 desliga
input int    InpMaxStopsSeguidos = 3;      // Para no dia apos tantos stops seguidos - 0 desliga

input group "Aprendizado de maquina (Random Forest)"
input ENUM_MODO_FILTRO InpModoFiltro = FILTRO_OTIMIZADO;  // O que o modelo faz com os candidatos
// ALVO e o rotulo da nossa proposta. Com ele, a operacao que fecha com lucro
// no encerramento conta como erro, e o modelo aprende sobretudo a evitar
// sinais tardios. LUCRO e a nossa segunda tentativa: conta como acerto toda
// operacao que termina com lucro depois dos custos, por qualquer saida.
input ENUM_CRITERIO_ROTULO InpCriterioRotulo = ROTULO_ALVO;  // O que o modelo aprende como acerto
input int    InpPregoesTreino    = 90;    // Janela de treino (pregoes)
input int    InpPregoesValidacao = 30;    // Janela de validacao (pregoes), sempre depois do treino
input int    InpPregoesExecucao  = 20;    // Janela de execucao: retreina a cada tantos pregoes
input int    InpArvores          = 100;   // Arvores da floresta
input int    InpSemente          = 42;    // Semente fixa: o mesmo teste da o mesmo resultado
input double InpLimiarPadrao     = 0.50;  // [PADRAO] Limiar p* de entrada
input double InpFracaoPadrao     = 0.35;  // [PADRAO] Fracao do treino por arvore
input int    InpVariaveisPadrao  = 4;     // [PADRAO] Variaveis sorteadas por divisao
input int    InpMinOperacoesVal  = 20;    // [OTIMIZADO] Minimo de operacoes na validacao
input double InpMinFatorLucroVal = 1.05;  // [OTIMIZADO] Fator de lucro minimo na validacao
input double InpCustoOperacao    = 3.0;   // Custo por contrato por operacao (R$), ida e volta

input group "Execucao"
input ulong  InpMagic        = 20263;  // Magic Number (identifica as posicoes deste robo)
// Calculamos os indicadores na serie continua WIN$, que nao e negociavel na
// conta real: ali as ordens vao para o contrato vigente (ex.: WINZ26).
input string InpSimboloOrdens = "";    // Simbolo das ordens - vazio usa o do grafico
input bool   InpLogDetalhado = true;   // Registrar no Diario o motivo de cada recusa
input string InpRotulo       = "";     // Rotulo dos arquivos de relatorio (opcional)

//+------------------------------------------------------------------+
//| Constantes                                                       |
//+------------------------------------------------------------------+
// Grade da otimizacao: 3 fracoes x 2 quantidades de variaveis = 6 florestas
// por ciclo, cada uma avaliada em 13 limiares. Sao 78 combinacoes. Mantivemos
// a grade pequena de proposito: quanto mais se testa, maior a chance de a
// melhor combinacao ter sido sorte.
const double GRADE_FRACAO[]    = {0.20, 0.35, 0.50};
const int    GRADE_VARIAVEIS[] = {4, 8};
const double LIMIAR_MINIMO     = 0.40;
const double LIMIAR_PASSO      = 0.025;
const int    LIMIAR_PASSOS     = 13;      // 0,40 ate 0,70

// As variaveis de contexto (percentil do ATR, volume relativo) olham ate 20
// pregoes para tras, e precisam de ao menos 5 para fazer sentido.
const int PREGOES_CONTEXTO     = 20;
const int MIN_PREGOES_CONTEXTO = 5;

// Sem um minimo de exemplos de cada classe nao ha o que aprender.
const int MIN_EXEMPLOS_CLASSE = 20;

// Decidimos esta regra antes de ver qualquer resultado: se a janela render
// menos de 200 candidatos, o treino passa a 180 pregoes.
const int MIN_CANDIDATOS_JANELA   = 200;
const int PREGOES_TREINO_ESTENDIDO = 180;

const string NOME_VARIAVEL[N_VARIAVEIS] = {
   "adx", "inclinacao_adx", "diferenca_di",
   "atr_sobre_preco", "percentil_atr", "amplitude_dia",
   "retorno_1", "retorno_4", "retorno_16",
   "distancia_vwap", "posicao_no_dia", "gap_abertura",
   "volume_relativo",
   "minutos_abertura", "dia_semana",
   "sentido", "candidatos_no_dia"
};

const ulong DESVIO_MAXIMO_PONTOS = 50;   // desvio de preco aceito no envio da ordem
const long  MARGEM_STOPS_PONTOS  = 15;   // folga sobre a distancia minima de stops

//+------------------------------------------------------------------+
//| Estado global                                                    |
//+------------------------------------------------------------------+
CTrade g_trade;

int g_dmi_handle = INVALID_HANDLE;   // ADX, DI+ e DI- nos buffers 0, 1 e 2
int g_atr_handle = INVALID_HANDLE;

string g_simbolo     = "";    // simbolo em que as ordens sao enviadas
double g_ponto       = 0.0;
double g_tick_size   = 0.0;
double g_valor_ponto = 0.0;   // R$ por ponto, por contrato
double g_vol_min     = 0.0;
double g_vol_max     = 0.0;
double g_vol_step    = 0.0;

int g_min_inicio     = 0;
int g_min_fim        = 0;
int g_min_fechamento = 0;

datetime g_barra_avaliada    = 0;
datetime g_dia               = 0;
bool     g_bloqueado_hoje    = false;
string   g_ultima_recusa     = "";
datetime g_painel_atualizado = 0;

// Resumo do pregao, recalculado so quando um negocio novo entra no historico.
double g_capital_dia       = 0.0;    // saldo na abertura do pregao: base dos limites em %
bool   g_dia_desatualizado = true;
double g_realizado_dia     = 0.0;
int    g_operacoes_dia     = 0;
int    g_stops_seguidos    = 0;

// Modelo em uso e posicao no ciclo de retreino.
CDecisionForestShell g_floresta;
bool   g_tem_floresta      = false;   // existe uma floresta treinada na memoria
bool   g_modelo_aprovado   = false;   // o ciclo atual pode operar
double g_limiar            = 0.0;     // p* do ciclo atual
bool   g_ciclo_pendente    = true;    // e hora de treinar
int    g_pregoes_no_ciclo  = 0;       // pregoes operados desde o ultimo treino
int    g_ciclos            = 0;
double g_ultimo_p          = -1.0;
string g_estado_modelo     = "aguardando o primeiro treino";
int    g_arquivo_sinais    = INVALID_HANDLE;

//+------------------------------------------------------------------+
//| Diario                                                           |
//+------------------------------------------------------------------+
void Log(const string mensagem) {
   Print(mensagem);
}

// Os motivos de recusa se repetem a cada barra. Registramos so quando o
// motivo muda: o Diario fica legivel e nenhuma recusa se perde.
void LogRecusa(const string motivo) {
   if(!InpLogDetalhado)
      return;
   if(motivo == g_ultima_recusa)
      return;
   g_ultima_recusa = motivo;
   Print("[RECUSA] ", motivo);
}

string NomeModo() {
   if(InpModoFiltro == FILTRO_DESLIGADO) return "sem_filtro";
   if(InpModoFiltro == FILTRO_PADRAO)    return "padrao";
   return "otimizado";
}

string NomeArquivo(const string tipo) {
   string rotulo = (InpRotulo == "") ? NomeModo() : InpRotulo;
   return "CataVentoSeletivo_" + tipo + "_" + rotulo + ".csv";
}

double LimiteGanhoDia() { return g_capital_dia * InpGanhoMaxDiaPct / 100.0; }
double LimitePerdaDia() { return g_capital_dia * InpPerdaMaxDiaPct / 100.0; }

bool SaidasFixas() { return (InpStopPontos > 0 && InpAlvoPontos > 0); }

// Distancias de stop, alvo e gatilho da trava, em preco. No padrao sao
// multiplos do ATR da barra do sinal. Usamos esta mesma funcao no treino e
// nas ordens, para o rotulo simular exatamente as saidas que o robo pratica.
void DistanciasDeSaida(const double atr, double &stop, double &alvo, double &gatilho) {
   if(SaidasFixas()) {
      stop    = InpStopPontos    * g_ponto;
      alvo    = InpAlvoPontos    * g_ponto;
      gatilho = InpGatilhoPontos * g_ponto;
   } else {
      stop    = InpStopATR    * atr;
      alvo    = InpAlvoATR    * atr;
      gatilho = InpGatilhoATR * atr;
   }
}

//+------------------------------------------------------------------+
//| Horarios                                                         |
//+------------------------------------------------------------------+
bool SomenteDigitos(const string texto) {
   int tamanho = StringLen(texto);
   if(tamanho == 0)
      return false;
   for(int i = 0; i < tamanho; i++) {
      ushort caractere = StringGetCharacter(texto, i);
      if(caractere < '0' || caractere > '9')
         return false;
   }
   return true;
}

// Converte "HH:MM" em minutos desde a meia-noite. Retorna false se o texto
// nao for um horario valido - o OnInit usa isso para recusar o parametro.
bool ParseHora(const string texto, int &minutos) {
   string partes[];
   if(StringSplit(texto, ':', partes) != 2)
      return false;

   string hora = partes[0];
   string minuto = partes[1];
   StringTrimLeft(hora);
   StringTrimRight(hora);
   StringTrimLeft(minuto);
   StringTrimRight(minuto);

   if(!SomenteDigitos(hora) || !SomenteDigitos(minuto))
      return false;

   int hh = (int)StringToInteger(hora);
   int mm = (int)StringToInteger(minuto);
   if(hh < 0 || hh > 23 || mm < 0 || mm > 59)
      return false;

   minutos = hh * 60 + mm;
   return true;
}

int MinutosDoDia(const datetime instante) {
   MqlDateTime partes;
   TimeToStruct(instante, partes);
   return partes.hour * 60 + partes.min;
}

int ChaveDoDia(const datetime instante) {
   MqlDateTime partes;
   TimeToStruct(instante, partes);
   return partes.year * 10000 + partes.mon * 100 + partes.day;
}

int DiaDaSemana(const datetime instante) {
   MqlDateTime partes;
   TimeToStruct(instante, partes);
   return partes.day_of_week;
}

datetime InicioDoDia(const datetime instante) {
   MqlDateTime partes;
   TimeToStruct(instante, partes);
   partes.hour = 0;
   partes.min  = 0;
   partes.sec  = 0;
   return StructToTime(partes);
}

bool DentroDaJanela() {
   int agora = MinutosDoDia(TimeCurrent());
   return (agora >= g_min_inicio && agora <= g_min_fim);
}

bool PassouDoFechamento() {
   return (MinutosDoDia(TimeCurrent()) >= g_min_fechamento);
}

//+------------------------------------------------------------------+
//| Barras e indicadores                                             |
//+------------------------------------------------------------------+
// Carrega as barras do grafico e os quatro buffers do mesmo intervalo. Se
// alguma serie vier com tamanho diferente, os indices nao se correspondem e
// nada pode ser calculado: a funcao recusa e o chamador tenta de novo depois.
bool CarregarSerie(const datetime de, const datetime ate, Serie &s) {
   s.n = CopyRates(_Symbol, _Period, de, ate, s.barra);
   if(s.n <= 0)
      return false;

   if(CopyBuffer(g_dmi_handle, 0, de, ate, s.adx)      != s.n ||
      CopyBuffer(g_dmi_handle, 1, de, ate, s.di_mais)  != s.n ||
      CopyBuffer(g_dmi_handle, 2, de, ate, s.di_menos) != s.n ||
      CopyBuffer(g_atr_handle, 0, de, ate, s.atr)      != s.n)
      return false;

   ArrayResize(s.dia, s.n);
   ArrayResize(s.minuto, s.n);
   for(int i = 0; i < s.n; i++) {
      s.dia[i]    = ChaveDoDia(s.barra[i].time);
      s.minuto[i] = MinutosDoDia(s.barra[i].time);
   }
   return true;
}

double VolumeDaBarra(const MqlRates &barra) {
   return (barra.real_volume > 0) ? (double)barra.real_volume : (double)barra.tick_volume;
}

//+------------------------------------------------------------------+
//| A regra: quando a barra i gera um candidato                      |
//+------------------------------------------------------------------+
// A barra i precisa estar fechada e a entrada acontece na abertura da barra
// i+1, no mesmo pregao e dentro da janela de entradas.
//   Compra: DI+ > DI-, ADX no minimo e subindo.
//   Venda:  DI- > DI+, ADX no minimo e subindo.
// As duas regras sao a mesma expressao com DI+ e DI- trocados.
bool RegraDispara(const Serie &s, const int i, int &sentido, string &motivo) {
   sentido = 0;
   if(i < 1 || i + 1 >= s.n) {
      motivo = "barra sem vizinhas no historico";
      return false;
   }
   if(s.dia[i] != s.dia[i + 1]) {
      motivo = "a barra seguinte ja e de outro pregao";
      return false;
   }
   if(s.minuto[i + 1] < g_min_inicio || s.minuto[i + 1] > g_min_fim) {
      motivo = "fora da janela de entradas";
      return false;
   }

   double adx = s.adx[i], adx_anterior = s.adx[i - 1], atr = s.atr[i];
   if(adx == EMPTY_VALUE || adx_anterior == EMPTY_VALUE || atr == EMPTY_VALUE || atr <= 0) {
      motivo = "indicadores ainda sem valor";
      return false;
   }
   if(adx < InpADXMinimo) {
      motivo = StringFormat("ADX %.1f < %.1f: tendencia sem forca", adx, InpADXMinimo);
      return false;
   }
   if(adx <= adx_anterior) {
      motivo = StringFormat("ADX %.1f nao esta subindo (anterior %.1f)", adx, adx_anterior);
      return false;
   }

   if(s.di_mais[i] > s.di_menos[i])
      sentido = 1;
   else if(s.di_menos[i] > s.di_mais[i])
      sentido = -1;
   else {
      motivo = "DI+ e DI- empatados: sem direcao definida";
      return false;
   }
   return true;
}

//+------------------------------------------------------------------+
//| As 17 variaveis que o modelo enxerga                             |
//+------------------------------------------------------------------+
// Calculamos tudo na barra i, ja fechada, so com o que existia ate ali. O
// que tem direcao nos multiplicamos pelo sentido da operacao, para que um
// unico modelo sirva a compras e vendas: "preco acima da VWAP" a favor de uma
// compra e o mesmo fato que "preco abaixo da VWAP" a favor de uma venda.
bool CalcularVariaveis(const Serie &s, const int i, const int sentido, double &x[]) {
   if(i < 16)
      return false;

   double atr = s.atr[i];
   double fechamento = s.barra[i].close;
   if(atr <= 0 || fechamento <= 0)
      return false;

   // --- o pregao ate a barra i --------------------------------------
   int inicio = i;
   while(inicio > 0 && s.dia[inicio - 1] == s.dia[i])
      inicio--;
   if(inicio == 0)
      return false;   // sem o fechamento do pregao anterior nao ha gap

   double maxima = s.barra[inicio].high, minima = s.barra[inicio].low;
   double soma_preco_volume = 0.0, soma_volume = 0.0;
   int candidatos_no_dia = 0;
   for(int j = inicio; j <= i; j++) {
      maxima = MathMax(maxima, s.barra[j].high);
      minima = MathMin(minima, s.barra[j].low);
      double volume = VolumeDaBarra(s.barra[j]);
      double tipico = (s.barra[j].high + s.barra[j].low + s.barra[j].close) / 3.0;
      soma_preco_volume += tipico * volume;
      soma_volume       += volume;
      if(j < i) {
         int outro_sentido;
         string sem_uso;
         if(RegraDispara(s, j, outro_sentido, sem_uso))
            candidatos_no_dia++;
      }
   }
   double vwap = (soma_volume > 0) ? soma_preco_volume / soma_volume : fechamento;
   double amplitude = maxima - minima;
   double posicao = (amplitude > 0) ? (fechamento - minima) / amplitude : 0.5;
   if(sentido < 0)
      posicao = 1.0 - posicao;

   // --- contexto: ate 20 pregoes para tras ---------------------------
   int pregoes_anteriores = 0, dia_corrente = s.dia[i];
   int barras_atr = 0, barras_atr_menores = 0, barras_volume = 0;
   double soma_volume_horario = 0.0;
   for(int j = i - 1; j >= 0; j--) {
      if(s.dia[j] != dia_corrente) {
         dia_corrente = s.dia[j];
         pregoes_anteriores++;
         if(pregoes_anteriores > PREGOES_CONTEXTO)
            break;
      }
      if(s.atr[j] != EMPTY_VALUE && s.atr[j] > 0) {
         barras_atr++;
         if(s.atr[j] <= atr)
            barras_atr_menores++;
      }
      if(pregoes_anteriores >= 1 && s.minuto[j] == s.minuto[i]) {
         soma_volume_horario += VolumeDaBarra(s.barra[j]);
         barras_volume++;
      }
   }
   if(pregoes_anteriores < MIN_PREGOES_CONTEXTO || barras_atr == 0 || barras_volume == 0)
      return false;

   double volume_medio = soma_volume_horario / barras_volume;
   if(volume_medio <= 0)
      return false;

   // Tendencia
   x[0]  = s.adx[i];
   x[1]  = s.adx[i] - s.adx[i - 3];
   x[2]  = sentido * (s.di_mais[i] - s.di_menos[i]);
   // Volatilidade
   x[3]  = atr / fechamento;
   x[4]  = (double)barras_atr_menores / barras_atr;
   x[5]  = amplitude / atr;
   // Momento
   x[6]  = sentido * (fechamento - s.barra[i - 1].close)  / atr;
   x[7]  = sentido * (fechamento - s.barra[i - 4].close)  / atr;
   x[8]  = sentido * (fechamento - s.barra[i - 16].close) / atr;
   // Posicao no dia
   x[9]  = sentido * (fechamento - vwap) / atr;
   x[10] = posicao;
   x[11] = sentido * (s.barra[inicio].open - s.barra[inicio - 1].close) / atr;
   // Fluxo
   x[12] = VolumeDaBarra(s.barra[i]) / volume_medio;
   // Calendario
   x[13] = s.minuto[i + 1] - 9 * 60;
   x[14] = DiaDaSemana(s.barra[i].time);
   // Sinal
   x[15] = sentido;
   x[16] = candidatos_no_dia;

   for(int k = 0; k < N_VARIAVEIS; k++)
      if(!MathIsValidNumber(x[k]))
         return false;
   return true;
}

//+------------------------------------------------------------------+
//| O rotulo: metodo das tres barreiras                              |
//+------------------------------------------------------------------+
// Simulamos o candidato minuto a minuto com as MESMAS saidas do robo: stop,
// alvo, trava no zero a zero e encerramento por horario. Se a mesma barra de
// 1 minuto toca stop e alvo, contamos como stop - na duvida, o pior caso.
// 'cursor' so anda para a frente, porque os candidatos chegam em ordem.
bool RotularCandidato(const MqlRates &m1[], const int &dia_m1[], const int &minuto_m1[],
                      const int n_m1, int &cursor, const double preco_entrada,
                      const double atr, Candidato &c) {
   while(cursor < n_m1 && m1[cursor].time < c.entrada)
      cursor++;

   double dist_stop, dist_alvo, dist_gatilho;
   DistanciasDeSaida(atr, dist_stop, dist_alvo, dist_gatilho);

   int    dia     = ChaveDoDia(c.entrada);
   double stop    = preco_entrada - c.sentido * dist_stop;
   double alvo    = preco_entrada + c.sentido * dist_alvo;
   double gatilho = preco_entrada + c.sentido * dist_gatilho;
   bool   travado = false;

   c.rotulo = 0;
   int j = cursor;
   for(; j < n_m1 && dia_m1[j] == dia; j++) {
      if(minuto_m1[j] >= g_min_fechamento) {
         c.pontos     = c.sentido * (m1[j].open - preco_entrada);
         c.saida      = m1[j].time;
         c.tipo_saida = SAIDA_HORARIO;
         return true;
      }

      bool tocou_stop = (c.sentido > 0) ? (m1[j].low <= stop)  : (m1[j].high >= stop);
      bool tocou_alvo = (c.sentido > 0) ? (m1[j].high >= alvo) : (m1[j].low <= alvo);

      if(tocou_stop) {
         c.pontos     = c.sentido * (stop - preco_entrada);
         c.saida      = m1[j].time;
         c.tipo_saida = travado ? SAIDA_ZERO : SAIDA_STOP;
         return true;
      }
      if(tocou_alvo) {
         c.pontos     = dist_alvo;
         c.saida      = m1[j].time;
         c.tipo_saida = SAIDA_ALVO;
         c.rotulo     = 1;
         return true;
      }
      if(InpTravaZeroAZero && !travado) {
         bool tocou_gatilho = (c.sentido > 0) ? (m1[j].high >= gatilho) : (m1[j].low <= gatilho);
         if(tocou_gatilho) {
            travado = true;
            stop = preco_entrada;
         }
      }
   }

   // O pregao acabou antes do horario de encerramento (pregao curto).
   if(j == cursor)
      return false;   // nao ha barras de 1 minuto para este candidato
   c.pontos     = c.sentido * (m1[j - 1].close - preco_entrada);
   c.saida      = m1[j - 1].time;
   c.tipo_saida = SAIDA_HORARIO;
   return true;
}

// Aplica o criterio de acerto escolhido ao desfecho ja simulado.
int RotuloDoCandidato(const Candidato &c) {
   if(InpCriterioRotulo == ROTULO_LUCRO)
      return (c.pontos * g_valor_ponto - InpCustoOperacao > 0) ? 1 : 0;
   return (c.tipo_saida == SAIDA_ALVO) ? 1 : 0;
}

//+------------------------------------------------------------------+
//| Random Forest (ALGLIB)                                           |
//+------------------------------------------------------------------+
// Treina com os candidatos dos pregoes [de, ate). So cerca de 12% batem o
// alvo, entao replicamos os exemplos positivos ate empatar com os negativos
// - apenas aqui, no treino. A validacao nunca tem replicas. Por causa das
// replicas, o erro out-of-bag da ALGLIB nao vale como evidencia: medimos
// isso antes de comecar, e nao o usamos em lugar nenhum.
bool TreinarFloresta(const Candidato &cs[], const int de, const int ate,
                     const double fracao, const int variaveis,
                     CDecisionForestShell &floresta, int &linhas) {
   int total = ArraySize(cs);
   int positivos = 0, negativos = 0;
   for(int i = 0; i < total; i++) {
      if(cs[i].pregao < de || cs[i].pregao >= ate)
         continue;
      if(cs[i].rotulo == 1) positivos++;
      else                  negativos++;
   }
   if(positivos < MIN_EXEMPLOS_CLASSE || negativos < MIN_EXEMPLOS_CLASSE)
      return false;

   int replicas = (int)MathMax(1, MathRound((double)negativos / positivos));
   linhas = negativos + positivos * replicas;

   CMatrixDouble dados;
   dados.Resize(linhas, N_VARIAVEIS + 1);
   int linha = 0;
   for(int i = 0; i < total; i++) {
      if(cs[i].pregao < de || cs[i].pregao >= ate)
         continue;
      int copias = (cs[i].rotulo == 1) ? replicas : 1;
      for(int r = 0; r < copias; r++) {
         for(int k = 0; k < N_VARIAVEIS; k++)
            dados.Set(linha, k, cs[i].x[k]);
         dados.Set(linha, N_VARIAVEIS, cs[i].rotulo);
         linha++;
      }
   }

   CDecisionForestBuilder construtor;
   CDFReportShell relatorio;
   CAlglib::DFBuilderCreate(construtor);
   CAlglib::DFBuilderSetDataset(construtor, dados, linhas, N_VARIAVEIS, 2);
   CAlglib::DFBuilderSetSubsampleRatio(construtor, fracao);
   CAlglib::DFBuilderSetRndVars(construtor, variaveis);
   CAlglib::DFBuilderSetSeed(construtor, InpSemente);
   CAlglib::DFBuilderBuildRandomForest(construtor, InpArvores, floresta, relatorio);
   return true;
}

// P = fracao das arvores que votam na classe 1. Como o treino e balanceado,
// P ordena os candidatos, mas nao e a chance real de bater o alvo.
double FracaoDeVotos(CDecisionForestShell &floresta, const double &x[]) {
   double entrada[], saida[];
   ArrayResize(entrada, N_VARIAVEIS);
   for(int k = 0; k < N_VARIAVEIS; k++)
      entrada[k] = x[k];
   CAlglib::DFProcess(floresta, entrada, saida);
   return (ArraySize(saida) >= 2) ? saida[1] : 0.0;
}

void PreverCandidatos(CDecisionForestShell &floresta, Candidato &cs[], const int de, const int ate) {
   int total = ArraySize(cs);
   for(int i = 0; i < total; i++)
      if(cs[i].pregao >= de && cs[i].pregao < ate)
         cs[i].p = FracaoDeVotos(floresta, cs[i].x);
}

// Area sob a curva ROC dos pregoes [de, ate): a chance de um candidato com
// rotulo 1 ter recebido P maior que um com rotulo 0. 0,5 = sorteio.
double CalcularAUC(const Candidato &cs[], const int de, const int ate) {
   double pares[][2];
   int total = ArraySize(cs), n = 0;
   ArrayResize(pares, total);
   for(int i = 0; i < total; i++) {
      if(cs[i].pregao < de || cs[i].pregao >= ate)
         continue;
      pares[n][0] = cs[i].p;
      pares[n][1] = cs[i].rotulo;
      n++;
   }
   if(n == 0)
      return 0.5;
   ArrayResize(pares, n);
   ArraySort(pares);

   double soma_postos_positivos = 0.0;
   int positivos = 0;
   int i = 0;
   while(i < n) {
      int j = i;
      while(j + 1 < n && pares[j + 1][0] == pares[i][0])
         j++;
      double posto_medio = (i + j) / 2.0 + 1.0;   // empates dividem o posto
      for(int k = i; k <= j; k++) {
         if(pares[k][1] > 0.5) {
            soma_postos_positivos += posto_medio;
            positivos++;
         }
      }
      i = j + 1;
   }
   int negativos = n - positivos;
   if(positivos == 0 || negativos == 0)
      return 0.5;
   return (soma_postos_positivos - positivos * (positivos + 1) / 2.0) / ((double)positivos * negativos);
}

//+------------------------------------------------------------------+
//| Funcao objetivo: operar os candidatos filtrados na validacao     |
//+------------------------------------------------------------------+
// Percorre os candidatos dos pregoes [de, ate) como o robo faria: uma posicao
// por vez, com os mesmos limites diarios, entrando so quando P >= limiar. O
// resultado e em reais e ja desconta o custo de cada operacao. Escolhemos
// como funcao objetivo o fator de recuperacao (lucro liquido / maior
// rebaixamento): um modelo pode acertar muito e ainda perder dinheiro, e e
// o dinheiro que nos interessa.
void SimularOperacoes(const Candidato &cs[], const int de, const int ate,
                      const double limiar, Desempenho &d) {
   double contratos = (InpModoLote == LOTE_FIXO) ? InpLote : 1.0;
   double capital = AccountInfoDouble(ACCOUNT_BALANCE);
   double limite_ganho = capital * InpGanhoMaxDiaPct / 100.0;
   double limite_perda = capital * InpPerdaMaxDiaPct / 100.0;
   double ganhos = 0.0, perdas = 0.0, saldo = 0.0, pico = 0.0;
   datetime ocupado_ate = 0;
   int pregao = -1, operacoes_dia = 0, stops_seguidos = 0;
   double resultado_dia = 0.0;

   d.operacoes = 0;
   d.rebaixamento = 0.0;

   int total = ArraySize(cs);
   for(int i = 0; i < total; i++) {
      if(cs[i].pregao < de || cs[i].pregao >= ate)
         continue;
      if(cs[i].pregao != pregao) {
         pregao = cs[i].pregao;
         operacoes_dia = 0;
         stops_seguidos = 0;
         resultado_dia = 0.0;
      }
      if(cs[i].entrada < ocupado_ate)
         continue;
      if(InpMaxOperacoesDia > 0 && operacoes_dia >= InpMaxOperacoesDia)
         continue;
      if(InpMaxStopsSeguidos > 0 && stops_seguidos >= InpMaxStopsSeguidos)
         continue;
      if(limite_ganho > 0 && resultado_dia >= limite_ganho)
         continue;
      if(limite_perda > 0 && resultado_dia <= -limite_perda)
         continue;
      if(cs[i].p < limiar)
         continue;

      double resultado = (cs[i].pontos * g_valor_ponto - InpCustoOperacao) * contratos;
      if(resultado > 0) ganhos += resultado;
      else              perdas -= resultado;

      saldo += resultado;
      pico = MathMax(pico, saldo);
      d.rebaixamento = MathMax(d.rebaixamento, pico - saldo);

      resultado_dia += resultado;
      ocupado_ate = cs[i].saida;
      operacoes_dia++;
      stops_seguidos = (cs[i].tipo_saida == SAIDA_STOP) ? stops_seguidos + 1 : 0;
      d.operacoes++;
   }

   d.liquido     = ganhos - perdas;
   d.fator_lucro = (perdas > 0) ? ganhos / perdas : (ganhos > 0 ? 99.0 : 0.0);

   // Restricoes: amostra minima e fator de lucro minimo. Quem viola fica com
   // -1 e nunca e escolhido.
   if(d.operacoes < InpMinOperacoesVal || d.fator_lucro < InpMinFatorLucroVal)
      d.recuperacao = -1.0;
   else
      d.recuperacao = d.liquido / MathMax(d.rebaixamento, 1.0);
}

//+------------------------------------------------------------------+
//| Importancia das variaveis                                        |
//+------------------------------------------------------------------+
// Medimos a importancia por permutacao, na validacao: embaralhamos uma
// variavel por vez entre os candidatos e vemos quanto a AUC cai. Variavel
// que o modelo nao usa pode ser embaralhada a vontade sem custo. Preferimos
// esta medida porque ela usa dados que a floresta nao viu e nao depende do
// out-of-bag, que as replicas distorcem.
void CalcularImportancia(CDecisionForestShell &floresta, Candidato &cs[],
                         const int de, const int ate, double &importancia[]) {
   ArrayResize(importancia, N_VARIAVEIS);
   ArrayInitialize(importancia, 0.0);

   int indices[];
   int total = ArraySize(cs), n = 0;
   ArrayResize(indices, total);
   for(int i = 0; i < total; i++)
      if(cs[i].pregao >= de && cs[i].pregao < ate)
         indices[n++] = i;
   if(n < 2)
      return;

   PreverCandidatos(floresta, cs, de, ate);
   double auc_base = CalcularAUC(cs, de, ate);

   double original[];
   ArrayResize(original, n);
   for(int k = 0; k < N_VARIAVEIS; k++) {
      for(int j = 0; j < n; j++)
         original[j] = cs[indices[j]].x[k];

      // Embaralhamento de Fisher-Yates com gerador proprio e semente fixa,
      // para o mesmo teste dar sempre a mesma importancia.
      uint estado = (uint)(InpSemente * 7919 + k * 104729 + 1);
      double embaralhado[];
      ArrayCopy(embaralhado, original);
      for(int j = n - 1; j > 0; j--) {
         estado = estado * 1664525 + 1013904223;
         int troca = (int)((estado >> 8) % (uint)(j + 1));
         double valor = embaralhado[j];
         embaralhado[j] = embaralhado[troca];
         embaralhado[troca] = valor;
      }
      for(int j = 0; j < n; j++)
         cs[indices[j]].x[k] = embaralhado[j];

      PreverCandidatos(floresta, cs, de, ate);
      importancia[k] = auc_base - CalcularAUC(cs, de, ate);

      for(int j = 0; j < n; j++)
         cs[indices[j]].x[k] = original[j];
   }
}

//+------------------------------------------------------------------+
//| Modelo em arquivo                                                |
//+------------------------------------------------------------------+
// Na conta, gravamos o modelo de cada ciclo em arquivo. Se o terminal for
// reiniciado no meio de um ciclo, o robo volta com o MESMO modelo e o mesmo
// limiar, em vez de retreinar fora de hora. No Testador nao gravamos nem
// lemos nada: cada teste comeca sem modelo.
string ArquivoDoModelo(const string extensao) {
   return StringFormat("CataVentoSeletivo_modelo_%s_%I64u.%s", _Symbol, InpMagic, extensao);
}

void GravarModelo(const datetime data_treino, const bool aprovado) {
   if(MQLInfoInteger(MQL_TESTER))
      return;

   int arquivo = FileOpen(ArquivoDoModelo("txt"), FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(arquivo == INVALID_HANDLE)
      return;
   FileWriteString(arquivo, StringFormat("%I64d;%d;%.4f;%d\r\n", (long)data_treino, aprovado ? 1 : 0, g_limiar, g_ciclos));
   FileClose(arquivo);

   if(!aprovado)
      return;
   string texto;
   CAlglib::DFSerialize(g_floresta, texto);
   arquivo = FileOpen(ArquivoDoModelo("bin"), FILE_WRITE | FILE_BIN | FILE_ANSI);
   if(arquivo == INVALID_HANDLE)
      return;
   FileWriteString(arquivo, texto);
   FileClose(arquivo);
   Log(StringFormat("Modelo do ciclo %d gravado em %s", g_ciclos, ArquivoDoModelo("bin")));
}

// Retorna true se havia um modelo gravado e ele ainda esta dentro da janela
// de execucao. Caso contrario o robo treina normalmente na primeira barra.
bool CarregarModelo() {
   if(MQLInfoInteger(MQL_TESTER))
      return false;

   int arquivo = FileOpen(ArquivoDoModelo("txt"), FILE_READ | FILE_TXT | FILE_ANSI);
   if(arquivo == INVALID_HANDLE)
      return false;
   string partes[];
   int campos = StringSplit(FileReadString(arquivo), ';', partes);
   FileClose(arquivo);
   if(campos < 4)
      return false;

   datetime data_treino = (datetime)StringToInteger(partes[0]);
   bool     aprovado    = (StringToInteger(partes[1]) == 1);

   // Pregoes ja operados com esse modelo, contados nas barras do grafico.
   MqlRates barras[];
   int n = CopyRates(_Symbol, _Period, InicioDoDia(data_treino), TimeCurrent(), barras);
   if(n <= 0)
      return false;
   int pregoes = 0, ultimo = 0;
   for(int i = 0; i < n; i++) {
      int dia = ChaveDoDia(barras[i].time);
      if(dia != ultimo) {
         ultimo = dia;
         pregoes++;
      }
   }
   int hoje = ChaveDoDia(TimeCurrent());
   int no_ciclo = (ultimo == hoje) ? pregoes - 1 : pregoes;   // o dia do treino conta como zero
   if(no_ciclo < 0 || no_ciclo >= InpPregoesExecucao)
      return false;

   if(aprovado) {
      arquivo = FileOpen(ArquivoDoModelo("bin"), FILE_READ | FILE_BIN | FILE_ANSI);
      if(arquivo == INVALID_HANDLE)
         return false;
      string texto = FileReadString(arquivo, (int)FileSize(arquivo));
      FileClose(arquivo);
      if(StringLen(texto) == 0)
         return false;
      CAlglib::DFUnserialize(texto, g_floresta);
   }

   g_tem_floresta     = aprovado;
   g_modelo_aprovado  = aprovado;
   g_limiar           = StringToDouble(partes[2]);
   g_ciclos           = (int)StringToInteger(partes[3]);
   g_pregoes_no_ciclo = no_ciclo;
   g_ciclo_pendente   = false;
   g_estado_modelo    = StringFormat("ciclo %d recarregado do arquivo: %s", g_ciclos,
                                     aprovado ? StringFormat("p* %.3f", g_limiar) : "sem operar");
   Log(StringFormat("Modelo de %s recarregado | %s | %d de %d pregoes ja operados",
                    TimeToString(data_treino, TIME_DATE), aprovado ? StringFormat("p* %.3f", g_limiar) : "ciclo sem modelo aprovado",
                    no_ciclo, InpPregoesExecucao));
   return true;
}

//+------------------------------------------------------------------+
//| Um ciclo da janela movel                                         |
//+------------------------------------------------------------------+
void RegistrarCiclo(const string linha) {
   int arquivo = FileOpen(NomeArquivo("ciclos"), FILE_READ | FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_COMMON);
   if(arquivo == INVALID_HANDLE)
      return;
   FileSeek(arquivo, 0, SEEK_END);
   FileWriteString(arquivo, linha + "\r\n");
   FileClose(arquivo);
}

// Monta os candidatos rotulados dos ultimos (treino + validacao) pregoes
// completos, escolhe os parametros e deixa em g_floresta o modelo que vai
// operar os proximos pregoes. Retorna false se ainda nao ha historico: o
// chamador tenta de novo na barra seguinte.
bool ExecutarCiclo(const int pregoes_treino) {
   uint  relogio = GetTickCount();
   int   janela  = pregoes_treino + InpPregoesValidacao;
   datetime agora = TimeCurrent();

   // --- 1. barras do grafico, com folga para o contexto das variaveis --
   int dias_corridos = (int)((janela + PREGOES_CONTEXTO + 10) * 1.5) + 15;
   Serie s;
   if(!CarregarSerie(agora - (datetime)dias_corridos * 86400, agora, s)) {
      g_estado_modelo = "aguardando historico das barras";
      LogRecusa("treino adiado: barras ou indicadores ainda indisponiveis");
      return false;
   }

   // --- 2. pregoes completos: todos, menos o de hoje --------------------
   int hoje = ChaveDoDia(agora);
   int pregao_da_barra[];
   ArrayResize(pregao_da_barra, s.n);
   int completos = 0, ultimo_dia = 0;
   for(int i = 0; i < s.n; i++) {
      if(s.dia[i] >= hoje) {
         pregao_da_barra[i] = -1;
         continue;
      }
      if(s.dia[i] != ultimo_dia) {
         ultimo_dia = s.dia[i];
         completos++;
      }
      pregao_da_barra[i] = completos - 1;
   }
   if(completos < janela + MIN_PREGOES_CONTEXTO) {
      g_estado_modelo = StringFormat("aguardando historico (%d de %d pregoes)",
                                     completos, janela + MIN_PREGOES_CONTEXTO);
      LogRecusa(StringFormat("treino adiado: %d pregoes completos no historico, sao necessarios %d",
                             completos, janela + MIN_PREGOES_CONTEXTO));
      return false;
   }
   int primeiro = completos - janela;   // pregao mais antigo da janela

   // --- 3. barras de 1 minuto da janela, para rotular -------------------
   datetime inicio_janela = 0;
   for(int i = 0; i < s.n; i++) {
      if(pregao_da_barra[i] == primeiro) {
         inicio_janela = s.barra[i].time;
         break;
      }
   }
   MqlRates m1[];
   int n_m1 = CopyRates(_Symbol, PERIOD_M1, inicio_janela, agora, m1);
   if(n_m1 <= 0) {
      g_estado_modelo = "aguardando historico de 1 minuto";
      LogRecusa("treino adiado: barras de 1 minuto indisponiveis");
      return false;
   }
   int dia_m1[], minuto_m1[];
   ArrayResize(dia_m1, n_m1);
   ArrayResize(minuto_m1, n_m1);
   for(int i = 0; i < n_m1; i++) {
      dia_m1[i]    = ChaveDoDia(m1[i].time);
      minuto_m1[i] = MinutosDoDia(m1[i].time);
   }

   // --- 4. candidatos: regra + variaveis + rotulo -----------------------
   Candidato cs[];
   ArrayResize(cs, 0, 4096);
   int cursor = 0, descartados = 0;
   for(int i = 0; i + 1 < s.n; i++) {
      if(pregao_da_barra[i] < primeiro)
         continue;
      int sentido;
      string sem_uso;
      if(!RegraDispara(s, i, sentido, sem_uso))
         continue;

      Candidato c;
      c.entrada = s.barra[i + 1].time;
      c.pregao  = pregao_da_barra[i] - primeiro;
      c.sentido = sentido;
      c.p       = 1.0;
      if(!CalcularVariaveis(s, i, sentido, c.x) ||
         !RotularCandidato(m1, dia_m1, minuto_m1, n_m1, cursor, s.barra[i + 1].open, s.atr[i], c)) {
         descartados++;
         continue;
      }
      c.rotulo = RotuloDoCandidato(c);
      int n = ArraySize(cs);
      ArrayResize(cs, n + 1, 4096);
      cs[n] = c;
   }
   int total = ArraySize(cs);
   int positivos = 0;
   for(int i = 0; i < total; i++)
      positivos += cs[i].rotulo;

   // Poucos candidatos: refaz o ciclo com a janela de treino estendida.
   if(total < MIN_CANDIDATOS_JANELA && pregoes_treino < PREGOES_TREINO_ESTENDIDO) {
      Log(StringFormat("[CICLO] so %d candidatos em %d pregoes (minimo %d): treino estendido para %d pregoes",
                       total, janela, MIN_CANDIDATOS_JANELA, PREGOES_TREINO_ESTENDIDO));
      return ExecutarCiclo(PREGOES_TREINO_ESTENDIDO);
   }

   // --- 5. o modelo que esta saindo, medido no que ele nunca viu --------
   // Os ultimos pregoes da janela sao exatamente os que o modelo anterior
   // operou. E a nossa unica medida de acerto do modelo fora da amostra.
   double auc_fora = -1.0;
   if(g_tem_floresta) {
      PreverCandidatos(g_floresta, cs, janela - InpPregoesExecucao, janela);
      auc_fora = CalcularAUC(cs, janela - InpPregoesExecucao, janela);
   }

   // Referencia: a validacao operada sem filtro nenhum.
   for(int i = 0; i < total; i++)
      cs[i].p = 1.0;
   Desempenho sem_filtro;
   SimularOperacoes(cs, pregoes_treino, janela, 0.0, sem_filtro);

   // --- 6. escolha dos parametros ---------------------------------------
   double fracao = InpFracaoPadrao, limiar = InpLimiarPadrao, auc_validacao = -1.0;
   int    variaveis = InpVariaveisPadrao, linhas = 0;
   bool   aprovado = true;
   Desempenho melhor;
   melhor.operacoes = 0; melhor.liquido = 0; melhor.fator_lucro = 0;
   melhor.rebaixamento = 0; melhor.recuperacao = -1.0;

   if(InpModoFiltro == FILTRO_OTIMIZADO) {
      CDecisionForestShell tentativa;
      for(int f = 0; f < ArraySize(GRADE_FRACAO); f++) {
         for(int v = 0; v < ArraySize(GRADE_VARIAVEIS); v++) {
            if(!TreinarFloresta(cs, 0, pregoes_treino, GRADE_FRACAO[f], GRADE_VARIAVEIS[v], tentativa, linhas))
               continue;
            PreverCandidatos(tentativa, cs, pregoes_treino, janela);
            double auc = CalcularAUC(cs, pregoes_treino, janela);

            for(int k = 0; k < LIMIAR_PASSOS; k++) {
               double candidato_limiar = LIMIAR_MINIMO + k * LIMIAR_PASSO;
               Desempenho d;
               SimularOperacoes(cs, pregoes_treino, janela, candidato_limiar - 1e-9, d);
               if(d.recuperacao > melhor.recuperacao) {
                  melhor        = d;
                  fracao        = GRADE_FRACAO[f];
                  variaveis     = GRADE_VARIAVEIS[v];
                  limiar        = candidato_limiar;
                  auc_validacao = auc;
               }
            }
         }
      }
      // Nenhuma combinacao cumpriu os minimos: o robo nao opera neste ciclo.
      aprovado = (melhor.recuperacao > 0);
   }

   // --- 7. o que pesou: importancia das variaveis na validacao ----------
   double importancia[];
   ArrayResize(importancia, N_VARIAVEIS);
   ArrayInitialize(importancia, 0.0);
   if(aprovado) {
      CDecisionForestShell so_treino;
      if(TreinarFloresta(cs, 0, pregoes_treino, fracao, variaveis, so_treino, linhas)) {
         CalcularImportancia(so_treino, cs, pregoes_treino, janela, importancia);
         if(InpModoFiltro == FILTRO_PADRAO) {
            PreverCandidatos(so_treino, cs, pregoes_treino, janela);
            auc_validacao = CalcularAUC(cs, pregoes_treino, janela);
            SimularOperacoes(cs, pregoes_treino, janela, limiar - 1e-9, melhor);
         }
      }
   }

   // --- 8. modelo final: retreina na janela inteira ---------------------
   bool treinou = false;
   if(aprovado) {
      treinou = TreinarFloresta(cs, 0, janela, fracao, variaveis, g_floresta, linhas);
      if(!treinou)
         aprovado = false;
   }
   g_tem_floresta    = treinou;
   g_modelo_aprovado = aprovado;
   g_limiar          = limiar;
   g_ciclos++;
   g_pregoes_no_ciclo = 0;
   g_ciclo_pendente   = false;
   g_ultima_recusa    = "";
   GravarModelo(agora, aprovado);

   uint duracao = GetTickCount() - relogio;
   if(aprovado)
      g_estado_modelo = StringFormat("ciclo %d: p* %.3f | fracao %.2f | %d variaveis", g_ciclos, limiar, fracao, variaveis);
   else
      g_estado_modelo = StringFormat("ciclo %d: nenhuma combinacao aprovada, sem operar", g_ciclos);

   Log(StringFormat("[CICLO %d] %s | %d candidatos em %d pregoes (%d descartados) | y=1 em %.1f%% | treino em %u ms",
                    g_ciclos, TimeToString(agora, TIME_DATE), total, janela, descartados,
                    total > 0 ? 100.0 * positivos / total : 0.0, duracao));
   Log(StringFormat("[CICLO %d] validacao sem filtro: %d operacoes, fator de lucro %.2f, liquido R$ %.0f",
                    g_ciclos, sem_filtro.operacoes, sem_filtro.fator_lucro, sem_filtro.liquido));
   if(InpModoFiltro == FILTRO_OTIMIZADO) {
      if(aprovado)
         Log(StringFormat("[CICLO %d] ESCOLHIDO p* %.3f, fracao %.2f, %d variaveis | validacao: %d operacoes, fator de lucro %.2f, liquido R$ %.0f, rebaixamento R$ %.0f, recuperacao %.2f, AUC %.3f",
                          g_ciclos, limiar, fracao, variaveis, melhor.operacoes, melhor.fator_lucro,
                          melhor.liquido, melhor.rebaixamento, melhor.recuperacao, auc_validacao));
      else
         Log(StringFormat("[CICLO %d] NENHUMA das combinacoes cumpriu %d operacoes e fator de lucro %.2f: o robo nao opera ate o proximo treino",
                          g_ciclos, InpMinOperacoesVal, InpMinFatorLucroVal));
   } else {
      Log(StringFormat("[CICLO %d] parametros padrao: p* %.3f, fracao %.2f, %d variaveis",
                       g_ciclos, limiar, fracao, variaveis));
   }
   if(auc_fora >= 0)
      Log(StringFormat("[CICLO %d] modelo anterior nos %d pregoes que operou (fora da amostra): AUC %.3f",
                       g_ciclos, InpPregoesExecucao, auc_fora));

   if(aprovado) {
      // As tres variaveis que mais pesaram, para o Diario.
      int ordem[N_VARIAVEIS];
      for(int k = 0; k < N_VARIAVEIS; k++)
         ordem[k] = k;
      for(int a = 0; a < 3; a++)
         for(int k = a + 1; k < N_VARIAVEIS; k++)
            if(importancia[ordem[k]] > importancia[ordem[a]]) {
               int troca = ordem[a]; ordem[a] = ordem[k]; ordem[k] = troca;
            }
      Log(StringFormat("[CICLO %d] variaveis que mais pesaram na validacao: %s (%.3f), %s (%.3f), %s (%.3f)",
                       g_ciclos, NOME_VARIAVEL[ordem[0]], importancia[ordem[0]],
                       NOME_VARIAVEL[ordem[1]], importancia[ordem[1]],
                       NOME_VARIAVEL[ordem[2]], importancia[ordem[2]]));
   }

   string colunas_importancia = "";
   for(int k = 0; k < N_VARIAVEIS; k++)
      colunas_importancia += StringFormat(";%.4f", importancia[k]);

   RegistrarCiclo(StringFormat("%d;%s;%d;%d;%d;%.4f;%d;%.2f;%d;%.3f;%d;%.3f;%.2f;%.2f;%.3f;%.4f;%.4f;%d;%.3f;%.2f;%u",
                               g_ciclos, TimeToString(agora, TIME_DATE), pregoes_treino, total, positivos,
                               total > 0 ? (double)positivos / total : 0.0,
                               aprovado ? 1 : 0, fracao, variaveis, limiar,
                               melhor.operacoes, melhor.fator_lucro, melhor.liquido,
                               melhor.rebaixamento, melhor.recuperacao,
                               auc_validacao, auc_fora,
                               sem_filtro.operacoes, sem_filtro.fator_lucro, sem_filtro.liquido,
                               duracao) + colunas_importancia);
   return true;
}

//+------------------------------------------------------------------+
//| Posicoes do robo                                                 |
//|                                                                  |
//| Toda varredura filtra por Magic Number E simbolo, para nunca      |
//| tocar em posicao manual ou de outro robo.                        |
//+------------------------------------------------------------------+
bool EhPosicaoPropria(const ulong ticket) {
   if(ticket == 0)
      return false;
   if(!PositionSelectByTicket(ticket))
      return false;
   if(PositionGetInteger(POSITION_MAGIC) != (long)InpMagic)
      return false;
   if(PositionGetString(POSITION_SYMBOL) != g_simbolo)
      return false;
   return true;
}

bool TemPosicaoPropria() {
   for(int i = PositionsTotal() - 1; i >= 0; i--) {
      if(EhPosicaoPropria(PositionGetTicket(i)))
         return true;
   }
   return false;
}

void FecharPosicoesProprias(const string motivo) {
   for(int i = PositionsTotal() - 1; i >= 0; i--) {
      ulong ticket = PositionGetTicket(i);
      if(!EhPosicaoPropria(ticket))
         continue;

      g_trade.PositionClose(ticket);

      uint retcode = g_trade.ResultRetcode();
      if(retcode == TRADE_RETCODE_DONE || retcode == TRADE_RETCODE_PLACED)
         Log(StringFormat("POSICAO FECHADA | ticket %I64u | motivo: %s", ticket, motivo));
      else
         Log(StringFormat("FALHA AO FECHAR | ticket %I64u | motivo: %s | retcode %u (%s)",
                          ticket, motivo, retcode, g_trade.ResultRetcodeDescription()));
   }
}

//+------------------------------------------------------------------+
//| Resultado do dia e limites diarios                               |
//+------------------------------------------------------------------+
// Rele os negocios do pregao e refaz os tres numeros que os limites usam:
// resultado realizado, operacoes abertas e stops seguidos. So roda quando um
// negocio novo entrou no historico (OnTradeTransaction) ou o dia virou.
void AtualizarResumoDoDia() {
   if(!g_dia_desatualizado)
      return;

   if(!HistorySelect(g_dia, TimeCurrent() + 1)) {
      LogRecusa("nao foi possivel ler o historico de negocios do dia");
      return;
   }

   g_realizado_dia  = 0.0;
   g_operacoes_dia  = 0;
   g_stops_seguidos = 0;

   int negocios = HistoryDealsTotal();
   for(int i = 0; i < negocios; i++) {
      ulong ticket = HistoryDealGetTicket(i);
      if(ticket == 0)
         continue;
      if(HistoryDealGetInteger(ticket, DEAL_MAGIC) != (long)InpMagic)
         continue;
      if(HistoryDealGetString(ticket, DEAL_SYMBOL) != g_simbolo)
         continue;

      double resultado = HistoryDealGetDouble(ticket, DEAL_PROFIT)
                       + HistoryDealGetDouble(ticket, DEAL_SWAP)
                       + HistoryDealGetDouble(ticket, DEAL_COMMISSION);
      g_realizado_dia += resultado;

      long entrada = HistoryDealGetInteger(ticket, DEAL_ENTRY);
      if(entrada == DEAL_ENTRY_IN) {
         g_operacoes_dia++;
      } else if(entrada == DEAL_ENTRY_OUT) {
         // Stop com prejuizo conta para a sequencia. Saida no zero a zero, no
         // alvo ou por horario quebra a sequencia.
         bool stop_com_perda = (HistoryDealGetInteger(ticket, DEAL_REASON) == DEAL_REASON_SL && resultado < 0);
         g_stops_seguidos = stop_com_perda ? g_stops_seguidos + 1 : 0;
      }
   }
   g_dia_desatualizado = false;
}

// Resultado realizado do pregao mais o resultado em aberto das posicoes.
double ResultadoDoDia() {
   AtualizarResumoDoDia();
   double total = g_realizado_dia;
   for(int i = PositionsTotal() - 1; i >= 0; i--) {
      ulong ticket = PositionGetTicket(i);
      if(!EhPosicaoPropria(ticket))
         continue;
      total += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
   }
   return total;
}

// Virada do pregao: libera os limites do dia e conta mais um pregao no ciclo
// do modelo. Ao completar a janela de execucao, marca o retreino.
void AtualizarDia() {
   datetime hoje = InicioDoDia(TimeCurrent());
   if(hoje == g_dia)
      return;

   bool primeiro_tick = (g_dia == 0);   // o robo acabou de ser ligado
   g_dia = hoje;
   g_bloqueado_hoje = false;
   g_ultima_recusa = "";
   g_dia_desatualizado = true;
   g_capital_dia = AccountInfoDouble(ACCOUNT_BALANCE);

   // O dia do treino e o primeiro pregao operado; ao virar o vigesimo
   // primeiro, o modelo sai e o robo retreina.
   if(InpModoFiltro != FILTRO_DESLIGADO && !g_ciclo_pendente && !primeiro_tick) {
      g_pregoes_no_ciclo++;
      if(g_pregoes_no_ciclo >= InpPregoesExecucao)
         g_ciclo_pendente = true;
   }
   if(InpLogDetalhado)
      Log(StringFormat("=== Novo pregao: %s | limites do dia liberados ===", TimeToString(hoje, TIME_DATE)));
}

// Retorna true quando o robo esta bloqueado para o resto do dia. Ao atingir
// o limite pela primeira vez, encerra as posicoes abertas.
bool TravaDiariaAtingida() {
   if(g_bloqueado_hoje)
      return true;

   double resultado = ResultadoDoDia();

   if(InpGanhoMaxDiaPct > 0 && resultado >= LimiteGanhoDia()) {
      g_bloqueado_hoje = true;
      Log(StringFormat("TRAVA DIARIA | ganho maximo atingido: R$ %.2f (limite R$ %.2f, %.2f%% do capital)",
                       resultado, LimiteGanhoDia(), InpGanhoMaxDiaPct));
      FecharPosicoesProprias("ganho maximo diario");
      return true;
   }
   if(InpPerdaMaxDiaPct > 0 && resultado <= -LimitePerdaDia()) {
      g_bloqueado_hoje = true;
      Log(StringFormat("TRAVA DIARIA | perda maxima atingida: R$ %.2f (limite R$ -%.2f, %.2f%% do capital)",
                       resultado, LimitePerdaDia(), InpPerdaMaxDiaPct));
      FecharPosicoesProprias("perda maxima diaria");
      return true;
   }
   return false;
}

//+------------------------------------------------------------------+
//| Volume e stops                                                   |
//+------------------------------------------------------------------+
double NormalizarVolume(double volume) {
   double minimo = g_vol_min;
   if(g_vol_step > g_vol_min && g_vol_step > 0)
      minimo = g_vol_step;

   if(volume < minimo)
      volume = minimo;

   if(g_vol_step > 0) {
      volume = MathFloor(volume / g_vol_step + 1e-9) * g_vol_step;
      if(volume <= 0)
         volume = minimo;
   }

   if(g_vol_max > 0 && volume > g_vol_max)
      volume = g_vol_max;

   return NormalizeDouble(volume, 2);
}

// Contratos da operacao. No modo por risco, a perda no stop nao deve passar
// de R% do capital; sinal com P alto arrisca mais. Sem modelo, vale o risco
// base. O resultado fica entre 1 contrato e o teto.
double CalcularLote(const double atr, const double p) {
   if(InpModoLote == LOTE_FIXO)
      return NormalizarVolume(InpLote);

   double risco_pct = (InpModoFiltro != FILTRO_DESLIGADO && p >= InpPSinalForte) ? InpRiscoFortePct : InpRiscoBasePct;
   double risco_reais = AccountInfoDouble(ACCOUNT_BALANCE) * risco_pct / 100.0;
   double dist_stop, dist_alvo, dist_gatilho;
   DistanciasDeSaida(atr, dist_stop, dist_alvo, dist_gatilho);
   double perda_por_contrato = dist_stop * g_valor_ponto;
   double contratos = (perda_por_contrato > 0) ? MathFloor(risco_reais / perda_por_contrato) : 1.0;
   contratos = MathMax(1.0, MathMin(InpLoteMaximo, contratos));
   return NormalizarVolume(contratos);
}

// Afasta stop e alvo ate a distancia minima exigida pelo simbolo e arredonda
// os precos para o passo de tick. Sem isso a corretora recusa a ordem.
void AjustarStops(const double preco_entrada, double &sl, double &tp, const bool compra) {
   long stops_level = SymbolInfoInteger(g_simbolo, SYMBOL_TRADE_STOPS_LEVEL);
   long spread      = SymbolInfoInteger(g_simbolo, SYMBOL_SPREAD);

   double distancia = (stops_level + MARGEM_STOPS_PONTOS) * g_ponto;
   double minimo_por_spread = spread * g_ponto * 3;
   if(distancia < minimo_por_spread)
      distancia = minimo_por_spread;

   if(compra) {
      if(preco_entrada - sl < distancia) sl = preco_entrada - distancia;
      if(tp - preco_entrada < distancia) tp = preco_entrada + distancia;
   } else {
      if(sl - preco_entrada < distancia) sl = preco_entrada + distancia;
      if(preco_entrada - tp < distancia) tp = preco_entrada - distancia;
   }

   if(g_tick_size > 0) {
      sl = MathRound(sl / g_tick_size) * g_tick_size;
      tp = MathRound(tp / g_tick_size) * g_tick_size;

      double dist_sl = compra ? (preco_entrada - sl) : (sl - preco_entrada);
      double dist_tp = compra ? (tp - preco_entrada) : (preco_entrada - tp);
      if(dist_sl < distancia) sl += compra ? -g_tick_size : g_tick_size;
      if(dist_tp < distancia) tp += compra ? g_tick_size : -g_tick_size;
   }

   sl = NormalizeDouble(sl, _Digits);
   tp = NormalizeDouble(tp, _Digits);
}

// Move o stop para o preco de entrada quando a operacao ja andou o gatilho a
// favor. Roda a cada tick, porque o preco pode fazer o percurso inteiro
// dentro de uma barra.
//
// O gatilho e uma fracao fixa da distancia ate o alvo (1,5 ATR de 3 ATR, no
// padrao), entao nos o tiramos da propria posicao: nao depende de nenhuma
// variavel guardada, e continua certo se o robo for reiniciado com posicao
// aberta.
// Com saidas fixas, o gatilho e o valor em pontos informado.
void AplicarTravaZeroAZero() {
   if(!InpTravaZeroAZero)
      return;

   for(int i = PositionsTotal() - 1; i >= 0; i--) {
      ulong ticket = PositionGetTicket(i);
      if(!EhPosicaoPropria(ticket))
         continue;

      bool   compra  = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      double entrada = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl      = PositionGetDouble(POSITION_SL);
      double tp      = PositionGetDouble(POSITION_TP);
      if(tp <= 0)
         continue;

      // Ja protegida? Nada a fazer.
      if(sl > 0 && ((compra && sl >= entrada) || (!compra && sl <= entrada)))
         continue;

      double atual = compra ? SymbolInfoDouble(g_simbolo, SYMBOL_BID)
                            : SymbolInfoDouble(g_simbolo, SYMBOL_ASK);
      if(atual <= 0)
         continue;

      double gatilho = SaidasFixas() ? InpGatilhoPontos * g_ponto
                                     : MathAbs(tp - entrada) * InpGatilhoATR / InpAlvoATR;
      double a_favor = compra ? (atual - entrada) : (entrada - atual);
      if(a_favor < gatilho)
         continue;

      // A corretora exige distancia minima entre o stop e o preco corrente.
      long stops_level = SymbolInfoInteger(g_simbolo, SYMBOL_TRADE_STOPS_LEVEL);
      if(a_favor < (stops_level + MARGEM_STOPS_PONTOS) * g_ponto)
         continue;

      double novo_sl = NormalizeDouble(entrada, _Digits);
      if(g_trade.PositionModify(ticket, novo_sl, tp)) {
         if(InpLogDetalhado)
            Log(StringFormat("ZERO A ZERO | ticket %I64u | stop movido para a entrada %s (%.0f pts a favor)",
                             ticket, DoubleToString(novo_sl, _Digits), a_favor / g_ponto));
      } else {
         LogRecusa(StringFormat("falha ao mover o stop para o zero a zero: retcode %u (%s)",
                                g_trade.ResultRetcode(), g_trade.ResultRetcodeDescription()));
      }
   }
}

//+------------------------------------------------------------------+
//| Envio de ordem                                                   |
//+------------------------------------------------------------------+
bool EnviarOrdem(const bool compra, const double atr, const double p) {
   double preco = compra ? SymbolInfoDouble(g_simbolo, SYMBOL_ASK)
                         : SymbolInfoDouble(g_simbolo, SYMBOL_BID);
   if(preco <= 0) {
      LogRecusa("preco de mercado indisponivel");
      return false;
   }

   double dist_stop, dist_alvo, dist_gatilho;
   DistanciasDeSaida(atr, dist_stop, dist_alvo, dist_gatilho);
   double sl = compra ? preco - dist_stop : preco + dist_stop;
   double tp = compra ? preco + dist_alvo : preco - dist_alvo;
   AjustarStops(preco, sl, tp, compra);

   double lote = CalcularLote(atr, p);
   string comentario = StringFormat("CVS %s P=%.2f", compra ? "C" : "V", p);

   bool retorno_funcao = compra
                       ? g_trade.Buy(lote, g_simbolo, 0.0, sl, tp, comentario)
                       : g_trade.Sell(lote, g_simbolo, 0.0, sl, tp, comentario);

   // O booleano acima diz apenas que a requisicao saiu. Quem confirma que o
   // servidor aceitou a ordem e o retcode.
   uint retcode = g_trade.ResultRetcode();
   if(retcode != TRADE_RETCODE_DONE && retcode != TRADE_RETCODE_PLACED) {
      Log(StringFormat("ORDEM RECUSADA | %s | retorno da funcao: %s | retcode %u (%s)",
                       comentario, retorno_funcao ? "true" : "false",
                       retcode, g_trade.ResultRetcodeDescription()));
      return false;
   }

   double preco_executado = g_trade.ResultPrice();
   if(preco_executado <= 0)
      preco_executado = preco;
   if(InpLogDetalhado)
      Log(StringFormat("%s EXECUTADA | preco %s | lote %.2f | ATR %.0f | SL %s (%.0f pts) | TP %s (%.0f pts)",
                       compra ? "COMPRA" : "VENDA",
                       DoubleToString(preco_executado, _Digits), lote, atr,
                       DoubleToString(sl, _Digits), MathAbs(preco_executado - sl) / g_ponto,
                       DoubleToString(tp, _Digits), MathAbs(tp - preco_executado) / g_ponto));
   return true;
}

//+------------------------------------------------------------------+
//| Arquivo de sinais                                                |
//+------------------------------------------------------------------+
// Registramos cada candidato que chegou ao modelo, com as 17 variaveis, o P
// e a decisao. E o que nos permite conferir as variaveis contra o grafico.
void RegistrarSinal(const datetime entrada, const int sentido, const double p,
                    const string decisao, const bool tem_variaveis, const double &x[]) {
   if(g_arquivo_sinais == INVALID_HANDLE)
      return;
   string linha = StringFormat("%s;%s;%s;%s;%s",
                               TimeToString(entrada, TIME_DATE | TIME_MINUTES),
                               sentido > 0 ? "compra" : "venda",
                               InpModoFiltro == FILTRO_DESLIGADO ? "" : DoubleToString(p, 2),
                               InpModoFiltro == FILTRO_DESLIGADO ? "" : DoubleToString(g_limiar, 3),
                               decisao);
   for(int k = 0; k < N_VARIAVEIS; k++)
      linha += tem_variaveis ? StringFormat(";%.5f", x[k]) : ";";
   FileWriteString(g_arquivo_sinais, linha + "\r\n");
}

//+------------------------------------------------------------------+
//| Decisao de entrada: regra, limites e modelo, nessa ordem         |
//+------------------------------------------------------------------+
void AvaliarEntrada() {
   // Barras recentes, com os 20 pregoes de contexto que as variaveis usam.
   // A ultima barra da serie e a que acabou de abrir; a penultima e a que
   // acabou de fechar, e e nela que a regra e avaliada.
   Serie s;
   datetime agora = TimeCurrent();
   if(!CarregarSerie(agora - (datetime)(PREGOES_CONTEXTO * 2 + 15) * 86400, agora, s) || s.n < 3) {
      LogRecusa("barras ou indicadores indisponiveis");
      return;
   }
   int i = s.n - 2;

   // 1. A regra.
   int sentido;
   string motivo;
   if(!RegraDispara(s, i, sentido, motivo)) {
      LogRecusa(motivo);
      return;
   }

   // 2. Limites de operacoes do dia.
   AtualizarResumoDoDia();
   if(InpMaxOperacoesDia > 0 && g_operacoes_dia >= InpMaxOperacoesDia) {
      LogRecusa(StringFormat("limite de %d operacoes por dia atingido", InpMaxOperacoesDia));
      return;
   }
   if(InpMaxStopsSeguidos > 0 && g_stops_seguidos >= InpMaxStopsSeguidos) {
      LogRecusa(StringFormat("%d stops seguidos: sem novas entradas ate o proximo pregao", g_stops_seguidos));
      return;
   }

   // 3. O modelo. As variaveis sao calculadas em qualquer modo, para o
   //    arquivo de sinais; so com o modelo ligado elas decidem a entrada.
   double x[];
   ArrayResize(x, N_VARIAVEIS);
   bool tem_variaveis = CalcularVariaveis(s, i, sentido, x);

   double p = 1.0;
   bool aceito = true;
   string decisao = "sem_modelo";
   if(InpModoFiltro != FILTRO_DESLIGADO) {
      if(!g_modelo_aprovado) {
         LogRecusa("sem modelo aprovado neste ciclo: " + g_estado_modelo);
         return;
      }
      if(!tem_variaveis) {
         LogRecusa("variaveis do modelo indisponiveis para esta barra");
         return;
      }
      p = FracaoDeVotos(g_floresta, x);
      g_ultimo_p = p;
      aceito = (p >= g_limiar - 1e-9);
      decisao = aceito ? "aceito" : "recusado";
      if(InpLogDetalhado)
         Log(StringFormat("[FILTRO] %s %s pelo modelo: P %.2f %s p* %.3f",
                          sentido > 0 ? "COMPRA" : "VENDA", aceito ? "aceita" : "recusada",
                          p, aceito ? ">=" : "<", g_limiar));
   }
   RegistrarSinal(s.barra[i + 1].time, sentido, p, decisao, tem_variaveis, x);
   if(!aceito)
      return;

   if(InpLogDetalhado)
      Log(StringFormat("[SINAL] %s | DI+ %.2f DI- %.2f | ADX %.2f subindo (anterior %.2f) | ATR %.0f",
                       sentido > 0 ? "COMPRA" : "VENDA", s.di_mais[i], s.di_menos[i],
                       s.adx[i], s.adx[i - 1], s.atr[i]));
   g_ultima_recusa = "";
   EnviarOrdem(sentido > 0, s.atr[i], p);
}

//+------------------------------------------------------------------+
//| Painel do grafico                                                |
//+------------------------------------------------------------------+
void AtualizarPainel() {
   // No Testador sem visualizacao ninguem ve o painel.
   if(MQLInfoInteger(MQL_TESTER) && !MQLInfoInteger(MQL_VISUAL_MODE))
      return;

   datetime agora = TimeCurrent();
   if(agora == g_painel_atualizado)
      return;
   g_painel_atualizado = agora;

   string estado;
   if(g_bloqueado_hoje)             estado = "BLOQUEADO (limite diario)";
   else if(PassouDoFechamento())    estado = "ENCERRADO (horario)";
   else if(TemPosicaoPropria())     estado = "POSICAO ABERTA";
   else if(!DentroDaJanela())       estado = "FORA DA JANELA";
   else                             estado = "AGUARDANDO SINAL";

   string modelo;
   if(InpModoFiltro == FILTRO_DESLIGADO)
      modelo = "desligado (opera todo candidato)";
   else
      modelo = g_estado_modelo;

   Comment(StringFormat(
      "Cata-vento Seletivo - %s\n"
      "-----------------------------------\n"
      "Estado:            %s\n"
      "Modelo:            %s\n"
      "Ultimo P:          %s\n"
      "Pregoes no ciclo:  %d de %d\n"
      "Resultado do dia:  R$ %.2f (limites +%.0f / -%.0f)\n"
      "Operacoes no dia:  %d de %d | stops seguidos %d\n"
      "Janela:            %s as %s | encerra %s\n"
      "-----------------------------------",
      _Symbol, estado, modelo,
      g_ultimo_p >= 0 ? DoubleToString(g_ultimo_p, 2) : "-",
      g_pregoes_no_ciclo, InpPregoesExecucao,
      ResultadoDoDia(), LimiteGanhoDia(), LimitePerdaDia(),
      g_operacoes_dia, InpMaxOperacoesDia, g_stops_seguidos,
      InpHoraInicio, InpHoraFim, InpHoraFechamento));
}

//+------------------------------------------------------------------+
//| OnInit                                                           |
//+------------------------------------------------------------------+
int OnInit() {
   // --- validacao dos parametros -----------------------------------
   if(InpDMIPeriodo < 2 || InpATRPeriodo < 2) {
      Log("Parametro invalido: os periodos do DMI e do ATR devem ser 2 ou maiores.");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(InpADXMinimo <= 0 || InpADXMinimo >= 100) {
      Log("Parametro invalido: o ADX minimo deve ficar entre 0 e 100.");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(InpStopATR <= 0 || InpAlvoATR <= 0) {
      Log("Parametro invalido: os multiplos de stop e de alvo devem ser maiores que zero.");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(InpTravaZeroAZero && (InpGatilhoATR <= 0 || InpGatilhoATR >= InpAlvoATR)) {
      Log("Parametro invalido: o gatilho da trava deve ficar entre zero e o multiplo do alvo.");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(InpStopPontos < 0 || InpAlvoPontos < 0 || InpGatilhoPontos < 0 ||
      ((InpStopPontos > 0) != (InpAlvoPontos > 0))) {
      Log("Parametro invalido: para saidas fixas, informe stop E alvo em pontos (ou deixe os dois em 0).");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(SaidasFixas() && InpTravaZeroAZero && (InpGatilhoPontos <= 0 || InpGatilhoPontos >= InpAlvoPontos)) {
      Log("Parametro invalido: com saidas fixas, o gatilho da trava deve ficar entre zero e o alvo, em pontos.");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(InpLote <= 0 || InpLoteMaximo <= 0) {
      Log("Parametro invalido: a quantidade de contratos deve ser maior que zero.");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(InpModoLote == LOTE_POR_RISCO && (InpRiscoBasePct <= 0 || InpRiscoFortePct <= 0)) {
      Log("Parametro invalido: o risco por operacao deve ser maior que zero.");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(InpGanhoMaxDiaPct < 0 || InpPerdaMaxDiaPct < 0 || InpMaxOperacoesDia < 0 || InpMaxStopsSeguidos < 0) {
      Log("Parametro invalido: os limites diarios nao podem ser negativos (use 0 para desligar).");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(!ParseHora(InpHoraInicio, g_min_inicio) || !ParseHora(InpHoraFim, g_min_fim) ||
      !ParseHora(InpHoraFechamento, g_min_fechamento)) {
      Log("Parametro invalido: horario fora do formato HH:MM.");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(g_min_inicio >= g_min_fim) {
      Log("Parametro invalido: a primeira entrada deve ser anterior a ultima.");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(g_min_fechamento < g_min_fim) {
      Log("Parametro invalido: o encerramento nao pode ser anterior a ultima entrada.");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(InpModoFiltro != FILTRO_DESLIGADO) {
      if(InpPregoesTreino < 20 || InpPregoesValidacao < 5 || InpPregoesExecucao < 1) {
         Log("Parametro invalido: janelas minimas de 20 pregoes de treino, 5 de validacao e 1 de execucao.");
         return INIT_PARAMETERS_INCORRECT;
      }
      if(InpArvores < 1) {
         Log("Parametro invalido: a floresta precisa de ao menos 1 arvore.");
         return INIT_PARAMETERS_INCORRECT;
      }
      if(InpLimiarPadrao < 0 || InpLimiarPadrao > 1 || InpFracaoPadrao <= 0 || InpFracaoPadrao > 1 ||
         InpVariaveisPadrao < 1 || InpVariaveisPadrao > N_VARIAVEIS) {
         Log("Parametro invalido: limiar entre 0 e 1, fracao entre 0 e 1 e de 1 a 17 variaveis por divisao.");
         return INIT_PARAMETERS_INCORRECT;
      }
   }
   if(InpCustoOperacao < 0) {
      Log("Parametro invalido: o custo por operacao nao pode ser negativo.");
      return INIT_PARAMETERS_INCORRECT;
   }

   // --- simbolo das ordens e suas especificacoes ---------------------
   g_simbolo = InpSimboloOrdens;
   StringTrimLeft(g_simbolo);
   StringTrimRight(g_simbolo);
   if(g_simbolo == "")
      g_simbolo = _Symbol;
   if(!SymbolSelect(g_simbolo, true)) {
      Log(StringFormat("Parametro invalido: o simbolo de ordens %s nao existe nesta corretora.", g_simbolo));
      return INIT_PARAMETERS_INCORRECT;
   }

   g_ponto     = SymbolInfoDouble(g_simbolo, SYMBOL_POINT);
   g_tick_size = SymbolInfoDouble(g_simbolo, SYMBOL_TRADE_TICK_SIZE);
   g_vol_min   = SymbolInfoDouble(g_simbolo, SYMBOL_VOLUME_MIN);
   g_vol_max   = SymbolInfoDouble(g_simbolo, SYMBOL_VOLUME_MAX);
   g_vol_step  = SymbolInfoDouble(g_simbolo, SYMBOL_VOLUME_STEP);

   double valor_tick = SymbolInfoDouble(g_simbolo, SYMBOL_TRADE_TICK_VALUE);
   if(g_ponto <= 0 || g_tick_size <= 0 || valor_tick <= 0) {
      Log(StringFormat("Nao foi possivel ler as especificacoes de %s.", g_simbolo));
      return INIT_FAILED;
   }
   g_valor_ponto = valor_tick / g_tick_size;

   if(InpModoLote == LOTE_FIXO && g_vol_max > 0 && InpLote > g_vol_max) {
      Log(StringFormat("Parametro invalido: lote %.2f acima do maximo de %.2f para %s.", InpLote, g_vol_max, g_simbolo));
      return INIT_PARAMETERS_INCORRECT;
   }
   if(_Period != PERIOD_M15)
      Log("AVISO: o robo foi projetado e medido em barras de 15 minutos (M15).");

   // --- indicadores: criados uma unica vez, liberados no OnDeinit ----
   g_dmi_handle = iADX(_Symbol, _Period, InpDMIPeriodo);
   g_atr_handle = iATR(_Symbol, _Period, InpATRPeriodo);
   if(g_dmi_handle == INVALID_HANDLE || g_atr_handle == INVALID_HANDLE) {
      Log(StringFormat("Falha ao criar os indicadores (erro %d).", GetLastError()));
      return INIT_FAILED;
   }

   // --- objeto de negociacao ---------------------------------------
   g_trade.SetExpertMagicNumber(InpMagic);
   g_trade.SetDeviationInPoints(DESVIO_MAXIMO_PONTOS);
   g_trade.SetTypeFillingBySymbol(g_simbolo);

   // --- estado ------------------------------------------------------
   g_dia = 0;
   g_bloqueado_hoje = false;
   g_barra_avaliada = 0;
   g_ultima_recusa = "";
   g_painel_atualizado = 0;
   g_dia_desatualizado = true;
   g_tem_floresta = false;
   g_modelo_aprovado = false;
   g_ciclo_pendente = (InpModoFiltro != FILTRO_DESLIGADO);
   g_pregoes_no_ciclo = 0;
   g_ciclos = 0;
   g_ultimo_p = -1.0;

   g_capital_dia = AccountInfoDouble(ACCOUNT_BALANCE);
   g_estado_modelo = "aguardando o primeiro treino";

   // --- arquivos de relatorio: recomecam a cada execucao --------------
   if(InpModoFiltro != FILTRO_DESLIGADO) {
      int arquivo = FileOpen(NomeArquivo("ciclos"), FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_COMMON);
      if(arquivo != INVALID_HANDLE) {
         string cabecalho = "ciclo;data;pregoes_treino;candidatos;positivos;taxa_positivos;aprovado;fracao;variaveis;limiar;"
                            "val_operacoes;val_fator_lucro;val_liquido;val_rebaixamento;val_recuperacao;"
                            "auc_validacao;auc_fora_da_amostra;semfiltro_operacoes;semfiltro_fator_lucro;"
                            "semfiltro_liquido;treino_ms";
         for(int k = 0; k < N_VARIAVEIS; k++)
            cabecalho += ";imp_" + NOME_VARIAVEL[k];
         FileWriteString(arquivo, cabecalho + "\r\n");
         FileClose(arquivo);
      }
   }
   g_arquivo_sinais = FileOpen(NomeArquivo("sinais"), FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_COMMON);
   if(g_arquivo_sinais != INVALID_HANDLE) {
      string cabecalho = "entrada;sentido;p;limiar;decisao";
      for(int k = 0; k < N_VARIAVEIS; k++)
         cabecalho += ";" + NOME_VARIAVEL[k];
      FileWriteString(g_arquivo_sinais, cabecalho + "\r\n");
   }

   // --- modelo gravado de uma execucao anterior (so na conta) ---------
   if(InpModoFiltro != FILTRO_DESLIGADO)
      CarregarModelo();

   Log(StringFormat("Cata-vento Seletivo iniciado | sinais em %s, ordens em %s | DMI(%d), ADX >= %.0f | R$ %.2f por ponto",
                    _Symbol, g_simbolo, InpDMIPeriodo, InpADXMinimo, g_valor_ponto));
   if(SaidasFixas())
      Log(StringFormat("Saidas FIXAS em pontos: stop %.0f, alvo %.0f, trava apos %.0f", InpStopPontos, InpAlvoPontos, InpGatilhoPontos));
   else
      Log(StringFormat("Saidas em ATR(%d): stop %.1f, alvo %.1f, trava no zero a zero apos %.1f",
                       InpATRPeriodo, InpStopATR, InpAlvoATR, InpGatilhoATR));
   Log(InpModoLote == LOTE_FIXO
       ? StringFormat("Lote FIXO: %.0f contrato(s) por operacao", InpLote)
       : StringFormat("Lote POR RISCO: %.2f%% do capital por operacao, %.2f%% com P >= %.2f, de 1 a %.0f contratos",
                      InpRiscoBasePct, InpRiscoFortePct, InpPSinalForte, InpLoteMaximo));
   if(InpModoFiltro == FILTRO_DESLIGADO)
      Log("Modelo DESLIGADO: o robo opera todo candidato da regra.");
   else
      Log(StringFormat("Modelo %s | Random Forest de %d arvores | treino %d + validacao %d pregoes, retreina a cada %d",
                       InpModoFiltro == FILTRO_PADRAO ? "PADRAO" : "OTIMIZADO",
                       InpArvores, InpPregoesTreino, InpPregoesValidacao, InpPregoesExecucao));
   if(InpModoFiltro != FILTRO_DESLIGADO)
      Log(InpCriterioRotulo == ROTULO_ALVO
          ? "Rotulo do treino: ALVO (acerto = operacao que sai no alvo)"
          : "Rotulo do treino: LUCRO (acerto = operacao com lucro apos os custos)");
   Log(StringFormat("Janela %s as %s | encerramento %s | limites diarios +%.2f%% / -%.2f%% do capital | %d operacoes | %d stops seguidos",
                    InpHoraInicio, InpHoraFim, InpHoraFechamento,
                    InpGanhoMaxDiaPct, InpPerdaMaxDiaPct, InpMaxOperacoesDia, InpMaxStopsSeguidos));
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| OnDeinit                                                         |
//+------------------------------------------------------------------+
void OnDeinit(const int reason) {
   if(g_dmi_handle != INVALID_HANDLE) {
      IndicatorRelease(g_dmi_handle);
      g_dmi_handle = INVALID_HANDLE;
   }
   if(g_atr_handle != INVALID_HANDLE) {
      IndicatorRelease(g_atr_handle);
      g_atr_handle = INVALID_HANDLE;
   }
   if(g_arquivo_sinais != INVALID_HANDLE) {
      FileClose(g_arquivo_sinais);
      g_arquivo_sinais = INVALID_HANDLE;
   }
   Comment("");
   Log(StringFormat("Cata-vento Seletivo finalizado (motivo %d).", reason));
}

//+------------------------------------------------------------------+
//| OnTradeTransaction                                               |
//+------------------------------------------------------------------+
// Um negocio novo entrou no historico: o resumo do dia precisa ser refeito.
void OnTradeTransaction(const MqlTradeTransaction &transacao,
                        const MqlTradeRequest &pedido,
                        const MqlTradeResult &resultado) {
   if(transacao.type == TRADE_TRANSACTION_DEAL_ADD)
      g_dia_desatualizado = true;
}

//+------------------------------------------------------------------+
//| OnTick                                                           |
//|                                                                  |
//| Protecao (encerramento, limites diarios, zero a zero) roda a cada |
//| tick. Treino e decisao de entrada rodam so na barra fechada.      |
//+------------------------------------------------------------------+
void OnTick() {
   AtualizarDia();
   AtualizarPainel();

   // 1. Horario de encerramento: nenhuma posicao atravessa o pregao.
   if(PassouDoFechamento()) {
      if(TemPosicaoPropria())
         FecharPosicoesProprias("horario de encerramento");
      return;
   }

   // 2. Limites diarios de ganho e de perda.
   if(TravaDiariaAtingida())
      return;

   // 3. Protecao da posicao aberta.
   AplicarTravaZeroAZero();

   // 4. Daqui para baixo, so na barra fechada.
   datetime abertura = iTime(_Symbol, _Period, 0);
   if(abertura == 0 || abertura == g_barra_avaliada)
      return;
   g_barra_avaliada = abertura;

   // 5. Janela movel: na hora de retreinar, o modelo antigo sai de cena e
   //    so volta a haver entrada depois que o novo estiver pronto.
   if(InpModoFiltro != FILTRO_DESLIGADO && g_ciclo_pendente) {
      g_modelo_aprovado = false;
      if(!ExecutarCiclo(InpPregoesTreino))
         return;
   }

   // 6. Uma posicao por vez.
   if(TemPosicaoPropria())
      return;

   // 7. Janela de entradas.
   if(!DentroDaJanela()) {
      LogRecusa("fora da janela de entradas");
      return;
   }

   // 8. Regra, limites de operacoes e modelo.
   AvaliarEntrada();
}

//+------------------------------------------------------------------+
//| OnTester: relatorio proprio ao fim do backtest                   |
//+------------------------------------------------------------------+
// O Testador nao cobra corretagem nem derrapagem por conta propria. Aqui
// refazemos as contas com o custo informado em InpCustoOperacao, gravamos
// cada operacao em CSV e devolvemos o fator de recuperacao liquido de custos.
double OnTester() {
   if(!HistorySelect(0, TimeCurrent() + 1))
      return 0.0;

   int arquivo = FileOpen(NomeArquivo("operacoes"), FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_COMMON);
   if(arquivo != INVALID_HANDLE)
      FileWriteString(arquivo, "entrada;saida;sentido;contratos;preco_entrada;preco_saida;motivo_saida;p;resultado;resultado_com_custo\r\n");

   int    operacoes = 0, vencedoras = 0;
   double ganhos = 0, perdas = 0, ganhos_custo = 0, perdas_custo = 0;
   double saldo = 0, pico = 0, rebaixamento = 0;

   datetime hora_entrada = 0;
   double   preco_entrada = 0;
   string   comentario_entrada = "";
   long     tipo_entrada = 0;

   int negocios = HistoryDealsTotal();
   for(int i = 0; i < negocios; i++) {
      ulong ticket = HistoryDealGetTicket(i);
      if(ticket == 0)
         continue;
      if(HistoryDealGetInteger(ticket, DEAL_MAGIC) != (long)InpMagic)
         continue;
      if(HistoryDealGetString(ticket, DEAL_SYMBOL) != g_simbolo)
         continue;

      long entrada = HistoryDealGetInteger(ticket, DEAL_ENTRY);
      if(entrada == DEAL_ENTRY_IN) {
         hora_entrada       = (datetime)HistoryDealGetInteger(ticket, DEAL_TIME);
         preco_entrada      = HistoryDealGetDouble(ticket, DEAL_PRICE);
         comentario_entrada = HistoryDealGetString(ticket, DEAL_COMMENT);
         tipo_entrada       = HistoryDealGetInteger(ticket, DEAL_TYPE);
         continue;
      }
      if(entrada != DEAL_ENTRY_OUT)
         continue;

      double contratos = HistoryDealGetDouble(ticket, DEAL_VOLUME);
      double resultado = HistoryDealGetDouble(ticket, DEAL_PROFIT)
                       + HistoryDealGetDouble(ticket, DEAL_SWAP)
                       + HistoryDealGetDouble(ticket, DEAL_COMMISSION);
      double com_custo = resultado - InpCustoOperacao * contratos;

      operacoes++;
      if(resultado > 0) { ganhos += resultado; vencedoras++; }
      else              perdas -= resultado;
      if(com_custo > 0) ganhos_custo += com_custo;
      else              perdas_custo -= com_custo;

      saldo += com_custo;
      pico = MathMax(pico, saldo);
      rebaixamento = MathMax(rebaixamento, pico - saldo);

      string motivo;
      long razao = HistoryDealGetInteger(ticket, DEAL_REASON);
      if(razao == DEAL_REASON_SL)      motivo = (resultado < 0) ? "stop" : "zero_a_zero";
      else if(razao == DEAL_REASON_TP) motivo = "alvo";
      else                             motivo = "robo";

      string p = "";
      int posicao_p = StringFind(comentario_entrada, "P=");
      if(posicao_p >= 0)
         p = StringSubstr(comentario_entrada, posicao_p + 2);

      if(arquivo != INVALID_HANDLE)
         FileWriteString(arquivo, StringFormat("%s;%s;%s;%.0f;%.0f;%.0f;%s;%s;%.2f;%.2f\r\n",
                         TimeToString(hora_entrada, TIME_DATE | TIME_MINUTES),
                         TimeToString((datetime)HistoryDealGetInteger(ticket, DEAL_TIME), TIME_DATE | TIME_MINUTES),
                         tipo_entrada == DEAL_TYPE_BUY ? "compra" : "venda",
                         contratos, preco_entrada, HistoryDealGetDouble(ticket, DEAL_PRICE),
                         motivo, p, resultado, com_custo));
   }
   if(arquivo != INVALID_HANDLE)
      FileClose(arquivo);

   double liquido_custo = ganhos_custo - perdas_custo;
   Log(StringFormat("[RESUMO] modo %s | %d operacoes | acerto %.1f%%", NomeModo(), operacoes,
                    operacoes > 0 ? 100.0 * vencedoras / operacoes : 0.0));
   Log(StringFormat("[RESUMO] sem custos: liquido R$ %.2f | fator de lucro %.3f",
                    ganhos - perdas, perdas > 0 ? ganhos / perdas : 0.0));
   Log(StringFormat("[RESUMO] com R$ %.2f por contrato: liquido R$ %.2f | fator de lucro %.3f | rebaixamento R$ %.2f | recuperacao %.2f",
                    InpCustoOperacao, liquido_custo,
                    perdas_custo > 0 ? ganhos_custo / perdas_custo : 0.0,
                    rebaixamento, rebaixamento > 0 ? liquido_custo / rebaixamento : 0.0));

   return (rebaixamento > 0) ? liquido_custo / rebaixamento : 0.0;
}
//+------------------------------------------------------------------+
