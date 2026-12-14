defmodule VagasMcp.NativeGuardPin do
  @moduledoc false
  @digest "d2e86952f11d1ff9646a12b042b8a4a858905b3b099e823b84964335e1f2c81a"

  def digest, do: @digest
  def license, do: "priv/tables/CPython-LICENSE.txt"

  def sources do
    [
      "lib/posting_guard.ex"
      | Enum.map(
          ~w(encoding html html_entities iso2022_jp tables unicode),
          &("lib/posting_guard/" <> &1 <> ".ex")
        )
    ]
  end

  def tables do
    Enum.map(
      ~w(big5hkscs cp1250 cp1251 cp1252 cp1253 cp1254 cp1257 cp932 cp949 euc_jp gb18030 html5 iso8859_2 iso8859_5 iso8859_15 jis0208 koi8_r koi8_u),
      &("priv/tables/" <> &1 <> ".json.gz")
    )
  end
end
