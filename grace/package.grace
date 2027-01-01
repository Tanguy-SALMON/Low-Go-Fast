Package {
    name: "backtest"
    version: "1.0.0"
    entry: "src/main.grace"
    caps: [.Stdio, .FsRead, .FsWrite, .Clock]
    ffi: .Deny
    deps: {
        "std": Dep { source: .Std, caps: [] }
    }
}
