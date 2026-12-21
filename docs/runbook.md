# Operations runbook

## Start and inspect

```powershell
.\scripts\up.ps1
docker compose ps
docker compose logs --tail 100 -f vllm
```

The Docker restart policy returns vLLM after Docker Desktop or Windows restarts.
The service is not immediately ready: wait for its health state to become
`healthy`.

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
Avoid `down -v` during routine work anyway because it removes any unrelated
Compose-managed volumes.

## Model cache and switching

Pre-download every repository configured in `scripts\download-models.ps1`.
Files are stored in dedicated `models\inference\<preset>` directories and the
parent `models` directory is bind-mounted into Docker at `/models`:

```powershell
.\scripts\download-models.ps1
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
volume.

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
2. Container running.
3. Localhost endpoint healthy.
4. LAN address healthy.
5. Client behavior.

This ordering identifies the responsible layer instead of treating every
failure as “networking.”

## Back up configuration

Git is the source of truth for Compose, scripts, and documentation. The
Hugging Face cache is reproducible and does not need a Git backup. Protect `.env`
separately as a secret; do not commit it.
