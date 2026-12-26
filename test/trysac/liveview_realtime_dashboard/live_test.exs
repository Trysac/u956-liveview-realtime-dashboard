defmodule Trysac.LiveviewRealtimeDashboard.LiveTest do
  use ExUnit.Case, async: true

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest

  alias Trysac.LiveviewRealtimeDashboard.Error
  alias Trysac.LiveviewRealtimeDashboard.Hub
  alias Trysac.LiveviewRealtimeDashboard.Live

  @endpoint HostApp.Endpoint

  setup context do
    hub = context.test
    start_supervised!({Hub, name: hub, auto_tick: false, clock: fn -> 0 end})
    %{hub: hub}
  end

  defp open(hub), do: live_isolated(build_conn(), HostApp.MetricsLive, session: %{"hub" => Atom.to_string(hub)})

  # One text per row, with the cells separated by spaces.
  defp rows(view) do
    for row <- view |> render() |> LazyHTML.from_fragment() |> LazyHTML.query("#cpu tbody tr") do
      row |> LazyHTML.query("th, td") |> Enum.map_join(" ", &LazyHTML.text/1)
    end
  end

  defp ack(view, params), do: render_hook(element(view, "#cpu"), "dashboard:ack", params)

  test "the first response has the values, before any JavaScript", %{hub: hub} do
    :ok = Hub.publish(hub, "cpu.host1", 40, 0)
    :ok = Hub.publish(hub, "mem", 7, 0)
    {:ok, _view, html} = open(hub)
    assert html =~ "cpu.host1"
    assert html =~ "mem is 7"
    refute html =~ "Reconnecting"
  end

  test "each frame updates its own series and nothing else", %{hub: hub} do
    {:ok, view, _html} = open(hub)
    assert rows(view) == []

    for {series, value} <- [{"cpu.b", 1}, {"cpu.a", 2}, {"cpu.a", 5}, {"disk", 9}],
        do: Hub.publish(hub, series, value, 0)

    :ok = Hub.flush(hub, 0)
    assert rows(view) == ["cpu.a 5 2.0 2 3.5 5", "cpu.b 1 1.0 1 1.0 1"]
    refute render(view) =~ "disk"
  end

  test "a browser that does not acknowledge gets three frames, and one with the rest when it does", %{hub: hub} do
    {:ok, view, _html} = open(hub)

    for value <- 1..10 do
      :ok = Hub.publish(hub, "cpu.a", value, 0)
      :ok = Hub.flush(hub, 0)
    end

    assert rows(view) == ["cpu.a 3 3.0 1 2.0 3"]
    ack(view, %{"name" => "dashboard", "seq" => 3})
    :ok = Hub.flush(hub, 0)
    assert rows(view) == ["cpu.a 10 10.0 1 5.5 10"]
  end

  test "false acknowledgements change nothing", %{hub: hub} do
    {:ok, view, _html} = open(hub)

    for value <- 1..4 do
      :ok = Hub.publish(hub, "cpu.a", value, 0)
      :ok = Hub.flush(hub, 0)
    end

    for seq <- [0, -1, 99, "3", nil], do: ack(view, %{"name" => "dashboard", "seq" => seq})
    ack(view, %{"name" => "memory", "seq" => 1})
    :ok = Hub.flush(hub, 0)
    assert rows(view) == ["cpu.a 3 3.0 1 2.0 3"]
  end

  test "a series that stops receiving updates goes down to zero on the page", %{hub: hub} do
    {:ok, view, _html} = open(hub)
    :ok = Hub.publish(hub, "cpu.a", 4, 0)
    :ok = Hub.flush(hub, 0)
    :ok = Hub.flush(hub, 60_000)
    assert rows(view) == ["cpu.a 4 0.0 – – –"]
  end

  test "it subscribes again when the hub restarts", %{hub: hub} do
    {:ok, view, _html} = open(hub)
    :ok = stop_supervised(Hub)
    assert render(view) =~ "Reconnecting"
    send(view.pid, {Live, :connect, :dashboard})
    assert render(view) =~ "Reconnecting"

    start_supervised!({Hub, name: hub, auto_tick: false, clock: fn -> 0 end})
    for name <- [:dashboard, :memory], do: send(view.pid, {Live, :connect, name})
    refute render(view) =~ "Reconnecting"
    :ok = Hub.publish(hub, "cpu.a", 1, 0)
    :ok = Hub.flush(hub, 0)
    assert rows(view) == ["cpu.a 1 1.0 1 1.0 1"]
  end

  test "it says so when the hub is full" do
    start_supervised!({Hub, name: :full_hub, max_subscribers: 1}, id: :full)

    log =
      ExUnit.CaptureLog.capture_log(fn ->
        {:ok, view, _html} = open(:full_hub)
        assert render(view) =~ "Reconnecting"
      end)

    assert log =~ "max_subscribers limit (1) reached"
  end

  test "a wrong pattern fails when the page is mounted" do
    assert_raise Error, fn -> Live.attach(%Phoenix.LiveView.Socket{}, :any, "CPU *") end
  end
end
