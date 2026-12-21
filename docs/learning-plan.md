# DevOps learning plan

This repository is designed to become a portfolio rather than just a personal
service. Keep changes small, measured, and reviewable.

## Phase 1: operation

- Document startup, shutdown, health checks, and rollback.
- Add a smoke test that checks `/health`, `/v1/models`, and one small request.
- Capture one successful and one failed startup in the incident log.

Evidence: commands, screenshots, latency, and a clear runbook.

## Phase 2: performance

- Benchmark context lengths and concurrency.
- Enable prefix caching only after recording a baseline.
- Plot time to first token, output throughput, and peak GPU memory.
- Explain where each result comes from.

Evidence: repeatable benchmark script and a short performance report.

## Phase 3: gateway

- Put LiteLLM in front of vLLM.
- Add authentication, rate limits, retries, and timeouts.
- Test a deliberate vLLM outage and verify the expected gateway failure.
- Add request IDs and structured logs.

Evidence: integration tests and a request-flow diagram.

## Phase 4: delivery

- Add CI for Compose validation and secret scanning.
- Pin images by digest for production-like reproducibility.
- Create a deployment that can roll back automatically on failed health.
- Add a dependency-update cadence and a documented support policy.

Interview themes:

- containers and GPU scheduling;
- OpenAI-compatible APIs;
- latency versus throughput;
- KV cache and continuous batching;
- configuration and secret management;
- observability, SLOs, rollback, and incident response.
