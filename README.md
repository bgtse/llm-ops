> **Deprecated (2026-12-11).** This repository is no longer maintained. Building, running and controlling
> llama.cpp on a Proxmox LXC, and the NVIDIA driver setup for Proxmox and LXC, moved into the `pve-llm` skill of the
> crefox-workspace repository (`.claude/skills/pve-llm/`: `nvidia/`, `llama/`, `bench/`). Claude Code and opencode
> against the server: `bin/sllm` and `docs/SELF-HOSTED-LLM.md` in the same repository.
> The Windows (PowerShell) launchers and the 12 GB card notes below stay here as history only.

# LLM Operations

- Support NVIDIA drivers for PVE + LXC
  - Tested on PVE `8.4.17`, `9.1.7`
  - Tested on LXC `Ubuntu 24.04`
  - Tested on some NVIDIA RTX `Ada`, `Blackwell` GPUs
- Support running `llama.cpp` on LXC
- Support running Claude CLI via Cloudflared service token proxy

## PVE + LXC Setup with NVIDIA

### 1. Prepare LXC

- Setup Ubuntu LXC.
- Mount neccessary resource to LXC:

```sh
echo "mp0: /path/at/pve/to/llm-ops,mp=/path/inside/lxc/to/llm-ops" >> /etc/pve/lxc/lxc-id.conf # mount this repo
chown -R 100000:100000 /path/at/pve/to/llm-ops # Support writing to mount directories
echo "mp1: /path/at/pve/to/your-models,mp=/path/inside/lxc/to/you-models" >> /etc/pve/lxc/lxc-id.conf # (Optional) mount your models
```

### 2. Prepare PVE

Prepare `./nvidia-setup/.env`. Refer `./nvidia-setup/.env.example`.

Then run:

```sh
./nvidia-setup/pve.install-nvidia-driver.sh
./nvidia-setup/pve.nvidia-devices.service.sh # Create systemd service for resolving nvidia device nodes at boot
./nvidia-setup/pve.nvidia-lxc.service.sh lxc-id # Create systemd service to update LXC config regarding the nvidia device nodes at boot. This service will start the LXC (pct start <lxc-id>).
```

### 3. Prepare CUDA binary

Better to run in a separated linux envinronment because it will install CUDA toolkit, which is disk-space consuming. Make sure disk space >= 24gb, as many CPU cores as possible.

Prepare `./llama/build/.env`. Refer `./llama/build/.env.example`. Output binary will be used for running llama.cpp server. Make sure it can be seen by the LXC which will run llama.cpp.

To build llama.cpp CUDA, run:

```sh
./llama/build/build-llama-cuda.sh # This script will update BIN_NAME inside all .env files at ./llama/run/.env*
```

### 4. Prepare LXC runtime

Install driver:

```sh
./nvidia-setup/ubuntu.install-nvidia-driver.sh
```

Prepare `./llama/run/.env` file. Refer `./llama/run/.env.server.example`. File can be named as you prefer. Llama server params via environment variables can be added into `.env` files.

Installing CUDA runtime libraries (If you build llama CUDA on the same instance, this might be skipped):

```sh
./llama/run/install-cuda-runtime-libs.sh
```

## Run llama.cpp server

### 1. Run llama mannually

```sh
./llama/run/server.sh # will load .env
./llama/run/server.sh .env.as-you-prefer # will load .env.as-you-prefer
./llama/run/server.sh .env.as-you-prefer --with-more-llama-option --and-more-llama-option # will load .env.as-you-prefer + direct llama options
```

### 2. Run llama.cpp as a service

`LLAMA_ARG_PORT` will be used as a part of service name. If you run multiple services, make sure port are unique.

```sh
./llama/run/install-llama-server-service.sh .env.as-you-prefer # will load .env.as-you-prefer
./llama/run/install-llama-server-service.sh .env.as-you-prefer --with-more option --and-more option # will load .env.as-you-prefer + direct options
```

## Windows 11

The `.sh` scripts assume Linux — systemd, apt, `ldd`. A PowerShell port of `llama/run` runs the
same `llama-server` and `llama-bench` on Windows, driven by the same `.env` files.

Requires PowerShell 7, an NVIDIA GPU and its driver. No Visual Studio and no CUDA Toolkit.

### What is ported

| Linux | Windows | Note |
|---|---|---|
| `common/load-env.sh` | `common/load-env.ps1` | Parser, not a shell. No `$VAR` expansion. |
| `llama/run/server.sh` | `llama/run/server.ps1` | Same argument rule. |
| `llama/run/bench.sh` | `llama/run/bench.ps1` | Same argument rule. |
| `llama/run/install-cuda-runtime-libs.sh` | `llama/run/install-cuda-runtime-libs.ps1` | Downloads the `cudart` release archive instead of using apt. |
| `llama/build/build-llama-cuda.sh` | `llama/run/install-llama-bin.ps1` | Downloads a prebuilt release instead of building. |
| `llama/run/install-llama-server-service.sh` | — | Not ported. Runs in the foreground, on demand. |
| `nvidia-setup/*` | — | Proxmox and LXC only. |

### Setup

```powershell
cd llama\run
Copy-Item .env.server.example .env
Copy-Item .env.bench.example .env.bench
# Edit both: set BIN_DIR, and in .env the LLAMA_ARG_MODEL path.
# Use Windows paths. Quote any value containing a space.

.\install-llama-bin.ps1            # downloads the binaries, writes BIN_NAME into the .env files
.\install-cuda-runtime-libs.ps1    # downloads the CUDA runtime DLLs next to them
```

Confirm the GPU is visible before going further:

```powershell
& "$env:BIN_DIR\$env:BIN_NAME\llama-server.exe" --list-devices
```

### Run

```powershell
.\server.ps1                             # loads .env
.\server.ps1 .env.as-you-prefer          # loads .env.as-you-prefer
.\server.ps1 .env.as-you-prefer --port 8099   # loads it, then appends direct llama options
.\bench.ps1 -m "C:\path\to\model.gguf" -ngl 31 -p 128 -n 32
```

`bench.ps1` defaults to `.env.bench`. Stop either with Ctrl+C.

### Tests

```powershell
Invoke-Pester -Path .\tests\load-env.Tests.ps1
Invoke-ScriptAnalyzer -Path .\common\load-env.ps1 -Settings .\PSScriptAnalyzerSettings.psd1
```

Both modules install with `Save-PSResource -Name Pester,PSScriptAnalyzer -Path $HOME\.psmodules`,
then `$env:PSModulePath = "$HOME\.psmodules;$env:PSModulePath"`. On a machine whose user module
path is redirected into OneDrive, `Install-PSResource -Scope CurrentUser` fails and this is the way
around it.

---

## Running llama.cpp efficiently on a 12 GB card

Everything below was measured on one machine. Read section 1, then apply the method — the numbers
are examples, the reasoning is the transferable part.

### 1. The machine these numbers come from

| Part | Value | Why it matters |
|---|---|---|
| GPU | NVIDIA GeForce RTX 5070, 12227 MiB, driver 616.56 | Compute capability 12.0 (`sm_120`, Blackwell) decides which CUDA build works |
| GPU bandwidth | about 672 GB/s | Weights the GPU holds are read at this speed |
| CPU | AMD Ryzen 7 7800X3D, 8 cores / 16 threads | 8 physical cores, so llama.cpp's automatic `n_threads = 8` is already right |
| RAM | 2 x 32 GB DDR5-6000, dual channel, about 96 GB/s | Weights the CPU holds are read at this speed, roughly 7x slower than VRAM |
| Model | `Qwen3.8-27B-UD-Q4_K_XL.gguf`, 16.34 GiB, plus `mmproj-BF16.gguf` | Larger than VRAM, so something must stay on the CPU |

The 7x bandwidth gap is the whole story: **generation speed is set almost entirely by how much of
the model the CPU has to read per token.** Everything else is detail.

### 2. Pick the right prebuilt archive, or nothing works

Each llama.cpp release publishes several Windows archives. `install-llama-bin.ps1` defaults to
CUDA 13.4, and that default matters:

| Archive | On an RTX 50 series card |
|---|---|
| `llama-<tag>-bin-win-cuda-13.4-x64.zip` | Correct. Contains `sm_120` code. |
| `llama-<tag>-bin-win-cuda-12.4-x64.zip` | CUDA 12.4 predates Blackwell. No `sm_120` code, and no PTX to compile from. |

The failure is quiet. The binary starts, `--version` prints normally, and only `--list-devices`
gives it away:

```
Available devices:
  (none)
```

The same output appears when the CUDA runtime DLLs are missing, which is what
`install-cuda-runtime-libs.ps1` installs. **Always run `--list-devices` after setup.** A version
check proves nothing, because the CUDA backend is loaded lazily and a missing backend is not an
error.

Correct output:

```
Available devices:
  CUDA0: NVIDIA GeForce RTX 5070 (12199 MiB, 11035 MiB free)
```

### 3. Windows hides the moment you run out of VRAM

On Linux, asking for more VRAM than exists fails the allocation and llama.cpp stops. On Windows the
NVIDIA driver instead moves the excess into system memory over PCIe. The server starts, `nvidia-smi`
reports a normal figure, and throughput quietly falls.

Measured with a 16384 token context and the KV cache on the GPU:

| `LLAMA_ARG_N_GPU_LAYERS` | VRAM used | VRAM free | Generation |
|---:|---:|---:|---:|
| 28 | 10254 MiB | 1690 MiB | 5.56 tok/s |
| 30 | 10975 MiB | 969 MiB | 5.76 tok/s |
| **31** | **10929 MiB** | **1015 MiB** | **5.87 tok/s** |
| 32 | 11693 MiB | 251 MiB | 5.89 tok/s |
| 34 | 11697 MiB | 247 MiB | 6.39 tok/s |
| 36 | 11743 MiB | 201 MiB | 6.73 tok/s |
| 40 | 11751 MiB | 193 MiB | 7.57 tok/s |
| 48 | 11660 MiB | 284 MiB | 4.81 tok/s |
| 56 | 11668 MiB | 276 MiB | 2.85 tok/s |
| 64 (all) | 11635 MiB | 309 MiB | 1.97 tok/s |

Read the **VRAM used** column, not the throughput column. It stops rising at about 32 layers and
then stays near 11.7 GiB no matter what is asked for. That plateau is the driver falling back to
system memory. Throughput keeps improving to a peak at 40 layers because more arithmetic runs on the
GPU, then collapses once nearly every layer is streaming over PCIe: 1.97 tok/s at 64 layers is three
times slower than 5.87 tok/s at 31.

**Method**: raise `LLAMA_ARG_N_GPU_LAYERS` until VRAM stops rising, note that point, then decide.

- Value at the plateau, here 31: nothing is streamed, and about 1 GB is left for the desktop.
- Past the plateau, here 40: up to 29 % faster, but 193 MiB free and dependent on driver behaviour.
  Fine when nothing else uses the GPU, fragile when a browser or a game does.
- Far past it: always worse. There is no reason to set 99 on a card this size.

`LLAMA_ARG_N_GPU_LAYERS=99` from `.env.server.example` assumes the model fits. On a 12 GB card it
does not, and it lands in the worst part of this table.

### 4. Read the model's own architecture before sizing the context

Model size on disk tells you about the weights. It tells you nothing about the KV cache, which is
what long contexts actually cost — and that depends on the architecture, not on the parameter count.

Read the GGUF metadata before choosing `LLAMA_ARG_CTX_SIZE`. For the model used here:

| GGUF key | Value |
|---|---|
| `general.architecture` | `qwen35` |
| `qwen35.block_count` | 65 (64 usable; `blk.64` is a NextN layer the loader reports as unused) |
| `qwen35.full_attention_interval` | 4 |
| `qwen35.ssm.state_size` / `ssm.inner_size` | 128 / 6144 |
| `qwen35.attention.head_count_kv` | 4 |
| `qwen35.attention.key_length` / `value_length` | 256 / 256 |

The `ssm.*` keys and `full_attention_interval = 4` mean this is a **hybrid**: only one layer in four
uses attention, and the other three use a state-space mechanism whose state is a fixed size that
does **not** grow with the context.

So only 16 of the 64 layers hold a KV cache:

```
per token = 16 attention layers x (4 KV heads x 256 K + 4 KV heads x 256 V) x 2 bytes (f16)
          = 64 KiB per token
```

| Context | KV cache at f16 |
|---:|---:|
| 16,384 | 1.0 GiB |
| 65,536 | 4.0 GiB |
| 204,800 | 12.5 GiB |

A conventional dense 27B model with 64 attention layers would need four times that — 50 GiB at
204,800 tokens — and a 200k context would be out of reach. **Check for `ssm.*` or
`full_attention_interval` in the metadata before assuming a long context is unaffordable.**

### 5. One big session, or several small ones

`LLAMA_ARG_N_PARALLEL` sets the number of server slots. Left unset, llama.cpp chooses, and it chose
4 on this machine — which splits the context and multiplies the per-slot state.

```
I srv load_model: initializing, n_slots = 4, n_ctx_slot = 16384, kv_unified = 'true'
```

Set it deliberately:

- `LLAMA_ARG_N_PARALLEL=1` — one session with the whole context. The right choice for a single
  person working through one long conversation or one large document.
- Higher — several concurrent requests, each with a smaller share.

On a hybrid model this matters more than usual, because the state-space layers keep a separate state
per slot. Four slots means four copies.

### 6. Where the KV cache lives

`LLAMA_ARG_KV_OFFLOAD` decides whether the KV cache sits in VRAM or in system RAM.

| Value | Effect |
|---|---|
| `1` (default) | KV cache on the GPU. Fast, but it competes with the weights for the same 12 GB. |
| `0` | KV cache in system RAM. The GPU holds only weights, so far more layers fit. |

This is the knob that turns a large amount of system RAM into usable context. With 64 GB of RAM, a
12.5 GiB f16 cache is comfortable there and impossible in VRAM alongside the weights.

The cost is PCIe traffic on every token. Whether that costs more than the layers it buys has to be
measured, not assumed — see the next section.

### 7. Measured: 200k context, KV cache at f16

Single slot, `LLAMA_ARG_CTX_SIZE=204800`, cache left at f16 — no quantisation of the cache anywhere.
Each of the nine configurations loaded the model fresh, then answered one 22,016 token prompt.

| GPU layers | Cache in | VRAM | Process RAM | Prompt | Generation |
|---:|---|---:|---:|---:|---:|
| 16 | GPU | 11154 MiB | 26.6 GB | 413.9 tok/s | 2.61 tok/s |
| 20 | GPU | 11583 MiB | 27.0 GB | 433.5 tok/s | 2.75 tok/s |
| 31 | GPU | 11603 MiB | 29.5 GB | 55.6 tok/s | 3.38 tok/s |
| 36 | RAM | 11711 MiB | 30.6 GB | 548.6 tok/s | 3.48 tok/s |
| 40 | RAM | 11651 MiB | 31.5 GB | 582.5 tok/s | 4.02 tok/s |
| **42** | **RAM** | **11739 MiB** | **32.0 GB** | **602.1 tok/s** | **4.14 tok/s** |
| 44 | RAM | 11771 MiB | 32.4 GB | 310.4 tok/s | 4.38 tok/s |
| 48 | RAM | 11658 MiB | 33.4 GB | 61.1 tok/s | 2.59 tok/s |
| 64 (all) | RAM | 11567 MiB | 36.4 GB | 61.2 tok/s | 1.47 tok/s |

**All nine loaded.** A 200k context at f16 is not the problem; where the cache sits is.

Three things the table says:

1. **With the cache on the GPU, the whole pool is allocated in VRAM no matter how few layers are
   offloaded.** The 16 layer row holds 11154 MiB — the 12.5 GiB cache is already there, so the card
   is at the plateau of section 3 before the weights are even counted. Generation suffers for it:
   2.61 tok/s, worse than any sensible row with the cache in RAM.

2. **With the cache in RAM, VRAM holds weights only, so the layer count is limited by the weights
   alone.** They are 16.34 GiB over 64 layers, about 0.255 GiB each, and the desktop already uses
   roughly 1.2 GiB of the 11.94 GiB usable:

   | GPU layers | Weights on GPU | Room left | Result |
   |---:|---:|---:|---|
   | 40 | 10.21 GiB | 0.5 GiB | fits |
   | 42 | 10.72 GiB | 0.0 GiB | fits, exactly at the edge |
   | 44 | 11.23 GiB | over by 0.5 GiB | prompt speed halves |
   | 48 | 12.25 GiB | over by 1.5 GiB | collapses to 61 tok/s |
   | 64 | 16.34 GiB | over by 5.6 GiB | collapses to 61 tok/s |

   The degradation is graded, not a single cliff. Two layers past the edge costs half the prompt
   speed; six layers past it costs ten times.

3. **42 layers wins on ingestion and is within 6 % on generation.** 44 layers generates slightly
   faster, 4.38 against 4.14, but halves prompt processing — on a 200k window that is 11 minutes of
   ingestion instead of 5.7. For long-context work, ingestion is the number that matters.

**The settings that produce the chosen row:**

```
LLAMA_ARG_CTX_SIZE=204800
LLAMA_ARG_N_PARALLEL=1
LLAMA_ARG_KV_OFFLOAD=0
LLAMA_ARG_N_GPU_LAYERS=42
```

**42 leaves no headroom.** It sits exactly on the boundary, so anything else that claims VRAM — a
game, a second browser with hardware acceleration — pushes it into the paging behaviour of
section 3. Drop to 40 if the machine is doing other things: it costs 3 % and leaves 0.5 GiB.

**What the long context costs.** Against the best 16k configuration (31 layers, cache on the GPU,
5.87 tok/s), this generates at 4.14 tok/s — about 71 % of the speed for 12.5 times the context.
That is the trade, and it is a good one on this machine.

**Plan for the ingestion time.** At 602 tok/s, filling the whole 204,800 token window takes about
**5.7 minutes** before the first output token appears. Keep `LLAMA_ARG_CACHE_PROMPT` at its default
so a repeated prefix is not paid for twice, and expect a real wait on the first long document.

**Memory headroom.** The process held 32.0 GB with about 22k tokens in play. The remainder of the
12.5 GiB cache is claimed as the window fills, so a full 200k session should land near 43 GB — an
estimate, not a measurement; a single prompt near 200,000 tokens would settle it. Either way it fits
in 64 GB, and it would not fit in 32 GB.

### 8. Settings that are already correct, and settings that are not

| Setting | Verdict on this machine |
|---|---|
| `LLAMA_ARG_THREADS` | Leave unset. llama.cpp picks 8, which equals the physical core count of a 7800X3D. Setting 16 would use the SMT siblings and usually costs performance on a memory-bound workload. |
| `LLAMA_ARG_FLASH_ATTN=on` | Keep. Required for the cheaper attention paths, and it reduces the attention working set. |
| `LLAMA_ARG_BATCH` / `LLAMA_ARG_UBATCH` | 512 each is a reasonable default. Larger values speed up prompt processing but enlarge the compute buffers, which on a full card pushes you over the plateau in section 3. |
| `LLAMA_ARG_HOST` | `.env.server.example` ships `0.0.0.0`. On a workstation use `127.0.0.1`. The server itself warns: `security: no API key is set and CORS allows all origins`. |
| `LLAMA_ARG_N_GPU_LAYERS=99` | Wrong for any model larger than VRAM. See section 3. |
| `LLAMA_ARG_CTX_SIZE` | Per slot, not total, in this build. With 4 slots, 16384 means 65536 tokens of cache in total. |

### 9. Checking your own configuration

```powershell
# 1. Is the GPU actually being used?
& "$env:BIN_DIR\$env:BIN_NAME\llama-server.exe" --list-devices

# 2. How much VRAM is the loaded server holding?
nvidia-smi --query-gpu=memory.used,memory.free --format=csv

# 3. How much RAM?
Get-Process llama-server | Select-Object @{n='RAM_MiB';e={[math]::Round($_.WorkingSet64/1MB)}}

# 4. What throughput did the last request get?
#    Every /v1/chat/completions response carries a "timings" object:
#    prompt_per_second and predicted_per_second.
```

The server log states the layer split and the slot layout at start. Read it once after any change
to `.env` rather than assuming the change took effect.
