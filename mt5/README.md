# HFM Auto Trend MT5 Expert Advisor

This Expert Advisor trades moving-average crossover signals on the HFM MT5 terminal. HFM is a broker integration through the standard MT5 terminal; no HFM API credentials are required.

## Installation

1. Open MT5 and select **Tools > Options > Expert Advisors**.
2. Allow automated trading and enable the required Expert Advisor permissions.
3. In MetaEditor, open `HFM_AutoTrend_EA.mq5`.
4. Compile the EA.
5. Copy or open the compiled EA through the MT5 **Navigator > Expert Advisors** panel.
6. Attach it to a chart.
7. In **Properties > Common**, enable **Allow algorithmic trading**.
8. Test in Strategy Tester before using a live HFM account.

## Default behavior

- Fast EMA: 20 periods
- Slow EMA: 50 periods
- ATR period: 14
- Stop loss: 1.5 ATR
- Take profit: 3.0 ATR
- Risk: 1% of account balance
- Trades the chart symbol and timeframe

Set `InpTimeframe` to `PERIOD_CURRENT` to use the chart timeframe, or choose an MT5 timeframe explicitly.

## Inputs

- `InpRiskPercent`: percentage of account balance risked per trade
- `InpFixedLot`: fixed volume override; `0.0` uses risk-based sizing
- `InpStopLossATR`: stop-loss distance in ATR multiples
- `InpTakeProfitATR`: take-profit distance in ATR multiples
- `InpMaximumSpreadPoints`: refuses entries above this spread
- `InpAllowBuy` / `InpAllowSell`: enables trade directions
- `InpCloseOnOppositeSignal`: closes the opposite-direction position
- `InpUseTradingHours`: limits entries to configured local terminal hours
- `InpMagic`: identifies positions opened by this EA

## Safety

Always backtest, run on an MT5 demo account, and verify HFM contract specifications for margin, volume limits, spread, swap, and session restrictions.
