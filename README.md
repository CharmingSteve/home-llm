# Home LLM

Reproducible configuration for the local GPU-backed LLM server on the Windows 11
host `xps`.

## Current installation

The live server was inventoried before this repository was created:

| Component | Value |
| --- | --- |
| Host | Windows 11, WSL2, Docker Desktop |
| GPU | NVIDIA GeForce RTX 3050 Laptop GPU, 4 GiB |
| vLLM image | `vllm/vllm-openai:v0.35.0-x86_64-zstd` |
| Model | Qwen2.5 Coder 1.5B Instruct Abliterated AWQ |
| Context limit | 2,048 tokens |
| GPU memory allocation | 75% of visible GPU memory |
| API | OpenAI-compatible HTTP at port 8000 |
| LAN address | `http://192.168.88.218:8000` |
| Restart behavior | `unless-stopped` |

The original container used a Hugging Face cache bind-mounted from
`/home/steve/.cache/huggingface`. The Compose project uses a named Docker volume
so a future deployment does not depend on a particular WSL username. The
currently running container is not modified merely by adding this repository.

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

4. Start vLLM:

   ```powershell
   .\scripts\up.ps1
   ```

The model may take several minutes to download and load on first startup.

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
| `qwen3-heretic-4b` | AWQ | 512 | Fails: no KV-cache memory |
| `coder-abliterated-0.5b` | AWQ | 2,048 | Passes |
| `default-0.6b` | BF16 | 4,096 | Passes |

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
a time.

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

## Test the server

```powershell
Invoke-RestMethod http://xps:8000/v1/models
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

## LiteLLM

LiteLLM is an optional gateway in front of vLLM. It adds a stable application
endpoint and is where model aliases, provider routing, virtual keys, retry
policy, budgets, and observability can be added later.

Start it with:

```powershell
.\scripts\up.ps1 -Gateway
```

Its port is deliberately bound to `127.0.0.1:4000` until authentication is
configured. See [docs/litellm.md](docs/litellm.md).

## Scripts

| Script | Purpose |
| --- | --- |
| `scripts\up.ps1` | Start the configured Compose services; add `-Gateway` to include LiteLLM. |
| `scripts\health.ps1` | Verify the local or selected LAN model endpoint and list served models. |
| `scripts\download-models.ps1` | Download all verified AWQ models, or one selected with `-Model`. |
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

The current vLLM endpoint does not require an API key and is reachable on the
private LAN. Do not expose port 8000 through a router or make the Windows
network profile Public unless the endpoint has been authenticated and
documented. Never commit `.env`.
