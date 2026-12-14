//+------------------------------------------------------------------+
//|                                              HFM_AutoTrend_EA.mq5|
//|        Configurable moving-average crossover Expert Advisor      |
//+------------------------------------------------------------------+
#property copyright "MasterOption"
#property version   "1.00"
#property strict

#include <Trade/Trade.mqh>

CTrade trade;

input group "Strategy"
input ENUM_TIMEFRAMES InpTimeframe = PERIOD_CURRENT;
input int             InpFastPeriod = 20;
input int             InpSlowPeriod = 50;
input ENUM_MA_METHOD  InpFastMethod = MODE_EMA;
input ENUM_MA_METHOD  InpSlowMethod = MODE_EMA;
input ENUM_APPLIED_PRICE InpAppliedPrice = PRICE_CLOSE;

input group "Risk"
input double InpRiskPercent = 1.0;
input double InpFixedLot = 0.0;
input double InpStopLossATR = 1.5;
input double InpTakeProfitATR = 3.0;
input int    InpATRPeriod = 14;
input double InpMaximumSpreadPoints = 500.0;
input double InpMinimumVolume = 0.01;

input group "Trading"
input ulong  InpMagic = 635108;
input long   InpDeviationPoints = 20;
input bool   InpAllowBuy = true;
input bool   InpAllowSell = true;
input bool   InpCloseOnOppositeSignal = true;
input bool   InpAllowNewTradeInOpenPosition = false;

input group "Trading Hours"
input bool  InpUseTradingHours = false;
input int   InpStartHour = 7;
input int   InpEndHour = 19;

int fastHandle = INVALID_HANDLE;
int slowHandle = INVALID_HANDLE;
int atrHandle = INVALID_HANDLE;

//+------------------------------------------------------------------+
string SymbolForTrade()
{
   return _Symbol;
}

//+------------------------------------------------------------------+
bool IsTradingTime()
{
   if(!InpUseTradingHours)
      return true;

   MqlDateTime now;
   TimeToStruct(TimeCurrent(), now);

   if(InpStartHour < InpEndHour)
      return (now.hour >= InpStartHour && now.hour < InpEndHour);

   return (now.hour >= InpStartHour || now.hour < InpEndHour);
}

//+------------------------------------------------------------------+
bool SpreadIsAllowed()
{
   long spread = SymbolInfoInteger(SymbolForTrade(), SYMBOL_SPREAD);
   if(spread <= 0)
      return false;
   return (double)spread <= InpMaximumSpreadPoints;
}

//+------------------------------------------------------------------+
bool CopyIndicatorValue(int handle, double &value)
{
   double buffer[];
   ArraySetAsSeries(buffer, true);
   if(CopyBuffer(handle, 0, 0, 3, buffer) < 3)
      return false;
   value = buffer[0];
   return true;
}

//+------------------------------------------------------------------+
bool CopyIndicatorValues(int handle, double &current, double &previous)
{
   double buffer[];
   ArraySetAsSeries(buffer, true);
   if(CopyBuffer(handle, 0, 0, 3, buffer) < 3)
      return false;
   current = buffer[0];
   previous = buffer[1];
   return true;
}

//+------------------------------------------------------------------+
bool HasOpenPosition(const int direction)
{
   string symbol = SymbolForTrade();
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;
      if(!PositionSelectByTicket(ticket))
         continue;
      if(PositionGetString(POSITION_SYMBOL) != symbol)
         continue;
      if(PositionGetInteger(POSITION_MAGIC) != (long)InpMagic)
         continue;

      ENUM_POSITION_TYPE type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      if(direction == 1 && type == POSITION_TYPE_BUY)
         return true;
      if(direction == -1 && type == POSITION_TYPE_SELL)
         return true;
   }
   return false;
}

//+------------------------------------------------------------------+
bool ClosePositions(const int direction)
{
   bool success = true;
   string symbol = SymbolForTrade();

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;
      if(!PositionSelectByTicket(ticket))
         continue;
      if(PositionGetString(POSITION_SYMBOL) != symbol)
         continue;
      if(PositionGetInteger(POSITION_MAGIC) != (long)InpMagic)
         continue;

      ENUM_POSITION_TYPE type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      if(direction == 1 && type == POSITION_TYPE_BUY)
         success &= trade.PositionClose(ticket);
      if(direction == -1 && type == POSITION_TYPE_SELL)
         success &= trade.PositionClose(ticket);
   }
   return success;
}

//+------------------------------------------------------------------+
double NormalizeVolume(double volume)
{
   string symbol = SymbolForTrade();
   double minVolume = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN);
   double maxVolume = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MAX);
   double stepVolume = SymbolInfoDouble(symbol, SYMBOL_VOLUME_STEP);

   if(stepVolume <= 0.0)
      stepVolume = 0.01;
   if(volume < minVolume)
      volume = minVolume;
   if(volume > maxVolume)
      volume = maxVolume;

   volume = MathFloor(volume / stepVolume) * stepVolume;
   if(volume < minVolume)
      volume = minVolume;
   return NormalizeDouble(volume, (int)MathMax(0, MathCeil(-MathLog10(stepVolume))));
}

//+------------------------------------------------------------------+
double CalculateRiskVolume(double stopDistance)
{
   string symbol = SymbolForTrade();

   if(InpFixedLot > 0.0)
      return NormalizeVolume(InpFixedLot);

   double balance = AccountInfoDouble(ACCOUNT_BALANCE);
   double tickValue = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_VALUE);
   double tickSize = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);

   if(tickValue <= 0.0 || tickSize <= 0.0 || stopDistance <= 0.0)
      return 0.0;

   double riskMoney = balance * InpRiskPercent / 100.0;
   double volume = riskMoney / (stopDistance / tickSize * tickValue);
   return NormalizeVolume(volume);
}

//+------------------------------------------------------------------+
bool OpenTrade(const int direction)
{
   string symbol = SymbolForTrade();
   double atr = 0.0;
   if(!CopyIndicatorValue(atrHandle, atr) || atr <= 0.0)
      return false;

   double point = SymbolInfoDouble(symbol, SYMBOL_POINT);
   double stopDistance = atr * InpStopLossATR;
   double takeDistance = atr * InpTakeProfitATR;
   double volume = CalculateRiskVolume(stopDistance);

   if(volume < InpMinimumVolume)
      return false;

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints((ulong)InpDeviationPoints);
   trade.SetTypeFillingBySymbol(symbol);

   if(direction == 1)
   {
      double ask = SymbolInfoDouble(symbol, SYMBOL_ASK);
      double sl = (InpStopLossATR > 0.0) ? ask - stopDistance : 0.0;
      double tp = (InpTakeProfitATR > 0.0) ? ask + takeDistance : 0.0;
      return trade.Buy(volume, symbol, ask, sl, tp, "HFM_AutoTrend");
   }

   double bid = SymbolInfoDouble(symbol, SYMBOL_BID);
   double sl = (InpStopLossATR > 0.0) ? bid + stopDistance : 0.0;
   double tp = (InpTakeProfitATR > 0.0) ? bid - takeDistance : 0.0;
   return trade.Sell(volume, symbol, bid, sl, tp, "HFM_AutoTrend");
}

//+------------------------------------------------------------------+
int OnInit()
{
   if(InpFastPeriod <= 0 || InpSlowPeriod <= 0)
   {
      Print("Fast and slow periods must be greater than zero.");
      return(INIT_PARAMETERS_INCORRECT);
   }
   if(InpFastPeriod >= InpSlowPeriod)
   {
      Print("Fast period must be smaller than slow period.");
      return(INIT_PARAMETERS_INCORRECT);
   }
   if(InpRiskPercent <= 0.0 && InpFixedLot <= 0.0)
   {
      Print("Set a positive risk percent or fixed lot.");
      return(INIT_PARAMETERS_INCORRECT);
   }

   ENUM_TIMEFRAMES timeframe = (InpTimeframe == PERIOD_CURRENT) ? (ENUM_TIMEFRAMES)Period() : InpTimeframe;
   fastHandle = iMA(SymbolForTrade(), timeframe, InpFastPeriod, 0, InpFastMethod, InpAppliedPrice);
   slowHandle = iMA(SymbolForTrade(), timeframe, InpSlowPeriod, 0, InpSlowMethod, InpAppliedPrice);
   atrHandle = iATR(SymbolForTrade(), timeframe, InpATRPeriod);

   if(fastHandle == INVALID_HANDLE || slowHandle == INVALID_HANDLE || atrHandle == INVALID_HANDLE)
   {
      Print("Indicator initialization failed. Error=", GetLastError());
      return(INIT_FAILED);
   }

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints((ulong)InpDeviationPoints);
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   IndicatorRelease(fastHandle);
   IndicatorRelease(slowHandle);
   IndicatorRelease(atrHandle);
}

//+------------------------------------------------------------------+
void OnTick()
{
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED))
      return;
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED))
      return;
   if(!IsTradingTime())
      return;
   if(!SpreadIsAllowed())
      return;

   double fastNow, fastPrevious, slowNow, slowPrevious;
   if(!CopyIndicatorValues(fastHandle, fastNow, fastPrevious))
      return;
   if(!CopyIndicatorValues(slowHandle, slowNow, slowPrevious))
      return;

   bool bullishCross = fastPrevious <= slowPrevious && fastNow > slowNow;
   bool bearishCross = fastPrevious >= slowPrevious && fastNow < slowNow;

   if(bullishCross)
   {
      if(InpCloseOnOppositeSignal)
         ClosePositions(-1);

      if(InpAllowBuy && (!InpAllowNewTradeInOpenPosition || !HasOpenPosition(1)) && !HasOpenPosition(1))
         OpenTrade(1);
   }
   else if(bearishCross)
   {
      if(InpCloseOnOppositeSignal)
         ClosePositions(1);

      if(InpAllowSell && (!InpAllowNewTradeInOpenPosition || !HasOpenPosition(-1)) && !HasOpenPosition(-1))
         OpenTrade(-1);
   }
}
//+------------------------------------------------------------------+
