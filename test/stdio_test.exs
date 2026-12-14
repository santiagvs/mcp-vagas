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
  test "returns an incomplete refresh before the transport timeout" do
    {output, code} =
      System.cmd("python3", ["-B", "test/support/stdio_probe.py", "--offline-deadline"],
        stderr_to_stdout: true
      )

    assert code == 0, output

    assert %{"mode" => "fixture", "coverage_partial" => true, "attempted" => 2} =
             JSON.decode!(output)
  end

  @tag timeout: 30_000
  test "reports guarded Gupy metadata through stdio with a simulated upstream" do
    {output, code} =
      System.cmd("python3", ["-B", "test/support/stdio_probe.py", "--offline-gupy"],
        stderr_to_stdout: true
      )

    assert code == 0, output

    assert %{
             "mode" => "fixture",
             "provider" => "gupy",
             "recent" => 0,
             "undated" => 1,
             "get_job_checked" => true,
             "diagnostics" => %{"requests_attempted_this_call" => 3}
           } = JSON.decode!(output)
  end

  @tag timeout: 30_000
  test "preserves redacted pilot evidence when the MCP or the probe is killed" do
    {output, code} =
      System.cmd("python3", ["-B", "test/support/pilot_evidence_test.py"], stderr_to_stdout: true)

    assert code == 0, output
  end

  @tag timeout: 30_000
  test "reports an unavailable guard and does not fall back to fake results in live mode" do
    {output, code} =
      System.cmd("python3", ["-B", "test/support/stdio_probe.py", "--live-no-guard"],
        stderr_to_stdout: true
      )

    assert code == 0, output

    assert %{
             "mode" => "live",
             "guard" => "unavailable",
             "checks" => [local, international, candidate_br, candidate_intl]
           } =
             JSON.decode!(output)

    assert ["greenhouse", "c6bank"] in local["boards"]
    assert ["ashby", "ascertain"] in international["boards"]
    assert length(candidate_br["boards"]) == 7
    assert ["greenhouse", "stone"] in candidate_br["boards"]
    refute ["greenhouse", "trinks"] in candidate_br["boards"]
    assert length(candidate_intl["boards"]) == 8
    assert ["ashby", "careers.mural"] in candidate_intl["boards"]
    assert ["ashby", "sardine"] in candidate_intl["boards"]
  end
end
