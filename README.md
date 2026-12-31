<div align="center">
  <img src="./assets/Logo.jpg" alt="SparkFish Logo" width="160" style="border-radius: 20%;">
  <h1>SparkFish 4.1 Beta</h1>
  <p><img src="./assets/china-flag.svg" alt="Made in China" width="42"></p>
  <p>A strong C++20 UCI chess engine</p>
  <p>Supported: Android / Windows / macOS / Linux</p>
  <div align="center">

SparkFish is a C++20 chess engine built from scratch, using Alpha-Beta search and a single-network NNUE (`FullThreats + PP_3Wide + Input-PSQT + Pairwise`, `86,896 -> 1024 (Pairwise -> 512) × 2 -> 32 -> 32 -> 1 × 8`) for fast, accurate play across standard chess and Chess960.
It also offers 3 playing styles (`Aggressive`, `Normal`, `Solid`) via UCI `Style` / `Contempt` options to challenge all kinds of opponents.

<p align="center">
  <a href="https://charles017001.github.io/SparkFish-Website/">
    <img src="./assets/website-btn.svg" alt="Visit SparkFish Website" height="42">
  </a>
  &nbsp;
  <a href="https://github.com/Charles017001/SparkFish/releases/latest">
    <img src="./assets/download-btn.svg" alt="Download Latest Release" height="42">
  </a>
  &nbsp;
  <a href="https://lichess.org/@/SparkchessEngine">
    <img src="./assets/lichess-btn.svg" alt="Play on Lichess" height="42">
  </a>
</p>

<div align="center">
  <p>
    <a href="LICENSE"><img src="https://img.shields.io/badge/license-AGPLv3-brightgreen?style=flat-square" alt="License"></a>
    <a href="https://github.com/Charles017001/SparkFish/releases/latest"><img src="https://img.shields.io/github/v/release/Charles017001/SparkFish?style=flat-square&color=007ec6&label=OFFICIAL%20RELEASE" alt="Latest Release"></a>
  </p>

  <p>
    <img src="https://img.shields.io/badge/SIMD-AVX--512%20%7C%20AVX2%20%7C%20NEON-5c2d91?style=flat-square" alt="SIMD AVX-512 | AVX2 | NEON">
    <a href="https://github.com/Charles017001/SparkFish/releases"><img src="https://img.shields.io/github/downloads/Charles017001/SparkFish/total?style=flat-square&color=success&label=DOWNLOADS" alt="Downloads"></a>
  </p>
</div>

</div>
</div>

| Version | CCRL ELO | CCI ELO |
| :--- | :---: | :---: |
| SparkFish 4.0 | 3446 ± 43 | 3309 |
| SparkFish 4.1 Alpha | - | - |
| SparkFish 4.1 Beta | - | - |

## The Story of SparkFish

**This chess engine was originally developed as a personal training tool, with a target Elo rating of around 1900. However, after looking into the latest developments and technical knowledge within the field of engine design, I decided to expand the project into a fully functional, competitive chess engine. Version 1.3 featured a reasonably accurate hand-crafted evaluation function, along with scaling updates for endgame positions. With the transition to version 1.4, I shifted my development methodology, incorporating SPRT (Sequential Probability Ratio Test) and SPSA (Simultaneous Perturbation Stochastic Approximation) to calibrate and test search parameters. I also leveraged AI as a powerful assistant to help with code generation and the practical implementation of new ideas. SparkFish is the fruit of my passion for chess. We still believe it will be stronger, and we are going to make more custom designs in the engine.**

**HAVE FUN PLAYING CHESS! THAT'S ALL.**

## 1. System Requirements & Installation

### 1.1 Requirements
- **OS**: Linux (Ubuntu 20.04+ recommended), Windows (10/11 x86_64), macOS (arm64 / x86_64), or Android (arm64-v8a)
- **Compiler**: GCC 11+, Clang 16+, or MSVC (full **C++20** support required)
- **CPU**: x86_64 with AVX-512 / AVX2 + BMI2 (or SSE4.1 fallback) or ARM64 NEON

### 1.2 Compilation from Source

#### On Linux / macOS (Makefile)
```bash
# Default on x86_64: builds a single 4-tier universal automatch binary
# (AVX-512 / AVX2+BMI2 / AVX2 / SSE4.1 with runtime CPUID dispatch + Full LTO)
# Automatically downloads Fish_123026FTRP3.bin if not present locally (or pass EVALFILE=...)
make

# Recommended release build with per-tier PGO + internalized Full LTO (Clang + LLVM opt)
make PGO=1 STATIC=1

# GCC fallback for 4-tier universal automatch binary (no LLVM opt required)
make automatch-gcc STATIC=1

# Download default NNUE weights explicitly
make net

# Single-tier native / OpenBench / ARM64 targets
make openbench EXE=SparkFish EVALFILE=/path/to/Fish_123026FTRP3.bin
make linux-arm64
make macos-arm64
make macos-x64

# Inspect detected CPU features and selected ISA tier
./SparkFish-4.1-Beta-automatch --cpu
```

#### On Windows (Clang/LLVM 4-Tier Universal Automatch with PGO + Full LTO)
Windows release binaries are built as a single universal `SparkFish 4.1 Beta_automatch.exe` containing all 4 x86-64 ISA tiers (`avx512`, `bmi2`, `avx2`, `sse41`) compiled with per-tier PGO and LLVM `opt -passes="internalize,lto<O3>"` Full LTO, sharing a single embedded `Fish_123026FTRP3.bin` resource (`101 RCDATA`) and dispatching automatically via CPUID + OSXSAVE at startup.
See [`.github/workflows/build-windows.yml`](.github/workflows/build-windows.yml) for the complete automated Windows universal build pipeline.

```powershell
# Check detected CPU features and automatically selected ISA tier
.\SparkFish 4.1 Beta_automatch.exe --cpu

# Optionally force a specific ISA tier for testing (avx512 | bmi2 | avx2 | sse41)
.\SparkFish 4.1 Beta_automatch.exe --arch=avx2 bench 12
```

## 2. Basic UCI Usage

SparkFish conforms to the standard UCI protocol. Launch the executable from a terminal or connect it to any chess GUI (Arena, Cute Chess, BanksiaGUI, Fritz, Chessis, DroidFish).

### 2.1 UCI Options

Start the engine directly from a terminal (`./SparkFish`) or configure the following UCI options in your GUI:

| Option | Type | Default | Range / Values | Description |
| :--- | :---: | :---: | :--- | :--- |
| `Hash` | `spin` | `64` | `1` – `262144` | Transposition table size in MB. |
| `Threads` | `spin` | `1` | `1` – `512` | Number of Lazy SMP search threads. |
| `NumaPolicy` | `combo` | `System` | `None`, `System`, `BindNode`, `Interleave` | NUMA thread affinity and memory placement policy. |
| `MultiPV` | `spin` | `1` | `1` – `16` | Number of principal variations to calculate and display. |
| `Ponder` | `check` | `false` | `true` / `false` | Think in the background during the opponent's turn. |
| `Move Overhead` | `spin` | `200` | `0` – `5000` | Safety buffer (ms) for GUI and network latency. |
| `UCI_Chess960` | `check` | `false` | `true` / `false` | Enable Chess960 (FRC / DFRC) castling rules and notation. |
| `UCI_ShowWDL` | `check` | `true` | `true` / `false` | Display Win/Draw/Loss probabilities (permille) alongside centipawn scores. |
| `Style` | `combo` | `Normal` | `Normal`, `Aggressive`, `Solid` | Playing style preset (sets `Contempt` to `0`, `+35`, or `-25`). |
| `Contempt` | `spin` | `0` | `-100` – `100` | Draw bias in centipawns (positive avoids draws, negative favors draws). |
| `AntiTrade` | `spin` | `100` | `0` – `200` | Piece/queen anti-trade bias scale percentage (active when `Contempt != 0`). |
| `UCI_LimitStrength` | `check` | `false` | `true` / `false` | Enable depth-limited strength scaling (activates after move 10). |
| `UCI_Elo` | `spin` | `2721` | `1350` – `3200` | Target Elo controlling search depth and jitter when `UCI_LimitStrength` is enabled. |
| `BlunderRate` | `spin` | `0` | `0` – `100` | Probability (%) of selecting a safe PV2 move after move 10 when `UCI_LimitStrength` is enabled. |
| `OwnBook` | `check` | `false` | `true` / `false` | Enable built-in Polyglot (`.bin`) opening book probing. |
| `BookBestMove` | `check` | `false` | `true` / `false` | Always play the highest-weight book move (`false` uses weighted random selection). |
| `BookPath` | `string` | `<empty>` | File path | Path to a Polyglot `.bin` opening book file. |
| `EvalFile` | `string` | `Fish_123026FTRP3.bin` | File path | Path to an external NNUE weight file (uses the embedded network by default). |
| `SyzygyPath` | `string` | `<empty>` | Directory path(s) | Directory (or separator-delimited directories) containing Syzygy `.rtbw` / `.rtbz` files. |
| `SyzygyProbeDepth` | `spin` | `1` | `1` – `100` | Minimum remaining search depth to probe Syzygy WDL tables. |
| `Syzygy50MoveRule` | `check` | `true` | `true` / `false` | Respect the 50-move rule for cursed wins and blessed losses. |
| `SyzygyProbeLimit` | `spin` | `7` | `0` – `7` | Maximum piece count on the board to probe Syzygy tablebases. |

---

## 3. Other Features

### 3.1 Syzygy Endgame Tablebases
SparkFish integrates Fathom (`src/syzygy/`) for lock-free **Syzygy WDL + DTZ** endgame tablebase probing (up to 7-man) both at the root (with repetition draw protection on winning positions) and inside search:
- `SyzygyPath`: Directory (or separator-delimited directories) containing `.rtbw` / `.rtbz` files.
- `SyzygyProbeDepth`: Minimum remaining search depth to probe WDL tables (default `1`, range `1–100`).
- `Syzygy50MoveRule`: Respect the 50-move rule for cursed wins / blessed losses (default `true`).
- `SyzygyProbeLimit`: Maximum piece count to probe (default `7`, range `0–7`).

```text
setoption name SyzygyPath value /path/to/syzygy
setoption name SyzygyProbeLimit value 6
setoption name Syzygy50MoveRule value true
isready
```

### 3.2 Built-in Multi-Threaded Self-Play Datagen (`--datagen`)
SparkFish includes a native multi-threaded self-play data generator (`src/datagen.hpp`) that writes standard delta-chain `.binpack` files directly without external tools:
- Supports PGN opening suites (`--pgn`), Polyglot opening books (`--book`), random opening plies (`--random-plies`), Syzygy TB adjudication (`--syzygy`), and fixed-node searches (`--nodes`).
- Run `./SparkFish --datagen --help` to see all available flags.

```bash
./SparkFish --datagen \
  --pgn 8moves_v3.pgn \
  --random-plies 2 \
  --threads 6 \
  --nodes 5000 \
  --out sparkfish_selfplay.binpack
```

### 3.3 Chess960 (Fischer Random Chess / FRC)
Full **Chess960** support is built across move generation, castling, legality/pin checks, and NNUE incremental updates:
- Supports **Shredder-FEN / X-FEN** castling rights and standard UCI King-captures-Rook castling notation (including swap and stay-in-place castling).
- Enable via standard UCI option before sending Chess960 positions:

```text
setoption name UCI_Chess960 value true
position fen bqnb1rkr/pp3ppp/3ppn2/2p5/5P2/P2P4/NPP1P1PP/BQ1BNRKR w HFhf - 2 9
go depth 16
```

---

## 4. The Core of the Engine
**SparkFish 4.1 Beta** is powered by a single-network **FullThreats + PP_3Wide + Input-PSQT + Pairwise** NNUE architecture (`Fish_123026FTRP3.bin`), featuring a **`(704 × 32 horizontally mirrored king buckets + 59,808 full threats + 4,560 piece-pair features = 86,896) -> 1024 (Pairwise CReLU -> 512) × 2 -> 32 (CReLU || SCReLU) -> 32 -> 1 × 8`** topology with **`86,896 × 8` input-level PSQT** (`113,773,344` B raw / `113,773,376` B 64B-padded), **AVX-512 / AVX2+BMI2 / AVX2 / SSE4.1 / ARM64 NEON** vectorized inference, NNZ-sparse L1 matmul, and FinnyTable incremental king-bucket caching.
> **Note:** NNUE weights only work with the corresponding engine versions listed in the release notes; do not mix weights across incompatible architectures (e.g., 4.0 `K32H3` or 4.1 Alpha vs 4.1 Beta `FullThreats + PP_3Wide`).

## 5. NNUE Training Data & Attribution
The NNUE weights for SparkFish 4.1 Beta are trained with [`jw1912/bullet`](https://github.com/jw1912/bullet) using publicly available binpack datasets alongside self-play data generated by SparkFish's built-in `--datagen` module:
- **Public Datasets**: Stockfish Hugging Face binpack datasets (`official-stockfish/master-binpacks`, `official-stockfish/master-smallnet-binpacks`).
- **Database Attribution**: Contains information derived from Leela Chess Zero (Lc0) training data, made available under the [Open Database License (ODbL) v1.0](https://opendatacommons.org/licenses/odbl/1-0/).
- Any rights in individual contents of the database are licensed under the [Database Contents License (DbCL) v1.0](https://opendatacommons.org/licenses/dbcl/1-0/).

## 6. AI Usage
Most of the current version source code was written with AI assistance (Gemini 4 carbon/neon), while engine design, algorithmic ideas, code review, and full-scale testing are led by the author.

## 7. License
SparkFish is free, open-source software:
- **Versions 1.0 – 4.0:** Distributed under the **GNU GPLv3** (`GPL-3.0`).
- **Version 4.1 Beta and later:** Distributed under the **GNU AGPLv3** (`AGPL-3.0`).

See [CREDITS.md](CREDITS.md) for attributions and acknowledgements, and [CONTRIBUTING.md](CONTRIBUTING.md) for contribution guidelines.

Copyright © 2026 Charles Everett
