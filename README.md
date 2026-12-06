# Credits for Windows (`xcr-tui-windows`)

Windows package for the Credits text apps. One installer, two programs:

- `xcr-tui-wallet.exe` is the wallet: interactive menu (sealed with an 8+ character passphrase), plus `address` and `balance`.
- `xcr-tui-node.exe` is the node: interactive menu, plus `start`, `stop`, `status`, and `run`.

Both binaries are thin. Shared behaviour is the `xcr-tui` crate beside this repo (`../xcr-tui`), which pins `xcr-org/xcr-immutable` and `xcr-org/xcr-core` in its `Cargo.toml` (or uses sibling `../xcr-immutable` and `../xcr-core` checkouts when patched locally). That crate detaches the node (no console window, its own process group, and a breakaway from the job when Windows allows it) so the node keeps running after the window closes.

## Install

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1
```

The installer builds `xcr-tui-wallet` and `xcr-tui-node` in release mode, unless you pass `-SkipBuild`, and copies `xcr-tui-wallet.exe` and `xcr-tui-node.exe` into `%LOCALAPPDATA%\Credits\bin`. Pass `-Prefix` to choose another directory. It adds that directory to the user PATH and sets `CREDITS_HOME` to `%LOCALAPPDATA%\Credits` when `CREDITS_HOME` is not already set, so the wallet and the node share one home. No administrator rights are required.

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1 -StartNode
```

`-StartNode` runs `xcr-tui-node start` after the copy. That command returns after spawning the node.

Closing the xcr-tui-node window leaves the node running so the computer keeps getting paid. `xcr-tui-node stop` ends it. The node pays its own wallet until you choose Pay this wallet in `xcr-tui-wallet`, then stop the node and start it again.

## Uninstall

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1 -Uninstall
```

Uninstall runs `xcr-tui-node stop` when the installed `xcr-tui-node.exe` is still there, removes `xcr-tui-wallet.exe` and `xcr-tui-node.exe` from the install directory, and removes that directory from the user PATH. It does not delete the wallet or the node data directory.

This checkout is built on your machine. There is no signed installer and no published binary.
