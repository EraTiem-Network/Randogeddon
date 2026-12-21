defmodule Randogeddon.Tracker.Accounts.Qr do
  @moduledoc """
  A QR code of a text (Totp.kt's `qr`): as SVG (a quiet zone of 4 modules around it, as scanners expect) and as rows of
  `0`/`1` without the quiet zone (for the web app to draw). Error correction M, as Kotlin's; eqrcode picks the
  version and the mask by its own rules, so the modules can differ from the Kotlin tracker's code of the same text
  (both scan the same).
  """

  @enforce_keys [:svg, :rows]
  defstruct [:svg, :rows]

  @type t :: %__MODULE__{svg: String.t(), rows: [String.t()]}

  @quiet 4

  @doc "The QR code of `text`."
  @spec of(String.t()) :: t()
  def of(text) do
    rows = text |> EQRCode.encode(:m) |> modules()
    size = length(rows)

    path =
      for {row, y} <- Enum.with_index(rows), {"1", x} <- Enum.with_index(String.graphemes(row)), into: "" do
        "M#{x + @quiet},#{y + @quiet}h1v1h-1z"
      end

    full = size + 2 * @quiet

    svg =
      ~s(<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 #{full} #{full}" shape-rendering="crispEdges">) <>
        ~s(<rect width="100%" height="100%" fill="#fff"/><path d="#{path}" fill="#000"/></svg>)

    %__MODULE__{svg: svg, rows: rows}
  end

  # The code's modules as rows of 0/1, without the quiet zone eqrcode draws around it (the rows and columns at the
  # edge without a dark module: a code's own first and last row and column always have one, of its finder patterns)
  defp modules(%EQRCode.Matrix{matrix: matrix}) do
    matrix
    |> Tuple.to_list()
    |> Enum.map(fn row -> row |> Tuple.to_list() |> Enum.map(&dark?/1) end)
    |> trim_light()
    |> transpose()
    |> trim_light()
    |> transpose()
    |> Enum.map(fn row -> Enum.map_join(row, &if(&1, do: "1", else: "0")) end)
  end

  defp dark?(module), do: module in [1, true]

  defp trim_light(rows) do
    rows
    |> Enum.drop_while(&light?/1)
    |> Enum.reverse()
    |> Enum.drop_while(&light?/1)
    |> Enum.reverse()
  end

  defp light?(row), do: not Enum.any?(row)

  defp transpose(rows), do: rows |> Enum.zip() |> Enum.map(&Tuple.to_list/1)
end
