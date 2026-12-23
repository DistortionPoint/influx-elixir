defmodule InfluxElixir.Client.Local.SQLNoFrom do
  @moduledoc false
  # A `SELECT` with no `FROM` (`SELECT 1`, `SELECT now()`), for
  # `InfluxElixir.Client.Local` (verified against InfluxDB 3 Core): it reads one
  # row with no column, so a constant or a call answers one row, an aggregate
  # (`count(*)`) counts it, `WHERE false` and `LIMIT 0` leave none, and a name
  # of a column is "No field named n.". The statement is read as one over
  # that row: the table is added to the text, where the first clause stands.

  alias InfluxElixir.Client.Local.{SQLIdentifiers, SQLInformation, SQLLimit, SQLMask}

  @clauses ~w(WHERE GROUP HAVING ORDER LIMIT OFFSET UNION EXCEPT INTERSECT)
  @operand_words ~w(SELECT DISTINCT ALL AS AND OR NOT XOR IS IN LIKE ILIKE BETWEEN CASE WHEN THEN ELSE)
  @limit_clause Regex.compile!("\\A" <> SQLLimit.start_source(), "iu")
  @having_clause Regex.compile!("\\A" <> SQLLimit.having_start_source(), "iu")

  @doc """
  The statement with a `FROM` of the one-row table when it has none, as it
  was otherwise.
  """
  @spec add_table(binary()) :: binary()
  def add_table(sql) do
    masked = SQLMask.hidden_from(sql)

    if Regex.match?(~r/\A\s*SELECT(?![\w$])/iu, masked) do
      case scan(masked, 0, 0, nil, nil) do
        :from -> sql
        {:clause, at} -> insert(sql, at)
        :end -> insert(sql, byte_size(sql))
      end
    else
      sql
    end
  end

  @doc "A message that quotes the statement, with the table `add_table/1` put in it taken out."
  @spec restore(binary()) :: binary()
  def restore(message) do
    message
    |> String.replace(~s( FROM "#{SQLInformation.dual()}" ), " ")
    |> String.replace(~s( FROM "#{SQLInformation.dual()}"), "")
  end

  @spec insert(binary(), non_neg_integer()) :: binary()
  defp insert(sql, at) do
    before = binary_part(sql, 0, at)
    rest = binary_part(sql, at, byte_size(sql) - at)
    String.trim_trailing(before) <> ~s( FROM "#{SQLInformation.dual()}" ) <> rest
  end

  # The top-level words of the text: `:from` when one is `FROM`, else where
  # the first clause starts. `depth` counts the parentheses open; `word` is
  # where the word being read starts.
  @spec scan(binary(), non_neg_integer(), non_neg_integer(), integer() | nil, term()) ::
          :from | {:clause, non_neg_integer()} | :end
  defp scan(masked, at, depth, word, clause) when at >= byte_size(masked) do
    case word_end(masked, word, at, depth, clause) do
      {:done, result} -> result
      {:continue, nil} -> :end
      {:continue, found} -> found
    end
  end

  defp scan(masked, at, depth, word, clause) do
    <<byte>> = binary_part(masked, at, 1)

    if SQLIdentifiers.word_byte?(byte) or byte in [?$, ?.] do
      scan(masked, at + 1, depth, word || at, clause)
    else
      case word_end(masked, word, at, depth, clause) do
        {:done, result} -> result
        {:continue, clause} -> scan(masked, at + 1, next_depth(byte, depth), nil, clause)
      end
    end
  end

  @spec word_end(binary(), integer() | nil, non_neg_integer(), non_neg_integer(), term()) ::
          {:done, :from} | {:continue, term()}
  defp word_end(_masked, nil, _at, _depth, clause), do: {:continue, clause}

  defp word_end(masked, start, at, 0, clause) do
    word = masked |> binary_part(start, at - start) |> String.upcase()

    cond do
      word == "FROM" -> {:done, :from}
      is_nil(clause) and clause_at?(masked, start, word) -> {:continue, {:clause, start}}
      true -> {:continue, clause}
    end
  end

  defp word_end(_masked, _start, _at, _depth, clause), do: {:continue, clause}

  @spec clause_at?(binary(), non_neg_integer(), binary()) :: boolean()
  defp clause_at?(masked, start, word) do
    word in @clauses and preceded_by_item?(masked, start) and
      clause_tail?(word, binary_part(masked, start, byte_size(masked) - start))
  end

  @spec clause_tail?(binary(), binary()) :: boolean()
  defp clause_tail?("GROUP", tail), do: Regex.match?(~r/\AGROUP\s+BY(?![\w$])/iu, tail)
  defp clause_tail?("ORDER", tail), do: Regex.match?(~r/\AORDER\s+BY(?![\w$])/iu, tail)
  defp clause_tail?("HAVING", tail), do: Regex.match?(@having_clause, tail)

  defp clause_tail?(word, tail) when word in ["LIMIT", "OFFSET"],
    do: Regex.match?(@limit_clause, tail)

  defp clause_tail?("WHERE", tail), do: Regex.match?(~r/\AWHERE(?:\s+\S|\s*\()/iu, tail)
  defp clause_tail?(_set_op, _tail), do: true

  @spec preceded_by_item?(binary(), non_neg_integer()) :: boolean()
  defp preceded_by_item?(masked, start) do
    before = String.trim_trailing(binary_part(masked, 0, start))

    case Regex.run(~r/([\p{L}\p{N}_$.]+)\z/u, before) do
      [_all, prev] ->
        String.upcase(prev) not in @operand_words

      nil ->
        String.ends_with?(before, [")", "]", "'", "\""]) or
          Regex.match?(~r/(?:(?<![\w$.])(?:SELECT|DISTINCT|ALL)|[,.])\s*\*\z/iu, before)
    end
  end

  @spec next_depth(byte(), non_neg_integer()) :: non_neg_integer()
  defp next_depth(?(, depth), do: depth + 1
  defp next_depth(?), depth), do: max(depth - 1, 0)
  defp next_depth(_byte, depth), do: depth
end
