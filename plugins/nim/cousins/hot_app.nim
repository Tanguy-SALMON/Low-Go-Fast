import std/hotcodereloading
import hot_logic # the module that is replaced; cousins.sh writes it
echo step(); echo step(); stdout.flushFile
discard stdin.readLine
performCodeReload()
let got = step()
echo if got == "v2 call 3": "ok running program now says '" & got & "'" else: "wrong: " & got
