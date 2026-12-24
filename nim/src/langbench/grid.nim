## The grid of settings (SPEC section 6).

type
  Setting* = object
    ## One combination of parameters, as the integers written in the results.
    sid*: int       ## Position in generation order.
    fast*: int      ## Fast EMA period.
    slow*: int      ## Slow EMA period.
    slopeLen*: int  ## Regression window, bars.
    slopeMinC*: int ## Minimum slope, hundredths of a bps per bar.
    brk*: int       ## Breakout lookback, bars.
    rsiN*: int      ## RSI period.
    rsiHi*: int     ## RSI ceiling for longs; shorts use 100 - rsiHi.
    kstopT*: int    ## Stop distance, tenths of ATR.
    ktgtT*: int     ## Target distance, tenths of ATR.
    hold*: int      ## Time exit, bars held.

func buildGrid*(): seq[Setting] =
  ## Every setting; the first field varies slowest, the last one fastest.
  for fast in [5, 10, 20]:
    for slow in [50, 100, 200]:
      for slopeLen in [20, 40]:
        for slopeMinC in [10, 40]:
          for brk in [20, 40]:
            for rsiN in [9, 14]:
              for rsiHi in [70, 80]:
                for kstopT in [15, 25]:
                  for ktgtT in [20, 40]:
                    for hold in [60, 240]:
                      result.add Setting(sid: result.len, fast: fast,
                        slow: slow, slopeLen: slopeLen, slopeMinC: slopeMinC,
                        brk: brk, rsiN: rsiN, rsiHi: rsiHi, kstopT: kstopT,
                        ktgtT: ktgtT, hold: hold)

func everyNth*(settings: seq[Setting]; step: Positive): seq[Setting] =
  ## The settings whose `sid` is a multiple of `step`, in the same order.
  for setting in settings:
    if setting.sid mod step == 0:
      result.add setting
