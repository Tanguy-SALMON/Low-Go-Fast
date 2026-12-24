## The results file and the summary line (SPEC section 8).

import candles, fnv, grid, numfmt, simulation

const Header = "sid,symbol,fast,slow,slope_len,slope_min_c,brk,rsi_n,rsi_hi," &
  "kstop_t,ktgt_t,hold,trades,wins,net_bps,net_bits,hash\n"

func addRow(text: var string; symbol: string; setting: Setting;
    unit: UnitResult) =
  ## Appends the line of one unit.
  text.addInt setting.sid
  text.add ','
  text.add symbol
  for value in [setting.fast, setting.slow, setting.slopeLen,
      setting.slopeMinC, setting.brk, setting.rsiN, setting.rsiHi,
      setting.kstopT, setting.ktgtT, setting.hold, unit.trades, unit.wins]:
    text.add ','
    text.addInt value
  text.add ','
  text.add formatFixed6(unit.net)
  text.add ','
  text.add bitsHex(unit.net)
  text.add ','
  text.add hex16(unit.hash)
  text.add '\n'

func formatResults*(series: seq[Series]; settings: seq[Setting];
    units: seq[UnitResult]): string =
  ## The whole results file: the header, then one line per unit in unit order.
  result = Header
  for i, unit in units:
    result.addRow(series[i mod series.len].symbol,
      settings[i div series.len], unit)

func summaryLine*(units: seq[UnitResult]): string =
  ## Totals over the units, in unit order: the line compared between runs.
  var total = UnitResult(hash: FnvOffset)
  for unit in units:
    total.trades += unit.trades
    total.wins += unit.wins
    total.net = total.net + unit.net
    total.hash.addUint64(unit.hash)
  "trades=" & $total.trades & " wins=" & $total.wins & " net_bps=" &
    formatFixed6(total.net) & " net_bits=" & bitsHex(total.net) & " hash=" &
    hex16(total.hash)
