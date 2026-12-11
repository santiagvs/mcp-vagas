defmodule VagasMcp.StdioTest do
  use ExUnit.Case, async: false

  @tag timeout: 30_000
  test "answers an independent MCP client over real stdio and exits on EOF" do
    {output, code} =
      System.cmd("python3", ["-B", "test/support/stdio_probe.py"], stderr_to_stdout: true)

    assert code == 0, output
    assert %{"protocol" => "2026-07-28", "mode" => "simulated"} = JSON.decode!(output)
  end

  @tag timeout: 30_000
  test "reports an unavailable guard and does not fall back to fake results in live mode" do
    {output, code} =
      System.cmd("python3", ["-B", "test/support/stdio_probe.py", "--live-no-guard"],
        stderr_to_stdout: true
      )

    assert code == 0, output

    assert %{"mode" => "live", "guard" => "unavailable", "checks" => [local, international]} =
             JSON.decode!(output)

    assert ["greenhouse", "c6bank"] in local["boards"]
    assert ["ashby", "ascertain"] in international["boards"]
  end
end
