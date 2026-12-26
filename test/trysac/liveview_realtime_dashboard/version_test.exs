defmodule Trysac.LiveviewRealtimeDashboard.VersionTest do
  use ExUnit.Case, async: true

  test "exposes a semantic version" do
    assert Trysac.LiveviewRealtimeDashboard.version() =~ ~r/\A\d+\.\d+\.\d+\z/
  end
end
