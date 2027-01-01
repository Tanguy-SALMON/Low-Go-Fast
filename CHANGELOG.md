# Changelog

The version is written once, in `fx.js` (`SITE_VERSION`), and tagged in git.

## 1.42.0 (3 January 2027)

- Full ranking: a "Build variants" table: C with Apple clang, LLVM, GCC and TinyCC, and other modes of Odin, Swift, Zig, Nim, V and Grace.
- `grace-tuned/`: a faster Grace program (10.49 s to 1.48 s on 1 thread, with explicit SIMD).

## 1.41.0 (2 January 2027)

- First chart: "Tallest column is best · smallest column is worst"; the home header no longer says "lower is faster".

## 1.40.0 (2 January 2027)

- Tokens × time: the formula is written on the chart, and hovering a column shows the sum with that language's numbers.

## 1.39.0 (2 January 2027)

- Tokens × time: the orange dotted line now sits at the score of C, the reference.

## 1.38.0 (2 January 2027)

- Tokens × time is now a score out of 100, higher is better.
- Footer: equal space between the columns.

## 1.37.0 (2 January 2027)

- Footer: the columns are grouped in one compact, centred block.

## 1.36.0 (2 January 2027)

- Test page: the text blocks and the language table are back under the ten steps, with language icons; the V row has its name again.

## 1.35.0 (2 January 2027)

- The test page is now one line of why and ten short steps; the detail stays in SPEC.md and on the language pages.

## 1.34.0 (2 January 2027)

- New name: gogogo.io (the address does not change).
- First chart of the home page: output tokens × compute time, with why and its limit.
- The test page and README now ask which language spends the fewest tokens for the fastest program.

## 1.33.0 (1 January 2027)

- Grace 0.5.6 added as the 20th language (grace/): 10.49 s on 1 thread, 1.75 s on 8, on the Apple M1; agent figures from one claude-opus-5-6 run.
- Not tested for Grace: plugins and reload.

## 1.32.0 (1 January 2027)

- "C · FTLC": the C backtest built with the FTLC compiler, shown and not ranked (ftlc/).
- The compiler of the C reference (Apple clang 21.0.0, -O3) is written on the charts.

## 1.31.0 (1 January 2027)

- "Rust · tuned" is back beside Rust and Rust · brr; "Go · PGO" added, both shown and not ranked.
- notes/variants.md: which build variants each language could show.

## 1.30.0 (1 January 2027)

- Rust · brr (rustc-brr with Cranelift) measured on the Apple M1, shown and not ranked. rust-brr/: build on macOS, scripts, raw figures, and its announced speed-ups checked.

## 1.29.0 (31 December 2026)

- notes/kujo-issues.md: Kujo problems reproduced with scripts, including wrong values with --jit.
- Phone width: compiler line, language names and model names are no longer cut.
- Plugins page and notes: why Swift, Zig and OCaml load in about 70 ms; why the mypyc build is slower.

## 1.28.0 (31 December 2026)

- Every chart now says what wins (fewer tokens, less time, less memory...).
- First chart of the home page: the brushed metal effect on the columns is removed.

## 1.27.0 (30 December 2026)

- Python: six faster variants (python-fast/: mypyc, Cython, free-threaded, processes) measured on the Apple M1, not ranked.

## 1.26.0 (30 December 2026)

- New page: Tips & tricks (optimisation and plugins), also as tips.md for an LLM.
- Audit of the pages: stale ratios, one command and one data note corrected.

## 1.25.0 (30 December 2026)

- Kujo: a second version with --jit, reviewed and not ranked: 103.6 s on 1 thread against 3399 s.
- notes/: what was learned on optimisation, plugins and the bench machines.

## 1.24.0 (30 December 2026)

- Plugins page: load and call times of the 19 languages, measured on the Apple M1.

## 1.23.1 (30 December 2026)

- Size, memory and build time measured for the production builds that changed (C, Objective-C, Rust, Blood, Nim, Lisp) and for V's current -prod build.

## 1.23.0 (30 December 2026)

- skills/: one page per language for an LLM (build commands, usual mistakes, speed, traps, checks), linked from each language page and llms.txt.

## 1.22.1 (30 December 2026)

- Language pages: every one-sentence description now takes two balanced lines.

## 1.22.0 (30 December 2026)

- Charts: a click keeps a language's coloured border in every chart; click it again (or Escape) to remove it. On the columns, the second click opens the language page.

## 1.21.1 (30 December 2026)

- Compiler line: says plainly that Clang is the C compiler Apple ships with Xcode.

## 1.21.0 (30 December 2026)

- Language pages: each names its compiler; hover the line for the build settings, the debug build and the other compilers that exist (C: Apple Clang measured, not GCC, TCC or MSVC).

## 1.20.3 (30 December 2026)

- Plugins, Go: a plugin removed and put back now works; the host reuses the build it already opened.
- Plugins, Elixir: a file overwritten in place is now seen; the host compares its content.

## 1.20.2 (30 December 2026)

- Top bar: a finer, softer grain.

## 1.20.1 (30 December 2026)

- No language is singled out: V is no longer highlighted in the charts and tables.

## 1.20.0 (30 December 2026)

- Speed: every language has a production build (strongest optimisation, safety checks kept) and a debug build. C, Objective-C, Rust, Nim, Blood and Lisp were measured again at their strongest level; Objective-C is now first.
- Plugins: all 19 languages tested.

## 1.19.0 (30 December 2026)

- First chart: frozen brushed-metal columns.

## 1.18.0 (30 December 2026)

- Top bar: much stronger frosted glass and grain, more see-through.

## 1.17.0 (30 December 2026)

- The top bar hides while you scroll down and comes back after a real scroll up.

## 1.16.0 (30 December 2026)

- One dither for the whole page: the first block colours the same dots with the language's colour and more contrast.

## 1.15.1 (30 December 2026)

- Language page: the row of languages lines up with the logo and the first block.

## 1.15.0 (30 December 2026)

- Chart blocks: frosted glass with grain, slightly transparent.

## 1.14.0 (30 December 2026)

- Top bar: frosted glass with grain, a little more transparent.

## 1.13.0 (30 December 2026)

- Language page: the first block says who compiles the language (own compiler, C compiler, LLVM, virtual machine or interpreter).

## 1.12.1 (30 December 2026)

- kujo-v2/: a faster Kujo backtest, work in progress: not verified, not timed, not in the ranking.

## 1.12.0 (30 December 2026)

- New page, Plugins: which language can load, reload and remove plugins while the application runs, feature by feature; the same list on each language page.
- "Clean build" is explained in plain words.
- V, Swift, Lisp and Blood: plugin test not finished yet.

## 1.11.4 (30 December 2026)

- The logo and the site name lead home; on a language page the browser's Back button returns to the previous language.

## 1.11.3 (30 December 2026)

- Language page: a click on a bar selects that language; comparing stays in the "compare with" menu.

## 1.11.2 (30 December 2026)

- Home banner: dark dither from grey to dark red, so the white text reads.

## 1.11.1 (30 December 2026)

- Softer hover: the other bars barely fade, no outline or dots on the hovered column, the card stays.

## 1.11.0 (30 December 2026)

- No theme button: dither only, day or night follows the system.

## 1.10.0 (30 December 2026)

- Hover is visible: the bar takes the language colour, and a full card shows every figure, also on the header icons.

## 1.9.0 (30 December 2026)

- Language search: square corners, pixel magnifier, white at night.

## 1.8.0 (30 December 2026)

- Logo with square corners and a visible dithered background; social image redrawn the same way.

## 1.7.0 (30 December 2026)

- The home banner is a true ordered dither in its three colours.
- Style and script links carry the version, so a new release shows at once.

## 1.6.0 (30 December 2026)

- The dither style is the only style; the classic one is gone.
- New logo and favicon in dithered pixels.

## 1.5.0 (30 December 2026)

- Charts react to the pointer: the language stands out across charts, a card follows the pointer, and on a language page a click on a bar compares.

## 1.4.0 (30 December 2026)

- The whole site works from the keyboard, with contextual help at the bottom right (`?` hides it).

## 1.3.0 (30 December 2026)

- Language banners: an ordered dither in the colour of the language replaces the grain.

## 1.2.0 (30 December 2026)

- No rounded corners anywhere.
- Language icons redrawn as pixels (`tools/pixel-icons.js`).

## 1.1.0 (30 December 2026)

- Departure Mono (MIT), self-hosted, on every page.

## 1.0.0 (30 December 2026)

First versioned release.

- One backtest in 19 languages, timed on an Apple M1, with agent effort for 17 of them.
- Pages: agents, full ranking, one page per language, the test, how to reproduce it.
- Two themes (classic, dither), day and night.
- Data for scripts and agents: static JSON API, llms.txt, sitemap.
