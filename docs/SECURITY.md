# Security notes

## Threat model

The library `trysac_liveview_realtime_dashboard` does no I/O of its own: it receives numbers from the application and shows them in its pages.

### Defended

- **Hostile Inputs**: The library guards public entry points (`publish`, `subscribe`, `start_link`) by validating inputs against constraints (e.g., regex `~r/^[a-z0-9_.:-]{1,128}$/` for series names). Inputs exceeding 200 characters in error messages are truncated to prevent denial-of-service via memory allocation in error reporting.
- **Uncontrolled Subscriber Memory**: Subscribers with `max_inflight` frames pending do not queue multiple frames. The hub tracks a `MapSet` of `pending_series` names only, capping memory growth relative to `max_series`.
- **False acknowledgements**: The browser sends them, so they are checked: one for a frame that was not sent, or for another dashboard, is ignored. Lying only affects the page that lies.
- **Process Leaks**: The hub monitors subscriber processes; exit of the subscriber process automatically triggers cleanup of subscriptions.

### Not defended

- **Who sees a page**: `Live.attach/4` shows the series that its pattern matches to whoever opens the page. Check the permission in `mount/3` or in a `live_session`, and do not take the pattern from the visitor.
- **Caller Privilege**: The hub trusts the PID passed to `subscribe` and the caller of `publish`; it does not implement access control or authentication.
- **Resource Exhaustion (Memory)**: While per-subscriber memory is capped, the total number of series and subscribers is finite but configurable; misconfiguration (e.g., arbitrarily high limits) is the responsibility of the operator.

## Vulnerabilities

Report vulnerabilities via standard package management security channels; see `mix hex.audit` and `mix deps.audit`.
