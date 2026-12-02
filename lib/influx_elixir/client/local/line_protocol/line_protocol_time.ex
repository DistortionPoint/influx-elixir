defmodule InfluxElixir.Client.Local.LineProtocolTime do
  @moduledoc false
  # A line's timestamp: the precision it is written in and the range of
  # nanoseconds each engine accepts.

  alias InfluxElixir.Client.Local.{LineProtocolParser, SQLLimits}

  require SQLLimits

  @typep precision :: LineProtocolParser.precision()
  @typep dialect :: LineProtocolParser.dialect()

  # Parses a raw timestamp (`-?digits`, as both grammars have checked it),
  # normalising to nanoseconds.
  @spec parse_timestamp(binary() | nil, precision(), dialect()) ::
          {:ok, integer() | nil} | {:error, binary()}
  @doc false
  def parse_timestamp(ts, _prec, _dialect) when ts in [nil, ""], do: {:ok, nil}

  # The stored time is nanoseconds in a signed 64-bit integer. A timestamp
  # that does not fit once scaled to nanoseconds is refused, in each
  # version's words (verified): InfluxDB 3 takes the whole int64 range,
  # InfluxDB 2 all but its two ends.
  def parse_timestamp(ts_str, precision, dialect) do
    ts = :erlang.binary_to_integer(ts_str)

    if SQLLimits.is_int64(ts) do
      ns = to_nanoseconds(ts, precision)

      if in_range?(ns, dialect),
        do: {:ok, ns},
        else: {:error, out_of_range(ts, precision, dialect)}
    else
      {:error, int64_overflow(ts_str, dialect)}
    end
  end

  @spec in_range?(integer(), dialect()) :: boolean()
  defp in_range?(ns, :v3), do: SQLLimits.is_int64(ns)
  defp in_range?(ns, :v2), do: ns in (SQLLimits.int64_min() + 2)..(SQLLimits.int64_max() - 1)

  @spec out_of_range(integer(), precision(), dialect()) :: binary()
  defp out_of_range(ts, precision, :v3),
    do: "timestamp, #{ts}, out of range for precision: #{precision_name(precision)}"

  defp out_of_range(_ts, _precision, :v2),
    do: "time outside range #{SQLLimits.int64_min() + 2} - #{SQLLimits.int64_max() - 1}"

  @spec int64_overflow(binary(), dialect()) :: binary()
  defp int64_overflow(ts_str, :v3), do: "Unable to parse timestamp value `#{ts_str}`"

  defp int64_overflow(ts_str, :v2),
    do: ~s|strconv.ParseInt: parsing "#{ts_str}": value out of range|

  @spec precision_name(precision()) :: binary()
  defp precision_name(precision),
    do:
      Map.fetch!(
        %{second: "Second", millisecond: "Millisecond", microsecond: "Microsecond"},
        precision
      )

  # `:auto` is InfluxDB 3's guess from the magnitude, verified against the
  # engine: |ts| below 5e9 is seconds, below 5e12 milliseconds, below 5e15
  # microseconds, otherwise nanoseconds.
  @spec to_nanoseconds(integer(), precision()) :: integer()
  defp to_nanoseconds(ts, :auto), do: to_nanoseconds(ts, infer_precision(ts))
  defp to_nanoseconds(ts, precision), do: ts * precision_ns(precision)

  @doc """
  The precision InfluxDB 3's `:auto` infers from a timestamp's magnitude:
  `:second` below `5e9`, `:millisecond` below `5e12`, `:microsecond` below `5e15`,
  and `:nanosecond` otherwise.
  """
  @spec infer_precision(integer()) :: precision()
  def infer_precision(ts) when abs(ts) < 5_000_000_000, do: :second
  def infer_precision(ts) when abs(ts) < 5_000_000_000_000, do: :millisecond
  def infer_precision(ts) when abs(ts) < 5_000_000_000_000_000, do: :microsecond
  def infer_precision(_ts), do: :nanosecond

  @doc "The nanoseconds in one unit of `precision` (`1` for `:nanosecond` or `:auto`)."
  @spec precision_ns(precision()) :: pos_integer()
  def precision_ns(:second), do: 1_000_000_000
  def precision_ns(:millisecond), do: 1_000_000
  def precision_ns(:microsecond), do: 1_000
  def precision_ns(_nanosecond_or_auto), do: 1
end
