# zint

Part of zint's backend library, unchanged: <https://github.com/zint/zint>
(`backend/`, commit f54fa2c9ff9d45e16ecfbdbeacfb00a551737749). BSD 3-clause
License, as each file's header says; `LICENSE` is zint's note on it.

Only the encoders RDLKit draws, and what they need: Code 39 (`code.c`),
ITF-14 (`2of5inter.c`, `2of5inter_based.c`), Data Matrix (`dmatrix.c`), Aztec
(`aztec.c`) and PDF417 (`pdf417.c`), with `common.c` and `reedsol.c`.
`RDLBarcodePattern.m` compiles them, by including the `.c` files, and supplies
the one function of `gs1.c` the ITF-14 calls.
