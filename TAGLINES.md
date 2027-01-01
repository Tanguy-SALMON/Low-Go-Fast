# Taglines : pourquoi ce langage pour le vibe coding

Trois formules par langage (A, B, C), en anglais comme le site. Chacune s'appuie sur un chiffre mesuré dans ce projet ou un fait vérifiable ; aucune statistique extérieure.
La source de chaque chiffre est indiquée sous les formules. La page de chaque langage affiche l'option A.

**Pour changer de choix :** dans `language.html`, objet `TAGLINE`, remplacez `use: 'A'` par `'B'` ou `'C'` pour le langage voulu (ou réécrivez le texte).

**Limites :** les métriques d'agent viennent d'un seul agent et d'un seul passage par langage ; les six langages ajoutés le 30 décembre ont été écrits par claude-opus-5-5, les autres par claude-opus-5-6. Odin et Kujo n'ont pas de métriques d'agent. Les temps viennent de sessions séparées, chacune avec un contrôle C.

## Blood

- **A.** A strict checker: 12+ errors stopped at compile time, then the output was right at once.
- **B.** Within 1.22x of the fastest here, with safety checks on.
- **C.** When the agent wants vectors, it can write them: the std.simd redo ran in 1.19 s (not ranked).

Sources : REPORT.md (Blood : 12+ erreurs, 1re sortie identique au même essai que le 1er build propre, essai 8) ; RESULTS.md (4,46 s ; refonte std.simd 1,19 s, non classée).

## C

- **A.** The reference everyone is measured against: 3.62 s, a 53 KB binary and zero compiler errors from its agent.
- **B.** Done in 7.1 minutes, the quickest agent of the first run.
- **C.** Most lines of the first run (1,391) and no bounds checks: fast, if the tests are good.

Sources : RESULTS.md (3,79 s, 37 KB, 1 391 lignes) ; REPORT.md (0 erreur, 7,1 min) ; RESULTS-DETAILS.md (pas de contrôle de bornes).

## Elixir

- **A.** Zero failed attempts: its agent built, tested and matched the output without a single error.
- **B.** Right output on the 2nd try, with 1 warning and no compiler error.
- **C.** Not for raw number crunching (about 18x C), but 8 VM processes cut 66.7 s to 16.6 s.

Sources : REPORT.md, section des six langages (0 tentative échouée, 1 avertissement, sortie juste à l'essai 2) ; RESULTS.md (66,7 s et 16,6 s ; 66,7 / 3,84 = 17,4).

## Gleam

- **A.** Its type checker flagged 4 mistakes, and no run ever produced a wrong result.
- **B.** One build, nothing to tune: gleam export erlang-shipment and ship.
- **C.** Slow on tight float loops here (86.9 s): pick it for the Erlang VM, not for raw arithmetic.

Sources : REPORT.md (4 erreurs de compilation, 0 sortie fausse ; un plantage après écriture du fichier juste) ; RESULTS-DETAILS.md (pas de niveaux d'optimisation) ; RESULTS.md (86,9 s).

## Go

- **A.** Fewest output tokens of the first run (26,748) and zero compiler errors.
- **B.** A clean build in 1.47 s keeps every agent loop short.
- **C.** Right output on the 2nd try; about 2x slower than C on this test.

Sources : REPORT.md (26 748 jetons, le moins du premier passage ; 0 erreur ; sortie juste à l'essai 2) ; RESULTS.md (build 1,47 s ; 7,93 / 3,79 = 2,1).

## Grace

- **A.** A clean build in 0.03 s on the build Mac, and an 84 KB binary.
- **B.** 10.49 s on 1 thread, about 2.9x the C control of its session, with bounds checks on.
- **C.** A very new language: its agent had only the docs and got the right output on the 4th try.

Sources : RESULTS.md (build 0,03 s, 84 KB, 10,49 s, C 3,57 s) ; REPORT.md (essai 4).

## Kujo

- **A.** No build step at all: the agent writes, then runs. The price: about 940x the time of C.
- **B.** The whole backtest in 691 lines, fewer than C, Go or Rust.
- **C.** A bytecode VM, about 940x C here: keep it away from heavy loops.

Sources : RESULTS.md et index.html (3 399 s, 691 lignes, machine virtuelle à bytecode sans build) ; 3 399 / 3,79 = 897.

## Lisp

- **A.** Fast even without optimisation: 6.48 s, the best unoptimised build by far.
- **B.** Within 1.35x of the fastest, with bounds checks on.
- **C.** Its 3 compiler errors were all in the build script, none in the Lisp program.

Sources : RESULTS.md (sans optimisation 6,48 s, la meilleure ; 4,54 / 3,53 = 1,28) ; REPORT.md (3 erreurs, toutes dans le script de build).

## MoonBit

- **A.** Native speed from a young language: 4.09 s, about 1.13x the time of C.
- **B.** A strict, talkative compiler (26 errors, 51 warnings), and no run ever gave a wrong result.
- **C.** Single-threaded at heart: its library has no threads, so its agent wrote them in C.

Sources : RESULTS.md (4,09 s ; contrôle C 3,84 s ; 4,09 / 3,84 = 1,07 ; threads en C) ; REPORT.md (26 erreurs, 51 avertissements, 0 sortie fausse).

## Nim

- **A.** 742 lines, the shortest program of the first run, at 4.42 s with bounds checks on.
- **B.** One mistake, reported 3 times, then the right output on the 4th try.
- **C.** Builds in 0.96 s and runs at 1.22x C with bounds checks on.

Sources : RESULTS.md (742 lignes, le plus court des dix du premier passage ; build 0,72 s ; 6,23 / 3,79 = 1,6 ; contrôle de bornes actif) ; REPORT.md (une erreur vue 3 fois, sortie juste à l'essai 4).

## Objective-C

- **A.** Fastest of 20 here (3.37 s), with a 77 KB binary and the right output on the 2nd try.
- **B.** Its agent chose warnings as errors: 18+ errors, all in test code, none in the program.
- **C.** Right output on the 2nd try, in 9.4 minutes.

Sources : RESULTS.md (3,65 s, 77 KB) ; REPORT.md (18+ erreurs, toutes dans les tests, avertissements traités en erreurs ; essai 2 ; 9,4 min).

## OCaml

- **A.** 545 lines, the second shortest of 20, and the right output on the 3rd try.
- **B.** Done in 6.4 minutes; its 2 build errors were one dune setting, seen twice.
- **C.** Native code built in 0.54 s, about 2.8x C here without flambda.

Sources : RESULTS.md (545 lignes, après Python 482 ; build 0,54 s ; 10,00 / 3,84 = 2,6) ; REPORT.md (2 erreurs dune, 6,4 min, sortie juste à l'essai 3).

## Odin

- **A.** 3.53 s, second of 20 and within 5% of the fastest, in only 598 lines of code.
- **B.** 598 lines, the third shortest of 20.
- **C.** Remember one flag: -o:speed, or the default build is 9x slower.

Sources : RESULTS.md (3,53 s, 1er ; les quatre premiers à 3 % près ; 598 lignes ; -o:minimal 9 fois plus lent).

## Python

- **A.** The shortest program of 20 (482 lines) and the fewest output tokens of any agent (16,988).
- **B.** Right output on the first try, with no compiler error and no test failure.
- **C.** Prototype here, then port: about 51x C, and 8 threads do not help under the GIL.

Sources : RESULTS.md (482 lignes, le plus court ; 185,9 / 3,84 = 48 ; 8 threads aussi lents qu'1) ; REPORT.md (16 988 jetons, le moins de tous les agents mesurés ; sortie juste à l'essai 1 ; 0 erreur). Odin et Kujo n'ont pas de métriques d'agent.

## Rust

- **A.** Five tool calls, the fewest of any agent, zero compiler errors, and 3.54 s in release.
- **B.** 3.54 s in release, 39 s in a debug build: always build release.
- **C.** Bounds checks on, and still within 1.06x of the fastest.

Sources : REPORT.md (5 appels d'outils, le moins de tous ; 0 erreur) ; RESULTS.md (4,01 s, 3,48 s en opt-level 3 ; 4,01 / 3,53 = 1,14).

## Sweat

- **A.** Its agent finished in 6.6 minutes, with a single compiler error on the way.
- **B.** 24.7 s with the official compiler; a patched, unofficial one already does 7.36 s.
- **C.** Right output on the 3rd try, with 21 attempts in all.

Sources : index.html et REPORT.md (6,6 min, 1 erreur, essai 3, 21 tentatives) ; RESULTS.md (24,71 s ; compilateur patché non officiel 7,36 s).

## Swift

- **A.** Fourth of 20 (3.59 s) with its safety checks on, in only 799 lines.
- **B.** Zero compiler errors and the right output on the 2nd try.
- **C.** Always build release: the debug build took 539 s, 150x slower.

Sources : RESULTS.md (3,59 s, 2e ; 799 lignes ; debug 539 s, 150 fois) ; REPORT.md (0 erreur, essai 2).

## TypeScript

- **A.** The quickest agent run measured: done in 4.0 minutes, in 3 tries, with zero errors.
- **B.** Compiles in 0.15 s: the agent never waits for the build.
- **C.** About 2.9x C on Node.js, and worker threads give 5x on 8 threads.

Sources : REPORT.md (4,0 min, le plus court de tous les agents mesurés ; 3 essais ; 0 erreur) ; RESULTS.md (build 0,15 s, le plus court des 16 builds mesurés ; 10,55 / 3,84 = 2,7 ; 10,55 / 2,06 = 5,1).

## V

- **A.** C-like speed (4.69 s on V master) in 901 lines, with zero compiler errors from its agent.
- **B.** Build from master with -prod: release 0.5.3 is 3.7x slower on this test.
- **C.** Quick to write, but 6 compiler bugs turned up along the way.

Sources : RESULTS.md (4,69 s sur master, 901 lignes ; 0.5.3 -prod 17,40 s = 3,7 fois) ; REPORT.md (0 erreur) ; V-ISSUES.md (6 bugs).

## Zig

- **A.** 3.65 s, within 8% of the fastest, with all of its safety checks kept on.
- **B.** Its overflow check caught a real bug: the run stopped instead of writing a wrong number.
- **C.** Plan for builds: 40.6 s from an empty cache.

Sources : RESULTS.md (3,65 s, ex aequo ; build 40,6 s) ; REPORT.md (panique « integer overflow » pendant l'écriture : le fichier est resté incomplet, aucun nombre faux écrit).
