defmodule Trysac.LiveviewRealtimeDashboard.Live do
  @moduledoc """
  Shows a `Trysac.LiveviewRealtimeDashboard.Hub` in a Phoenix LiveView.

      defmodule MyAppWeb.MetricsLive do
        use MyAppWeb, :live_view
        alias Trysac.LiveviewRealtimeDashboard.Live

        def mount(_params, _session, socket) do
          {:ok, Live.attach(socket, MyApp.Metrics, "cpu.*")}
        end

        def render(assigns) do
          ~H\"\"\"
          <Live.dashboard id="cpu" board={@dashboard} />
          \"\"\"
        end
      end

  `attach/4` subscribes the LiveView, keeps the latest summary of each series in an assign and subscribes again when
  the hub restarts. `dashboard/1` renders it, and its JavaScript hook acknowledges each frame once the browser has
  painted it. That is what holds the updates back when a browser is slow, so without the hook the page stops after
  `:max_inflight` frames.
  """

  use Phoenix.Component

  alias Phoenix.LiveView
  alias Trysac.LiveviewRealtimeDashboard.Hub
  alias Trysac.LiveviewRealtimeDashboard.Summary

  require Logger

  @retry_ms 1_000
  @ack_event "dashboard:ack"

  @type board :: %{
          name: atom(),
          hub: Hub.hub(),
          pattern: Hub.pattern(),
          series: %{String.t() => Summary.t()},
          connected?: boolean(),
          ref: reference() | nil,
          monitor: reference() | nil,
          epoch: non_neg_integer(),
          seq: non_neg_integer()
        }

  @doc """
  Shows the series of `hub` that match `pattern` in the assign `:dashboard`, or in the one named by the option `:as`.

  Call it in `mount/3`. A LiveView can have several, each with its own `:as`. If the hub is down the page says so and
  tries again every second.
  """
  @spec attach(LiveView.Socket.t(), Hub.hub(), Hub.pattern(), as: atom()) :: LiveView.Socket.t()
  def attach(socket, hub, pattern, opts \\ []) do
    _compiled = Hub.compile_pattern!(pattern)
    name = Keyword.get(opts, :as, :dashboard)

    board = %{
      name: name,
      hub: hub,
      pattern: pattern,
      series: %{},
      connected?: false,
      ref: nil,
      monitor: nil,
      epoch: 0,
      seq: 0
    }

    if LiveView.connected?(socket) do
      socket
      |> LiveView.attach_hook({__MODULE__, name}, :handle_info, &on_info(name, &1, &2))
      |> LiveView.attach_hook({__MODULE__, name}, :handle_event, &on_event(name, &1, &2, &3))
      |> assign(name, connect(board))
    else
      assign(socket, name, preview(board))
    end
  end

  attr :id, :string, required: true, doc: "a DOM id, unique in the page"
  attr :board, :map, required: true, doc: "the assign written by `attach/4`"
  attr :rest, :global
  slot :inner_block, doc: "receives the sorted list of `{series, summary}`; without it, a table is shown"

  @doc """
  Renders a dashboard: a table, or what its inner block says.

      <Live.dashboard :let={series} id="cpu" board={@dashboard}>
        <p :for={{name, summary} <- series}>{name}: {summary.last}</p>
      </Live.dashboard>
  """
  @spec dashboard(map()) :: LiveView.Rendered.t()
  def dashboard(assigns) do
    assigns = assign(assigns, :series, Enum.sort_by(assigns.board.series, &elem(&1, 0)))

    ~H"""
    <div
      id={@id}
      phx-hook="RealtimeDashboard"
      data-name={@board.name}
      data-epoch={@board.epoch}
      data-seq={@board.seq}
      {@rest}
    >
      <p :if={not @board.connected?} role="status">Reconnecting…</p>
      {render_slot(@inner_block, @series)}
      <table :if={@inner_block == []}>
        <thead>
          <tr>
            <th scope="col">Series</th>
            <th scope="col">Last</th>
            <th scope="col">Per minute</th>
            <th scope="col">Min</th>
            <th scope="col">Average</th>
            <th scope="col">Max</th>
          </tr>
        </thead>
        <tbody>
          <tr :for={{name, summary} <- @series} :key={name}>
            <th scope="row">{name}</th>
            <td>{number(summary.last)}</td>
            <td>{number(summary.rate_per_min)}</td>
            <td>{number(summary.min)}</td>
            <td>{number(average(summary))}</td>
            <td>{number(summary.max)}</td>
          </tr>
        </tbody>
      </table>
    </div>
    """
  end

  defp on_info(name, message, socket) do
    case handle(message, socket.assigns[name]) do
      :unknown -> {:cont, socket}
      board -> {:halt, assign(socket, name, board)}
    end
  end

  defp handle({:dashboard_frame, ref, frame}, %{ref: ref} = board) when is_reference(ref) do
    %{board | series: Map.merge(board.series, frame.changes), seq: frame.seq}
  end

  defp handle({:DOWN, monitor, :process, _pid, _reason}, %{monitor: monitor} = board) when is_reference(monitor) do
    retry(board)
  end

  defp handle({__MODULE__, :connect, name}, %{name: name} = board), do: connect(board)
  defp handle(_message, _board), do: :unknown

  defp on_event(name, @ack_event, %{"name" => target, "seq" => seq}, socket) do
    board = socket.assigns[name]

    cond do
      target != Atom.to_string(name) ->
        {:cont, socket}

      board.connected? and is_integer(seq) and seq in 1..board.seq//1 ->
        _result = safely(fn -> Hub.ack(board.hub, board.ref, seq) end)
        {:halt, socket}

      true ->
        {:halt, socket}
    end
  end

  defp on_event(_name, _event, _params, socket), do: {:cont, socket}

  # The subscription comes before the snapshot, so no update falls between the two.
  defp connect(board) do
    with target when target != nil <- GenServer.whereis(board.hub),
         monitor = Process.monitor(target),
         {:ok, ref} <- subscribe(board, monitor),
         {:ok, series} <- safely(fn -> matching(board) end) do
      %{board | connected?: true, ref: ref, monitor: monitor, series: series, seq: 0, epoch: board.epoch + 1}
    else
      _unavailable -> retry(board)
    end
  end

  defp subscribe(board, monitor) do
    case safely(fn -> Hub.subscribe(board.hub, board.pattern) end) do
      {:ok, {:ok, ref}} ->
        {:ok, ref}

      {:ok, {:error, error}} ->
        Process.demonitor(monitor, [:flush])
        Logger.warning("dashboard not subscribed: #{Exception.message(error)}")
        :error

      :error ->
        Process.demonitor(monitor, [:flush])
        :error
    end
  end

  defp retry(board) do
    _timer = Process.send_after(self(), {__MODULE__, :connect, board.name}, @retry_ms)
    %{board | connected?: false, ref: nil, monitor: nil}
  end

  defp preview(board) do
    case safely(fn -> matching(board) end) do
      {:ok, series} -> %{board | connected?: true, series: series}
      :error -> board
    end
  end

  defp matching(board) do
    compiled = Hub.compile_pattern!(board.pattern)
    Map.filter(Hub.snapshot(board.hub), fn {series, _summary} -> Hub.pattern_matches?(compiled, series) end)
  end

  # A call to a hub that is not there exits; the caller of this module is a page that must survive it.
  @spec safely((-> result)) :: {:ok, result} | :error when result: term()
  defp safely(call) do
    {:ok, call.()}
  catch
    :exit, _reason -> :error
  end

  defp average(%Summary{count: 0}), do: nil
  defp average(%Summary{count: count, sum: sum}), do: sum / count

  defp number(nil), do: "–"
  defp number(value) when is_integer(value), do: Integer.to_string(value)
  defp number(value), do: :erlang.float_to_binary(value, [:compact, decimals: 2])
end
