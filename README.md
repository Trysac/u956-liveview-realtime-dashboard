# trysac_liveview_realtime_dashboard

Real-time dashboards for Phoenix LiveView: a hub folds metric updates into rolling windows and sends each page one frame per tick, and holds them back while its browser is slow.

## Why not just use Phoenix PubSub?

A live dashboard that pushes every metric update straight to each viewer floods browsers and server mailboxes once updates reach thousands per minute. A single slow viewer makes the server's memory grow without limit. `Trysac.LiveviewRealtimeDashboard` aggregates updates into rolling bucketed windows, sends each viewer at most one `%Frame{}` of changed series per tick, and holds back frames when a viewer has reached `max_inflight` unacknowledged frames.

## Installation

The package is not on Hex yet. Depend on the repository in `mix.exs`:

```elixir
def deps do
  [{:trysac_liveview_realtime_dashboard, git: "https://github.com/Trysac/u956-liveview-realtime-dashboard.git"}]
end
```

## Usage in Phoenix

Start a hub in your supervision tree and publish from anywhere:

```elixir
children = [{Trysac.LiveviewRealtimeDashboard.Hub, name: MyApp.Metrics}, MyAppWeb.Endpoint]

Trysac.LiveviewRealtimeDashboard.Hub.publish(MyApp.Metrics, "cpu.host1", 42.5)
```

Show it in a LiveView:

```elixir
alias Trysac.LiveviewRealtimeDashboard.Live

def mount(_params, _session, socket), do: {:ok, Live.attach(socket, MyApp.Metrics, "cpu.*")}

def render(assigns) do
  ~H"""
  <Live.dashboard id="cpu" board={@dashboard} />
  """
end
```

Add the hook in `assets/js/app.js`. It tells the server that the browser has painted a frame; without it the page stops
after three:

```js
import {RealtimeDashboard} from "trysac_liveview_realtime_dashboard"
const liveSocket = new LiveSocket("/live", Socket, {hooks: {RealtimeDashboard}, params: {_csrf_token: csrfToken}})
```

The table can be replaced with your own markup, and a page can have several dashboards (`as: :memory`):

```elixir
<Live.dashboard :let={series} id="cpu" board={@dashboard}>
  <p :for={{name, summary} <- series}>{name}: {summary.last}</p>
</Live.dashboard>
```

To see it with made-up metrics, run `elixir examples/demo.exs` and open <http://localhost:4000>.

## Usage without Phoenix

```elixir
alias Trysac.LiveviewRealtimeDashboard.Hub

{:ok, hub} = Hub.start_link(auto_tick: false, window_ms: 60_000, bucket_ms: 1_000)
{:ok, ref} = Hub.subscribe(hub, "cpu.*")
:ok = Hub.publish(hub, "cpu.host1", 42.5, 1_000)
:ok = Hub.flush(hub, 1_000)
receive do
  {:dashboard_frame, ^ref, frame} -> Hub.ack(hub, ref, frame.seq)
end
```

## API Summary

- `Live.attach(socket, hub, pattern, as: :dashboard)`: Subscribes a LiveView and keeps the series in an assign.
- `Live.dashboard/1`: Component that renders them.
- `Window.new(window_ms, bucket_ms)`: Creates a rolling window.
- `Window.add(window, ts_ms, value)`: Adds data points.
- `Window.summary(window, now_ms)`: Returns `%Summary{count, sum, min, max, last, rate_per_min}`.
- `Hub.start_link(opts)`: Starts the hub process.
- `Hub.publish(hub, series, value, ts_ms)`: Publishes a metric update.
- `Hub.subscribe(hub, pattern, pid)`: Subscribes to metric patterns (`"*"` or `"prefix.*"`).
- `Hub.flush(hub, now_ms)`: Triggers a manual frame push.
- `Hub.ack(hub, ref, seq)`: Acknowledges a specific frame to release flow control.

Errors (raised as `Trysac.LiveviewRealtimeDashboard.Error`): `:invalid_series`, `:invalid_value`, `:invalid_option`, `:series_limit`, `:subscriber_limit`, `:unknown_subscription`.

## Limits

- A hub lives in one node and keeps its windows in memory: a restart empties them. The nodes of a cluster can publish to
  the same hub with `{MyApp.Metrics, node}` as its name.
- A series is never forgotten, and each one counts towards `max_series` (1,000). Do not put user or request ids in names.
- There are no percentiles, charts or history beyond the window.

## Security

See [docs/SECURITY.md](docs/SECURITY.md).
