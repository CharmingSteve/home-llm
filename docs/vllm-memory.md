# vLLM memory and caching on a 4 GiB GPU

`Qwen/Qwen3-0.6B` fits because the model parameters are small, but GPU memory is
used by several competing areas:

1. Model weights.
2. CUDA workspaces and runtime overhead.
3. KV cache for active prompt and response tokens.
4. Temporary activation memory.

## The current settings

`--gpu-memory-utilization 0.70` reserves approximately 70% of the 4 GiB GPU for
vLLM. `--max-model-len 4096` caps the longest sequence. `--enforce-eager`
reduces compilation variability at the cost of some possible throughput.

These are safe learning defaults, not universal tuning recommendations.

## What people often call “paging”

vLLM stores key/value tensors in block-oriented **paged KV cache** allocation.
PagedAttention maps logical token blocks to physical GPU-memory blocks, avoiding
the need for one contiguous reservation per request. It reduces fragmentation
and enables higher concurrency.

The scheduler admits work according to available token and KV blocks. If a long
request cannot fit, it waits or work is preempted depending on scheduler state.
Model weights are generally not paged out by the normal vLLM server path.

Useful investigations:

```powershell
nvidia-smi -l 2
docker compose logs --tail 200 -f vllm
```

When testing concurrency, measure GPU memory, time to first token, tokens per
second, and failures together. One metric alone is misleading.

## Prefix caching

Prefix caching reuses already-computed KV blocks when multiple requests share
the same initial tokens, such as a stable system prompt. Enable it only when the
workload has repeated prefixes, then benchmark it:

```yaml
command:
  - --enable-prefix-caching
```

Expected benefits depend on prompt structure. A cache hit avoids useful
computation; retaining unrelated KV data only consumes memory.

## A repeatable tuning experiment

Keep the image and model fixed. Change one setting at a time:

1. Context length: 1,024, 2,048, and 4,096.
2. GPU memory utilization: 0.60, 0.65, 0.70.
3. Concurrent requests: 1, 2, 4, 8.
4. Prefix caching: off versus on.

For each case, record:

- startup success;
- peak GPU memory;
- time to first token;
- output tokens per second;
- p50/p95 latency;
- queue waits or out-of-memory errors.

Do not start by increasing GPU memory to 0.90. Windows and display tasks may
share the GPU, and leaving no error margin can turn a transient spike into an
OOM failure.

## CPU and swap terminology

vLLM's KV cache and Tensor Parallel configurations are release- and
hardware-dependent. Some capacity and CPU offload options may exist in a newer
version, but they are not interchangeable with operating-system paging. Read
the release notes and command help for the exact pinned image:

```powershell
docker run --rm vllm/vllm-openai:v0.35.0-x86_64-zstd --help
```

Prefer reducing context length, quantizing the model, or selecting a smaller
model over relying on OS swap for inference latency.

## CPU 4B service

The CPU service loads
`huihui-ai/Huihui-Qwen3-4B-abliterated-v2` as full BF16 safetensors.
The weights use approximately 7.5 GiB before Python, runtime, KV-cache, and
container overhead. The 24 GB WSL allocation currently configured on `xps`
provides comfortable headroom alongside the GPU service.

The downloaded 8B Heretic checkpoint remains available at
`qwen3-8b-heretic`, but its measured interactive generation rate on this host
was about 0.4 tokens/sec. It is retained as an optional quality comparison, not
the default CPU preset.

The initial CPU settings reserve:

- one GiB for KV cache;
- one active sequence;
- 4,096 tokens of maximum context;
- 32-token cache blocks;
- one logical CPU for the serving framework.

The model remains resident in RAM because vLLM does not normally page model
weights to swap. Swap is an operating-system safety margin, not a performance
feature. If the CPU container repeatedly swaps or generation is too slow,
reduce `VLLM_CPU_MAX_MODEL_LEN`, stop the GPU service when it is not needed, or
select a smaller full-weight model.
