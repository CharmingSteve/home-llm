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
| CPU model | `huihui-ai/Huihui-Qwen3-4B-abliterated-v2`, full BF16 safetensors |
| GPU context limit | 2,048 tokens |
| CPU context limit | 4,096 tokens |
| GPU memory allocation | 75% of visible GPU memory |
| GPU API | OpenAI-compatible HTTP on host port 8000 |
| CPU API | Authenticated OpenAI-compatible HTTP on host port 8001 |
| GPU LAN address | `http://192.168.88.218:8000` |
| CPU LAN address | `http://192.168.88.218:8001` |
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

2. Put the Hugging Face token and a long random `VLLM_CPU_API_KEY` in `.env`.
   The file is ignored by Git.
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

The visible `models` bind mount stores downloaded weights and Hugging Face
metadata on the Windows drive. Separate named Docker volumes store vLLM's
compiled graph/model metadata caches for the GPU and CPU services. They survive
normal Windows restarts, `docker compose stop`, `docker compose down`, and
container recreation. They are host-local optimization data, not a backup and
not data to copy between machines. vLLM can discard or fail to load a compiled
cache after an image, model, CPU, or compilation-setting change; the model
weights in `models` remain reusable even when a graph must be compiled again.
Do not use `docker compose down -v` during routine maintenance because it
deletes the named cache volumes.

## Where data is stored

| Data | Host location on `xps` | Container location | Persistence |
| --- | --- | --- | --- |
| Directly loadable models | `C:\Users\rabis\source\home-llm\models\inference` | `/models/inference` | Normal Windows files; survives Docker resets and is Git-ignored |
| Hugging Face download metadata/cache | `C:\Users\rabis\source\home-llm\models\huggingface` | `/models/huggingface` | Normal Windows files; reusable and reproducible |
| GPU vLLM compile/model metadata cache | Docker volume `home-llm_vllm-cache` | `/root/.cache/vllm` | Survives normal reboots and container recreation |
| CPU vLLM compile/model metadata cache | Docker volume `home-llm_vllm-cpu-cache` | `/root/.cache/vllm` | Survives normal reboots and container recreation |
| Configuration | This Git repository and ignored `.env` | bind mounts / environment | Git tracks public configuration; `.env` stays on each host |
| Chat template | `config\qwen3-chat-template.jinja` | `/app/config/qwen3-chat-template.jinja` | Git-tracked read-only bind mount |

The weight/model directories are large but portable. They can be copied to
another machine or downloaded there with the repository script. Docker named
volumes are engine-internal, machine-specific optimization data and should not
be moved with the model weights. Back up `.env` separately without committing
it.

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
| `qwen3-4b-abliterated-v2` | Full BF16 safetensors | 4,096 | vLLM CPU on port 8001 |

The active model is deliberately uncensored/abliterated. It is larger and
substantially smarter than the 1.5B GPU model, but small enough to retain usable
CPU generation speed. It has no meaningful post-download safety filter. The
downloader excludes any non-safetensors artifacts:

```powershell
.\scripts\download-models.ps1 -Model qwen3-4b-abliterated-v2
```

The separately downloaded `qwen3-8b-heretic` preset is retained for occasional
quality-first use, but is not the active CPU model. Switch to it explicitly with:

```powershell
.\scripts\switch-cpu-model.ps1 -Model qwen3-8b-heretic
```

Switch back to the faster 4B model with:

```powershell
.\scripts\switch-cpu-model.ps1 -Model qwen3-4b-abliterated-v2
```

The 8B full-weight checkpoint used
approximately 17 GiB after runtime overhead and measured about 0.4 tokens/sec
on this i9-11900H, so it is too slow for the default interactive endpoint.

Measured on `xps` with both services loaded:

| Runtime | Model | Startup to health | Generation test | Resident RAM |
| --- | --- | ---: | ---: | ---: |
| GPU | Josiefied Qwen2.5 1.5B AWQ | existing container stayed healthy | 9 output tokens in 9.7 s | 1.6 GiB |
| CPU default | Qwen3 4B abliterated BF16 | 92–102 s from recreation | 9 output tokens in 18.5 s | 11.9 GiB |
| CPU optional | Qwen3 8B Heretic BF16 | about 20 min with compilation | 20 tokens in 47.8 s | 17–18 GiB |

These are single-request, eager-mode measurements, not idealized benchmark
numbers. Prompt length, thermals, Windows load, and request concurrency affect
latency. The CPU route is slower than the small GPU route but returns higher
quality; it is not a low-latency substitute for a modern GPU.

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
a time. The CPU 4B model is loaded separately and does not replace the GPU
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

The CPU service uses 4B BF16 weights, a 4,096-token context, 32-token cache
blocks, a 1 GiB KV-cache reservation, and one active sequence. It reserves one
logical CPU for vLLM's serving framework instead of assigning all threads to
model computation. `--enforce-eager` avoids an 8–10 minute Torch compilation
phase during startup; this trades some theoretical peak throughput for
predictable readiness. These settings assume the 24 GB WSL memory and 6 GB WSL
swap configured on `xps`.

The abliterated repository does not include the Qwen3 chat template in its
`tokenizer_config.json`. Compose therefore mounts the repository's official
Qwen3 template and passes it with `--chat-template`, which is required for
OpenAI-compatible `/v1/chat/completions` requests.

The CPU service defaults `enable_thinking` to false. This avoids spending CPU
tokens on hidden reasoning for ordinary interactive chat and keeps generation
latency predictable. A client can override the template default per request
when explicit thinking mode is desired.

## Add another CPU laptop

Each CPU host runs its own `vllm-cpu` container and owns its own model
directories plus its own compiled-cache volume. Do not bind-mount weights or
caches across the network: model loading would become network I/O bound.

1. Use an x86-64 Linux/WSL Docker host with AVX2 at minimum; AVX-512 is
   recommended. Allocate enough RAM for 7.5 GiB BF16 weights, at least 1 GiB
   KV cache, Python/runtime overhead, and the operating system. The 4B model is
   currently configured for the 24 GiB WSL allocation on `xps`; a smaller
   allocation is possible but should be benchmarked before deployment.
2. Clone this repository and copy `.env.example` to `.env`.
3. Keep only the public configuration in Git. Set the host-specific
   `VLLM_CPU_PORT`, RAM context, and optional `HF_TOKEN` in `.env`.
4. Pull the pinned CPU image and download only the safetensors model:

   ```powershell
   docker pull vllm/vllm-openai-cpu:v0.35.0-x86_64
   .\scripts\download-models.ps1 -Model qwen3-4b-abliterated-v2
   ```

5. On a CPU-only machine, start only the CPU service:

   ```powershell
   docker compose up -d vllm-cpu
   ```

6. Wait for the first load/compile and verify it:

   ```powershell
   docker compose ps
   Invoke-RestMethod http://192.168.88.218:8001/health
   Invoke-RestMethod http://192.168.88.218:8001/v1/models `
     -Headers @{ Authorization = "Bearer $env:VLLM_CPU_API_KEY" }
   ```

7. Keep the CPU port on the Private LAN with Bearer authentication. A
   higher-level gateway such as LiteLLM can route applications to multiple
   hosts after each endpoint is healthy and secured.

The model files are reusable across hosts if copied to the same relative
`models\inference\qwen3-4b-abliterated-v2` path. The `home-llm_vllm-cpu-cache` volume
must be regenerated separately on every host; that cache is tied to the CPU,
image, architecture, model, and vLLM compilation path.

## Test the server

```powershell
Invoke-RestMethod http://xps:8000/v1/models
Invoke-RestMethod http://192.168.88.218:8001/v1/models `
  -Headers @{ Authorization = "Bearer $env:VLLM_CPU_API_KEY" }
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

The CPU service is published on the private LAN at
`http://192.168.88.218:8001` and requires the Bearer token from
`VLLM_CPU_API_KEY`. Do not expose port 8001 through a router.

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
the authenticated direct CPU endpoint remains on port 8001. See
[docs/litellm.md](docs/litellm.md).

## Scripts

| Script | Purpose |
| --- | --- |
| `scripts\up.ps1` | Start the configured Compose services; add `-Gateway` to include LiteLLM. |
| `scripts\health.ps1` | Verify both local vLLM endpoints or selected endpoint overrides. |
| `scripts\download-models.ps1` | Download configured GPU models and the full-weight CPU model. |
| `scripts\switch-model.ps1` | Edit `.env`, recreate vLLM with a named model preset, and wait for health. |
| `scripts\switch-cpu-model.ps1` | Switch the CPU vLLM service between the retained 4B and 8B full-weight presets. |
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

The CPU endpoint is reachable on the private LAN only with
`VLLM_CPU_API_KEY`; unauthenticated requests are rejected. The older GPU
endpoint remains unauthenticated because this change preserves its existing
deployment. Do not expose port 8000 or 8001 through a router, do not use the
Windows Public network profile, and do not expose either model publicly
without a reviewed authentication and access-control policy. Never commit
`.env`.
