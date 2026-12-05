# Credits for Windows (`xcr-tui-windows`)

Windows package for the Credits text apps. One installer, two programs:

- `credits-wallet.exe` is the wallet: create, restore, address, balance, send.
- `credits-node.exe` is the node.

Both binaries are thin. Shared behaviour is the `xcr-tui` crate beside this repo (`../xcr-tui`), which needs the `xcr-core` checkout at `../xcr-core`. That crate detaches the node (no console window, its own process group, and a breakaway from the job when Windows allows it) so the node keeps running after the window closes.

## Install

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1
```

The installer builds `credits-wallet` and `credits-node` in release mode, unless you pass `-SkipBuild`, and copies `credits-wallet.exe` and `credits-node.exe` into `%LOCALAPPDATA%\Credits\bin`. Pass `-Prefix` to choose another directory. It adds that directory to the user PATH and sets `CREDITS_HOME` to `%LOCALAPPDATA%\Credits` when `CREDITS_HOME` is not already set, so the wallet and the node share one home. No administrator rights are required.

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1 -StartNode
```

`-StartNode` runs `credits-node start` after the copy. That command returns after spawning the node.

Closing the credits-node window leaves the node running so the computer keeps getting paid. `credits-node stop` ends it. The node pays its own wallet until you choose Pay this wallet in `credits-wallet`, then stop the node and start it again.

## Uninstall

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1 -Uninstall
```

Uninstall runs `credits-node stop` when the installed `credits-node.exe` is still there, removes `credits-wallet.exe` and `credits-node.exe` from the install directory, and removes that directory from the user PATH. It does not delete the wallet or the node data directory.

This checkout is built on your machine. There is no signed installer and no published binary.
