defmodule VagasMcp.PostingGuardTest do
  use ExUnit.Case, async: true
  alias VagasMcp.PostingGuard

  test "reads only a complete clean verdict with matching JSON, even when the exit code is zero" do
    clean = "posting_guard: clean"

    data = %{
      "hidden_blocks" => [],
      "hidden_urls" => [],
      "instruction_like" => [],
      "invisible_flagged" => 0,
      "invisible_text" => [],
      "homoglyph_runs" => [],
      "invisible_chars" => %{},
      "verdict" => clean
    }

    envelope = fn verdict, findings, text ->
      verdict <> "\n--- findings ---\n" <> JSON.encode!(findings) <> "\n--- text ---\n" <> text
    end

    assert {:ok, "Experience with Elixir"} =
             PostingGuard.decode(0, envelope.(clean, data, "Experience with Elixir"))

    assert {:error, :guard_rejected} =
             PostingGuard.decode(0, envelope.("posting_guard: ⚠ warning", data, "blocked"))

    assert {:error, :guard_rejected} =
             PostingGuard.decode(
               0,
               envelope.(clean, %{data | "hidden_urls" => ["hidden"]}, "blocked")
             )

    assert {:error, :guard_rejected} =
             PostingGuard.decode(0, envelope.(clean, data, "<h1>HTML</h1>"))

    assert {:error, :guard_rejected} = PostingGuard.decode(0, "posting_guard: clean")
    assert {:error, :guard_rejected} = PostingGuard.decode(1, envelope.(clean, data, "text"))
  end
end
