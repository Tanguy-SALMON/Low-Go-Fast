package backtest

import (
	"sync"
	"sync/atomic"

	"langbench/internal/market"
)

// Run simulates every setting on every symbol and returns one result per unit:
// unit i is settings[i/len(series)] on series[i%len(series)]. With one thread the
// units run in order on the calling goroutine; otherwise that many workers take
// them from a shared counter. The results do not depend on threads.
func Run(series []*market.Series, settings []Setting, threads int) []Result {
	results := make([]Result, len(series)*len(settings))
	bars := 0
	for _, s := range series {
		bars = max(bars, s.Len())
	}
	runUnit := func(w *workspace, i int) {
		results[i] = w.runUnit(series[i%len(series)], &settings[i/len(series)])
	}

	if threads == 1 {
		w := newWorkspace(bars)
		for i := range results {
			runUnit(w, i)
		}
		return results
	}

	var (
		next atomic.Int64
		wg   sync.WaitGroup
	)
	for range threads {
		wg.Add(1)
		go func() {
			defer wg.Done()
			w := newWorkspace(bars)
			for {
				i := int(next.Add(1)) - 1
				if i >= len(results) {
					return
				}
				runUnit(w, i)
			}
		}()
	}
	wg.Wait()
	return results
}

// Total sums the results in unit order; its hash covers every unit hash.
func Total(results []Result) Result {
	total := Result{Hash: fnvOffset}
	for i := range results {
		r := &results[i]
		total.Trades += r.Trades
		total.Wins += r.Wins
		total.NetBps += r.NetBps
		total.Hash = total.Hash.addUint64(uint64(r.Hash))
	}
	return total
}
