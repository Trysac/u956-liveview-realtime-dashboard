# A dashboard of made-up metrics at http://localhost:4000: `elixir examples/demo.exs`
Mix.install([{:bandit, "~> 1.8"}, {:jason, "~> 1.4"}, {:trysac_liveview_realtime_dashboard, path: Path.expand("..", __DIR__)}])

defmodule Demo.Live do
  use Phoenix.LiveView
  alias Trysac.LiveviewRealtimeDashboard.Live

  def mount(_params, _session, socket), do: {:ok, Live.attach(socket, Demo.Hub, "cpu.*")}

  def render(assigns) do
    ~H"""
    <h1>CPU</h1>
    <Live.dashboard id="cpu" board={@dashboard} />
    """
  end
end

defmodule Demo.Layout do
  use Phoenix.Component

  def root(assigns) do
    ~H"""
    <!DOCTYPE html>
    <html lang="en">
      <head>
        <title>Demo</title>
        <meta name="csrf-token" content={Plug.CSRFProtection.get_csrf_token()} />
        <script type="importmap">
          {"imports": {"phoenix": "/phoenix/phoenix.mjs", "phoenix_live_view": "/live_view/phoenix_live_view.esm.js",
                       "dashboard": "/dashboard/realtime_dashboard.js"}}
        </script>
        <script type="module">
          import {Socket} from "phoenix"
          import {LiveSocket} from "phoenix_live_view"
          import {RealtimeDashboard} from "dashboard"
          const token = document.querySelector("meta[name=csrf-token]").content
          window.liveSocket = new LiveSocket("/live", Socket, {hooks: {RealtimeDashboard}, params: {_csrf_token: token}})
          window.liveSocket.connect()
        </script>
      </head>
      <body>{@inner_content}</body>
    </html>
    """
  end
end

defmodule Demo.Router do
  use Phoenix.Router
  import Phoenix.LiveView.Router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :put_root_layout, html: {Demo.Layout, :root}
    plug :protect_from_forgery
  end

  scope "/" do
    pipe_through :browser
    live "/", Demo.Live
  end
end

defmodule Demo.Endpoint do
  use Phoenix.Endpoint, otp_app: :demo
  @session [store: :cookie, key: "_demo", signing_salt: "demo-session"]
  socket "/live", Phoenix.LiveView.Socket, websocket: [connect_info: [session: @session]]
  plug Plug.Static, at: "/phoenix", from: {:phoenix, "priv/static"}
  plug Plug.Static, at: "/live_view", from: {:phoenix_live_view, "priv/static"}
  plug Plug.Static, at: "/dashboard", from: {:trysac_liveview_realtime_dashboard, "priv/static"}
  plug Plug.Session, @session
  plug Demo.Router
end

Application.put_env(:demo, Demo.Endpoint,
  adapter: Bandit.PhoenixAdapter,
  http: [port: String.to_integer(System.get_env("PORT", "4000"))],
  secret_key_base: Base.encode64(:crypto.strong_rand_bytes(48)),
  live_view: [signing_salt: "demo-live-view"],
  server: true
)

children = [{Trysac.LiveviewRealtimeDashboard.Hub, name: Demo.Hub}, Demo.Endpoint]
{:ok, _pid} = Supervisor.start_link(children, strategy: :one_for_one)

fn ->
  for host <- 1..50, do: Trysac.LiveviewRealtimeDashboard.Hub.publish(Demo.Hub, "cpu.host#{host}", :rand.uniform(100))
  Process.sleep(5)
end
|> Stream.repeatedly()
|> Stream.run()
