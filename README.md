# Home LLM

Reproducible configuration for the local GPU-backed LLM server on the Windows 11
host `xps`.

## Current installation

The live server was inventoried before this repository was created:

| Component | Value |
| --- | --- |
| Host | Windows 11, WSL2, Docker Desktop |
| GPU | NVIDIA GeForce RTX 3050 Laptop GPU, 4 GiB |
| vLLM image | `vllm/vllm-openai:v0.11.0` |
| Model | `Qwen/Qwen3-0.6B` |
| Context limit | 4,096 tokens |
| GPU memory allocation | 70% of visible GPU memory |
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
  model = "Qwen/Qwen3-0.6B"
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
