# Home LLM

Reproducible configuration for GPU- and CPU-backed vLLM servers on the Windows
11 host `xps`.

## Current installation

The live server was inventoried before this repository was created:

| Component | Value |
| --- | --- |
| Host | Windows 11, WSL2, Docker Desktop |
| GPU | NVIDIA GeForce RTX 3050 Laptop GPU, 4 GiB |
| GPU vLLM image | `vllm/vllm-openai:v0.35.0-x86_64-zstd` |
| GPU model | Qwen2.5 Coder 1.5B Instruct Abliterated AWQ |
| CPU vLLM image | `vllm/vllm-openai-cpu:v0.35.0-x86_64` |
| CPU model | `saidutta69/Qwen3-8B-heretic`, full BF16 safetensors |
| GPU context limit | 2,048 tokens |
| CPU context limit | 4,096 tokens |
| GPU memory allocation | 75% of visible GPU memory |
| GPU API | OpenAI-compatible HTTP on host port 8000 |
| CPU API | OpenAI-compatible HTTP on `127.0.0.1:8001` |
| GPU LAN address | `http://192.168.88.218:8000` |
| Restart behavior | `unless-stopped` |

The original container used a Hugging Face cache bind-mounted from
`/home/steve/.cache/huggingface`. The Compose project uses the repository's
visible `models` bind mount, so downloaded inference files remain inspectable
and do not depend on a hidden Docker volume. Adding this repository does not
modify an already-running container until Compose recreates it.

## First setup

1. Copy the environment template:

   ```powershell
   Copy-Item .env.example .env
   ```

2. Put the Hugging Face token in `.env`. The file is ignored by Git.
3. Install the secret-checking Git hook:

   ```powershell
   .\scripts\install-git-hooks.ps1
   ```

4. Start both vLLM services without LiteLLM:

   ```powershell
   .\scripts\up.ps1
   ```

   The equivalent direct Docker Compose command is:

   ```powershell
   docker compose up -d vllm vllm-cpu
   ```

The CPU model may take several minutes to load on first startup. Wait for both
containers to report `healthy`:

```powershell
docker compose ps
```

The visible `models` bind mount stores the downloaded weights and Hugging Face
metadata on the Windows drive. Separate named Docker volumes persist vLLM's
compiled graph/model metadata caches for the GPU and CPU services. Reboots and
container recreation therefore do not discard the expensive CPU warmup. Do not
use `docker compose down -v` during routine maintenance; that command would
delete those compiled-cache volumes.

## Download and switch between models

Every model is downloaded as ordinary files into its own visible, Git-ignored
directory under `models\inference\<preset>`. The whole `models` directory is
bind-mounted at `/models`, and vLLM loads the selected model directly from
`/models/inference/<preset>`. These directories contain regular `config.json`,
tokenizer, and `.safetensors` files rather than requiring you to understand
Hugging Face cache links. A separate `models\huggingface` area stores internal
download metadata.

```powershell
.\scripts\download-models.ps1
```

Switching stops the previous model by recreating the single vLLM container:

```powershell
.\scripts\switch-model.ps1 -Model coder-abliterated-1.5b
```

Available presets:

| Preset | Format | Starting context | RTX 3050 Ti 4 GiB test |
| --- | --- | ---: | --- |
| `coder-abliterated-1.5b` | AWQ | 2,048 | Passes; recommended |
| `josiefied-abliterated-1.5b` | AWQ | 2,048 | Passes |
| `llama3.2-abliterated-3b` | AWQ | 384 | General-instruct candidate; test required |
| `qwen3-heretic-4b` | AWQ | 512 | Fails: no KV-cache memory |
| `coder-abliterated-0.5b` | AWQ | 2,048 | Passes |
| `default-0.6b` | BF16 | 4,096 | Passes |

The CPU-only preset is separate from the switchable GPU presets:

| Preset | Format | Context | Runtime |
| --- | --- | ---: | --- |
| `qwen3-8b-heretic` | Full BF16 safetensors | 4,096 | vLLM CPU on port 8001 |

The Heretic model is deliberately uncensored/decensored. Its directional
abliteration reduces refusals, and the model has no meaningful post-download
safety filter. The downloader excludes the GGUF files that coexist in its
Hugging Face repository:

```powershell
.\scripts\download-models.ps1 -Model qwen3-8b-heretic
```

AWQ presets use regular safetensors and vLLM's normal quantization path.
GGUF presets are intentionally excluded because they use a different,
experimental, less optimized vLLM loader. Download one model instead of all
presets with:

```powershell
.\scripts\download-models.ps1 -Model coder-abliterated-1.5b
```

The 4B download is retained for possible future hardware, but
`switch-model.ps1` rejects it on this host because it leaves no KV-cache blocks.
Use either 1.5B AWQ preset instead. Only one model is loaded into GPU memory at
a time. The CPU 8B model is loaded separately and does not replace the GPU
model.

### vLLM flags used by the presets

These flags are configured by Compose or `switch-model.ps1`; do not remove them
when running the downloaded models:

| Flag | Value | Reason |
| --- | --- | --- |
| `--gpu-memory-utilization` | `0.75`; `0.78` only for 4B | WSL exposes less than the full 4 GiB at startup; 90% fails immediately. |
| `--max-num-seqs` | `1` | Keeps one prompt active and minimizes KV-cache pressure. |
| `--enforce-eager` | enabled | Avoids compilation/graph overhead and gives predictable low-memory startup. |
| `--safetensors-load-strategy` | `prefetch` | Prevents very slow checkpoint reads through Docker Desktop's visible 9P bind mount. |
| `--max-model-len` | `2048`, or `512` for 4B | Trades context capacity for VRAM headroom. |

The 4B preset is tested and blocked because vLLM cannot allocate KV-cache
blocks on this hardware. That is a hardware limit, not a damaged download.

The CPU service uses BF16 weights, a 4,096-token context, 32-token cache blocks,
a 1 GiB KV-cache reservation, and one active sequence. It reserves one logical
CPU for vLLM's serving framework instead of assigning all threads to model
computation. These settings assume the 24 GB WSL memory and 6 GB WSL swap
configured on `xps`.

The Heretic repository does not include the Qwen3 chat template in its
`tokenizer_config.json`. Compose therefore mounts the repository's official
Qwen3 template and passes it with `--chat-template`, which is required for
OpenAI-compatible `/v1/chat/completions` requests.

## Test the server

```powershell
Invoke-RestMethod http://xps:8000/v1/models
Invoke-RestMethod http://127.0.0.1:8001/v1/models
```

Or run the repository check:

```powershell
.\scripts\health.ps1
```

Send a completion:

```powershell
$body = @{
  model = "/models/inference/coder-abliterated-1.5b"
  messages = @(@{ role = "user"; content = "Reply with: vLLM is working" })
  max_tokens = 32
} | ConvertTo-Json -Depth 4

Invoke-RestMethod http://xps:8000/v1/chat/completions `
  -Method Post -ContentType "application/json" -Body $body
```

The CPU port is bound only to WSL/Windows loopback. Do not publish it to the
LAN without authentication and an explicit access-control decision.

## LiteLLM

LiteLLM is an optional gateway in front of vLLM. It adds a stable application
endpoint and is where model aliases, provider routing, virtual keys, retry
policy, budgets, and observability can be added later.

It is included in `compose.yaml` under the `gateway` profile, so it is not
loaded, pulled into the default startup dependency graph, or started by
`.\scripts\up.ps1`. The current deployment calls the two vLLM endpoints
directly. LiteLLM is retained as an optional integration layer for a future
stable model alias, routing policy, authentication, retries, and budgets. It
does not execute either model itself.

Start the optional gateway with:

```powershell
.\scripts\up.ps1 -Gateway
```

Its port is deliberately bound to `127.0.0.1:4000` until authentication is
configured. The current LiteLLM configuration routes only to the GPU service;
the direct CPU endpoint remains on port 8001. See
[docs/litellm.md](docs/litellm.md).

## Scripts

| Script | Purpose |
| --- | --- |
| `scripts\up.ps1` | Start the configured Compose services; add `-Gateway` to include LiteLLM. |
| `scripts\health.ps1` | Verify both local vLLM endpoints or selected endpoint overrides. |
| `scripts\download-models.ps1` | Download configured GPU models and the full-weight CPU model. |
| `scripts\switch-model.ps1` | Edit `.env`, recreate vLLM with a named model preset, and wait for health. |
| `scripts\upgrade.ps1` | Pull configured images, recreate services, and wait for vLLM health. |
| `scripts\check-secrets.ps1` | Scan staged Git changes for credential and private-key patterns. |
| `scripts\install-git-hooks.ps1` | Install the repository pre-commit secret check. |

Run PowerShell scripts from the repository root. The scripts require Docker
Desktop and an existing, Git-ignored `.env`; `check-secrets.ps1` also requires
Git.

## Operations

- [Runbook](docs/runbook.md): start, stop, diagnose, upgrade, and roll back.
- [vLLM memory and caching](docs/vllm-memory.md): paging, KV cache, prefix
  caching, concurrency, and measurements.
- [LiteLLM guide](docs/litellm.md): gateway architecture and staged rollout.
- [LAN networking](docs/networking.md): the WSL, Docker, and Windows firewall
  layers.
- [DevOps learning plan](docs/learning-plan.md): practical projects for a
  job-oriented portfolio.

## Security boundary

Neither vLLM endpoint currently requires an API key. The GPU endpoint is
reachable on the private LAN; the uncensored CPU endpoint is deliberately
bound to loopback. Do not expose port 8000 or 8001 through a router, do not use
the Windows Public network profile, and do not expose either model publicly
unless authentication and access controls are configured and tested. Never
commit `.env`.
