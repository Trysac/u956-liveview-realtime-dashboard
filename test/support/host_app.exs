defmodule HostApp.MetricsLive do
  use Phoenix.LiveView

  alias Trysac.LiveviewRealtimeDashboard.Live

  @impl true
  def mount(_params, session, socket) do
    hub = String.to_existing_atom(session["hub"])
    {:ok, socket |> Live.attach(hub, "cpu.*") |> Live.attach(hub, "mem", as: :memory)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Live.dashboard id="cpu" board={@dashboard} class="wide" />
    <Live.dashboard :let={series} id="memory" board={@memory}>
      <p :for={{name, summary} <- series}>{name} is {summary.last}</p>
    </Live.dashboard>
    """
  end
end

defmodule HostApp.Endpoint do
  use Phoenix.Endpoint, otp_app: :trysac_liveview_realtime_dashboard

  socket "/live", Phoenix.LiveView.Socket
end

Application.put_env(:trysac_liveview_realtime_dashboard, HostApp.Endpoint,
  secret_key_base: String.duplicate("0", 64),
  live_view: [signing_salt: "dashboard"],
  render_errors: [formats: []],
  server: false
)

{:ok, _pid} = Supervisor.start_link([HostApp.Endpoint], strategy: :one_for_one)
