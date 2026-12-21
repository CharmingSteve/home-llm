# LiteLLM learning and rollout

vLLM owns model execution. LiteLLM should sit in front of it when the
application benefits from a gateway:

```text
application -> LiteLLM:4000 -> vLLM:8000 -> GPU
```

Use LiteLLM for:

- stable application-facing model aliases;
- routing or fallbacks across providers;
- virtual API keys and budget controls;
- retry, timeout, and rate-limit policy;
- consistent OpenAI-compatible request shapes.

Keep vLLM focused on inference and GPU scheduling.

## Safe staged rollout

1. Run LiteLLM on loopback with `.\scripts\up.ps1 -Gateway`.
2. Set a strong `LITELLM_MASTER_KEY` in `.env`.
3. Send the same request through ports 8000 and 4000 and compare behavior.
4. Add timeout, retry, and rate-limit policy deliberately.
5. Expose port 4000 to the Private LAN only after authentication is tested.
6. Leave port 8000 private to trusted infrastructure where practical.

An example LiteLLM request:

```powershell
$headers = @{ Authorization = "Bearer $env:LITELLM_MASTER_KEY" }
$body = @{
  model = "home-qwen"
  messages = @(@{ role = "user"; content = "Hello from LiteLLM" })
} | ConvertTo-Json -Depth 4

Invoke-RestMethod http://127.0.0.1:4000/v1/chat/completions `
  -Method Post -Headers $headers -ContentType "application/json" -Body $body
```

Do not use fallback routes as a substitute for monitoring: a fallback can turn a
local GPU failure into unexpected paid cloud usage.
