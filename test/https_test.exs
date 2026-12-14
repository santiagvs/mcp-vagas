defmodule VagasMcp.HTTPSTest do
  use ExUnit.Case, async: true
  alias VagasMcp.HTTPS

  defp output(body, code, retry_after \\ ""),
    do: "#{body}\n--vagas-response--\n#{code}\n#{retry_after}\napplication/json"

  test "keeps operational failures distinct without exposing command output" do
    assert HTTPS.classify_command({:ok, 28, "internal stderr"}) == {:error, :timeout}
    assert HTTPS.classify_command({:ok, 63, "internal stderr"}) == {:error, :size_limit}
    assert HTTPS.classify_command({:ok, 6, ""}) == {:error, :network_error}
    assert HTTPS.classify_command({:error, :size_limit}) == {:error, :size_limit}
    assert HTTPS.classify_command({:ok, 22, output("", 503)}) == {:error, 503}
    assert HTTPS.classify_command({:ok, 0, output("", 302)}) == {:error, 302}

    assert HTTPS.classify_command({:ok, 22, output("", 429, "7200")}) ==
             {:error, {:rate_limited, "7200"}}

    assert HTTPS.classify_command({:ok, 0, output("not JSON", 200)}) ==
             {:error, :invalid_response}
  end
end
