-- IQ Option Lua: High Probability Momentum + EMA + RSI + Volume Strategy
-- Author: Copilot, fixed for IQ Option Lua Trading

-- =====================
-- Parameters
-- =====================
local emaPeriod1m = 20
local emaPeriod5m = 20
local rsiPeriod   = 14
local momPeriod   = 10
local momFilter   = 0.5
local volPeriod   = 20
local lotSize     = 1
local signalColorBuy  = "green"
local signalColorSell = "red"
local alertSound      = true
local noTradeRsiZone  = {45, 55} -- RSI zone to avoid sideway trades

-- =====================
-- Data storage
-- =====================
local candles_1m = {}
local candles_5m = {}

-- =====================
-- Indicator Functions
-- =====================
local function sma(arr, period)
    if #arr < period then return nil end
    local sum = 0
    for i = #arr - period + 1, #arr do
        sum = sum + arr[i]
    end
    return sum / period
end

local function ema(arr, period)
    if #arr < period then return nil end
    local k = 2 / (period + 1)
    local ema_prev = sma(arr, period)
    for i = #arr - period + 1, #arr do
        if i == #arr - period + 1 then
            ema_prev = sma(arr, period)
        else
            ema_prev = arr[i] * k + ema_prev * (1 - k)
        end
    end
    return ema_prev
end

local function rsi(arr, period)
    if #arr < period + 1 then return nil end
    local gains, losses = 0, 0
    for i = #arr - period + 2, #arr do
        local diff = arr[i] - arr[i - 1]
        if diff > 0 then
            gains = gains + diff
        else
            losses = losses - diff
        end
    end
    local avg_gain = gains / period
    local avg_loss = losses / period
    if avg_loss == 0 then return 100 end
    local rs = avg_gain / avg_loss
    return 100 - (100 / (1 + rs))
end

-- =====================
-- Handlers
-- =====================
function OnNewCandle(asset, tf, candle)
    if tf == "1m" then
        table.insert(candles_1m, candle)
        if #candles_1m > math.max(emaPeriod1m, rsiPeriod, momPeriod, volPeriod) + 2 then
            table.remove(candles_1m, 1)
        end
    elseif tf == "5m" then
        table.insert(candles_5m, candle)
        if #candles_5m > emaPeriod5m + 2 then
            table.remove(candles_5m, 1)
        end
    end

    if tf ~= "1m" or #candles_1m < math.max(emaPeriod1m, rsiPeriod, momPeriod, volPeriod) then return end
    if #candles_5m < emaPeriod5m then return end

    -- Prepare close and volume arrays
    local closes_1m = {}
    local volumes_1m = {}
    for i, c in ipairs(candles_1m) do
        table.insert(closes_1m, c.close)
        table.insert(volumes_1m, c.volume)
    end
    local closes_5m = {}
    for i, c in ipairs(candles_5m) do
        table.insert(closes_5m, c.close)
    end

    local close = candles_1m[#candles_1m].close
    local volume = candles_1m[#candles_1m].volume

    -- Indicators
    local ema1m = ema(closes_1m, emaPeriod1m)
    local ema5m = ema(closes_5m, emaPeriod5m)
    local rsi_val = rsi(closes_1m, rsiPeriod)
    local mom = nil
    if #closes_1m > momPeriod then
        mom = ((close - closes_1m[#closes_1m - momPeriod]) / closes_1m[#closes_1m - momPeriod]) * 100
    end
    local volSMA = sma(volumes_1m, volPeriod)

    if not (ema1m and ema5m and rsi_val and mom and volSMA) then return end

    -- Filters
    local strongVol     = volume > volSMA
    local trendUp       = close > ema1m and close > ema5m
    local trendDown     = close < ema1m and close < ema5m
    local strongMomUp   = mom > momFilter
    local strongMomDown = mom < -momFilter
    local noTradeZone   = rsi_val >= noTradeRsiZone[1] and rsi_val <= noTradeRsiZone[2]

    -- =====================
    -- Buy Condition
    -- =====================
    if trendUp and strongMomUp and rsi_val > 55 and strongVol and not noTradeZone then
        buy(asset, lotSize)
        log("BUY executed @ " .. tostring(close))
        alert("BUY Signal! Momentum + EMA + RSI Confirmed", alertSound)
        mark(candle.timestamp, close, signalColorBuy)
    end

    -- =====================
    -- Sell Condition
    -- =====================
    if trendDown and strongMomDown and rsi_val < 45 and strongVol and not noTradeZone then
        sell(asset, lotSize)
        log("SELL executed @ " .. tostring(close))
        alert("SELL Signal! Momentum + EMA + RSI Confirmed", alertSound)
        mark(candle.timestamp, close, signalColorSell)
    end
end

function OnInit()
    log("Loaded High Probability Momentum Strategy")
    subscribe("1m")
    subscribe("5m")
end