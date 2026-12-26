# Operations runbook

## Start and inspect

```powershell
.\scripts\up.ps1
docker compose ps
docker compose logs --tail 100 -f vllm
docker compose logs --tail 100 -f vllm-cpu
```

To explicitly start both models without the optional LiteLLM profile, run:

```powershell
docker compose up -d vllm vllm-cpu
```

The Docker restart policy returns both vLLM services after Docker Desktop or
Windows restarts. The CPU service is not immediately ready: loading 7.5 GiB of
BF16 weights through the Windows bind mount can take several minutes. Wait for
both health states to become `healthy`.

`restart: unless-stopped` restarts an existing container without recreating
it. A container recreation reloads the same model files and named cache
volumes, but vLLM may still compile again if the cached artifact is
incompatible with the model, CPU, image, or current compilation settings.

## Stop

```powershell
docker compose stop
```

`stop` preserves containers and the Hugging Face cache. Explicitly stopped
containers do not restart, which is the meaning of `unless-stopped`.

To remove containers while preserving model files:

```powershell
docker compose down
```

The visible `models` bind mount is not deleted by `docker compose down -v`.
Avoid `down -v` during routine work because it also removes the named
`vllm-cache` and `vllm-cpu-cache` volumes. Those volumes retain compiled graphs
and model metadata that make restarts and container recreation faster.

Inspect the host-visible and Docker-persistent stores separately:

```powershell
Get-ChildItem .\models\inference
docker volume inspect home-llm_vllm-cache
docker volume inspect home-llm_vllm-cpu-cache
docker exec vllm-cpu du -sh /root/.cache/vllm
```

## Model cache and switching

Pre-download every repository configured in `scripts\download-models.ps1`.
Files are stored in dedicated `models\inference\<preset>` directories and the
parent `models` directory is bind-mounted into Docker at `/models`:

```powershell
.\scripts\download-models.ps1
```

To download only the full-weight uncensored CPU model, while excluding the
GGUF files in that repository:

```powershell
.\scripts\download-models.ps1 -Model qwen3-4b-abliterated-v2
```

Use the named preset that selects the repository, tokenizer, context limit, and
GPU-memory budget together:

```powershell
.\scripts\switch-model.ps1 -Model coder-abliterated-1.5b
```

The switch script edits only the ignored `.env`, recreates `vllm`, waits for the
health check, and verifies the OpenAI model endpoint. Do not edit the running
container directly. Inspect all cached Hugging Face repositories with:

```powershell
docker compose run --rm --no-deps --entrypoint huggingface-cli vllm scan-cache
```

Switch only the CPU service between the faster 4B default and the retained 8B
quality-first preset:

```powershell
.\scripts\switch-cpu-model.ps1 -Model qwen3-4b-abliterated-v2
.\scripts\switch-cpu-model.ps1 -Model qwen3-8b-heretic
```

This changes only `VLLM_CPU_MODEL` and `VLLM_CPU_TOKENIZER` in the ignored
`.env`; downloaded weights for the other preset remain on disk.

If a model runs out of VRAM, switch to a smaller preset. A stopped model remains
on disk and has no GPU allocation.

## Upgrade safely

1. Record the current image and model response:

   ```powershell
   docker inspect vllm --format "{{.Config.Image}}"
   Invoke-RestMethod http://127.0.0.1:8000/version
   ```

2. Change the image tag in `.env` one version at a time.
3. Check release compatibility with the installed NVIDIA driver and model.
4. Pull, recreate, and health-check:

   ```powershell
   .\scripts\upgrade.ps1
   ```

5. Record the test in the change request or commit message.

### Roll back

Set `VLLM_IMAGE` in `.env` to the previous known-good tag and run
`.\scripts\upgrade.ps1` again. Downloaded model files remain in the named
`models` directory.

## Common diagnostics

```powershell
docker compose ps
docker compose logs --tail 200 vllm
nvidia-smi
curl.exe --noproxy "*" http://127.0.0.1:8000/health
curl.exe --noproxy "*" http://192.168.88.218:8000/v1/models
docker stats --no-stream vllm
```

Interpret the results in this order:

1. GPU visible in `nvidia-smi`.
2. Containers running.
3. GPU localhost endpoint healthy on 8000.
4. CPU localhost endpoint healthy on 8001.
5. GPU LAN address healthy where required.
6. Client behavior.

This ordering identifies the responsible layer instead of treating every
failure as “networking.”

## Back up configuration

Git is the source of truth for Compose, scripts, and documentation. The
Hugging Face cache is reproducible and does not need a Git backup. Protect `.env`
separately as a secret; do not commit it.

When reproducing the stack on another CPU laptop, copy or re-download
`models\inference` and `models\huggingface`; do not copy the named Docker cache
volumes. Let each host build its own host-specific vLLM cache.
