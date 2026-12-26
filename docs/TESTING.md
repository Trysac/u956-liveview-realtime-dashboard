# Testing

## Testing Suite

Tests are located in `test/trysac/liveview_realtime_dashboard/` and cover:

- `hub_test.exs`: Core flows: 10,000 updates throughput, flow control (max_inflight), subscription patterns (`*`, `prefix.*`), process monitor cleanup, late update rejection, and error handling (input truncation and error codes).
- `properties_test.exs`: Property-based tests verifying `Window.summary` logic invariants (matching direct filtering of samples).
- `window_test.exs`: Unit tests for rolling window logic, summary calculations (empty vs non-empty, rate calculations), and configuration validation.

- `live_test.exs`: The LiveView inside a Phoenix endpoint (`test/support/host_app.exs`): first render, frames, acknowledgements true and false, a series that stops and a hub that restarts.

The JavaScript hook has no automatic tests. On 2026-12-26 it was run by hand in Chromium with `examples/demo.exs`, 50
series updated about 160 times per second each: 49 frames in 5 seconds, 3 frames in the 4 seconds without
acknowledgements, and 29 in the 3 seconds after they came back.

## Strategy

All tests are deterministic: they rely on `auto_tick: false`, explicit `flush` timestamps, and no real-time sleeping. The suite uses `ExUnit.Case` with `async: true`. Property tests utilize `ExUnitProperties` for input generation. Failures are reproducible via the seed printed by `mix test` using `mix test --seed <n>`.
