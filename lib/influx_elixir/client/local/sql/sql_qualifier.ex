defmodule InfluxElixir.Client.Local.SQLQualifier do
  @moduledoc false
  # The table names a query's columns may be qualified with, for
  # `InfluxElixir.Client.Local.SQLParser`: the table's name or its alias, and for
  # `FROM w CROSS JOIN ref` the right side's. The double reads one table per
  # query, so a qualifier adds nothing and is dropped from the text, after its
  # use is recorded: the engine names a column it cannot find as it was written
  # (`t.nosuch`).

  alias InfluxElixir.Client.Local.{
    LineProtocolParser,
    SQLError,
    SQLIdentifiers,
    SQLLimit,
    SQLLiteral,
    SQLMask,
    SQLTable
  }

  @typedoc "The columns a query wrote with a relation, by the clause they stand in."
  @type zones :: %{(:group | :having | :order) => MapSet.t(binary())}

  # `FROM w CROSS JOIN ref [AS r]`: the right side is taken out of the text
  # (the rest of the parser sees one table) and recorded with its alias so
  # its qualifiers can be dropped like the left side's.
  # Keywords that can follow a table name are clauses (or constructs), never an alias.
  @not_an_alias ~w(AS WHERE GROUP ORDER LIMIT JOIN CROSS INNER LEFT RIGHT FULL OUTER NATURAL UNION EXCEPT INTERSECT HAVING OFFSET ON USING)

  @cross_join_pattern ~r/(?i)((?<![\w$."])FROM\s+(?:"[^"]+"(?!\.)|(?:[^\s\\]|\\.)+)(?:\s+(?:AS\s+)?(?!CROSS(?![\w$]))(?:"[^"]+"|'(?:[^']|'')*'|[\p{L}\p{N}_]+))?)\s+CROSS\s+JOIN\s+("[^"]+"(?!\.)|(?:[^\s\\]|\\.)+)(?:\s+(?:AS\s+)?(?!(?:#{Enum.join(@not_an_alias, "|")})(?![\w$]))("[^"]+"|'(?:[^']|'')*'|[\p{L}\p{N}_]+))?/u

  @doc """
  Takes the right side of a `CROSS JOIN` out of the text, with the names it is
  known by.
  """
  @spec split_cross_join(binary()) ::
          {binary(), {binary() | {:table, binary()} | {:error, SQLError.t()}, [binary()]} | nil}
  def split_cross_join(sql) do
    case Regex.run(@cross_join_pattern, SQLMask.hidden_from(sql), return: :index) do
      [{start, length}, left, table | alias_name] ->
        raw = SQLMask.cut(sql, table)
        {measurement, table_error} = resolve_table(raw)

        target =
          cond do
            table_error != nil -> {:error, table_error}
            SQLTable.dotted_reference?(raw) -> {:table, measurement}
            true -> measurement
          end

        table_text = table_name(raw)

        names =
          case Enum.map(alias_name, &(sql |> SQLMask.cut(&1) |> SQLLiteral.unquoted())) do
            [alias_text] -> [alias_text]
            [] -> (SQLTable.qualifiers(raw) -- [table_text]) ++ [table_text]
          end

        tail = binary_part(sql, start + length, byte_size(sql) - start - length)
        {binary_part(sql, 0, start) <> SQLMask.cut(sql, left) <> tail, {target, names}}

      nil ->
        {sql, nil}
    end
  end

  # `SELECT w.bid FROM q AS w WHERE w.provider = 'a'` — one table per query,
  # so a qualifier (the table name or its alias) adds nothing: drop the
  # alias from FROM and the `qualifier.` prefixes outside string literals.
  # A keyword after the table is a clause (or an unsupported construct that
  # `check_clauses/1` will name), never an alias.
  @from_alias_pattern ~r/(?i)(?<![\w$."])(FROM\s+("[^"]+"(?!\.)|(?:[^\s\\(,]|\\.)(?:[^\s\\,]|\\.)*))(?:\s+(?:AS\s+)?(?!(?:#{Enum.join(@not_an_alias, "|")})(?![\w$]))("[^"]+"|'(?:[^']|'')*'|[\p{L}\p{N}_]+))?/u

  @doc """
  The text without the qualifiers of its table (and of the joined one), the
  name the table is known by, the qualifier each column was written with, and the
  columns written with one in each of the clauses `GROUP BY`, `HAVING` and `ORDER BY`.
  """
  @spec strip(
          binary(),
          {binary() | {:table, binary()} | {:error, SQLError.t()}, [binary()]} | nil
        ) ::
          {:ok, {binary(), binary(), %{binary() => binary()}, zones()}} | {:error, map()}
  def strip(sql, cross_join) do
    {:ok, strip_names(sql, cross_join)}
  catch
    :long_name -> {:error, long_name_refusal()}
  end

  @spec long_name_refusal() :: map()
  defp long_name_refusal do
    SQLError.refusal(
      "a table name or alias too long for the double to match the columns written with it " <>
        "(the engine answers that the table is not found)"
    )
  end

  @spec strip_names(
          binary(),
          {binary() | {:table, binary()} | {:error, SQLError.t()}, [binary()]} | nil
        ) ::
          {binary(), binary(), %{binary() => binary()}, zones()}
  defp strip_names(sql, cross_join) do
    # The joined table is known by its alias when it has one, by its name
    # (and any schema tails) otherwise.
    joined_names =
      case cross_join do
        {_table, names} -> names
        nil -> []
      end

    case Regex.run(@from_alias_pattern, SQLMask.hidden_from(sql), return: :index) do
      [{start, length}, from_clause, _table, alias_name] ->
        # The alias (with its `AS`) is whatever follows the table in the match.
        {from_start, from_length} = from_clause
        after_match = start + length

        without_alias =
          binary_part(sql, 0, from_start + from_length) <>
            binary_part(sql, after_match, byte_size(sql) - after_match)

        # Once the table has an alias the engine knows it by that name alone
        # (`xqa.v` is an unknown relation after `FROM xqa AS t`).
        alias_text = sql |> SQLMask.cut(alias_name) |> SQLLiteral.unquoted()

        {text, qualified, zones} =
          drop_qualifiers(without_alias, [alias_text | joined_names], from_clause)

        {text, alias_text, qualified, zones}

      [_full, from_clause, table] ->
        raw = SQLMask.cut(sql, table)
        table_text = table_name(raw)
        also = SQLTable.qualifiers(raw)

        {text, qualified, zones} =
          drop_qualifiers(sql, [table_text | also] ++ joined_names, from_clause)

        {text, table_text, qualified, zones}

      nil ->
        {sql, "", %{}, %{}}
    end
  end

  @doc "A table as the engine names it: a quoted one without its quotes, a doubled quote one quote."
  @spec table_name(binary()) :: binary()
  def table_name(raw) do
    cond do
      SQLTable.dotted_reference?(raw) ->
        raw |> SQLTable.raw_parts() |> Enum.map_join(".", &SQLLiteral.unquoted/1)

      String.starts_with?(raw, "\"") ->
        SQLLiteral.identifier_name(raw)

      true ->
        LineProtocolParser.unescape_measurement(raw)
    end
  end

  @doc """
  Resolves a raw table token (quoted or bare, optionally schema-qualified) to
  `{measurement, table_error}`.
  """
  @spec resolve_table(binary()) :: {binary(), SQLError.t() | nil}
  def resolve_table(raw) do
    cond do
      SQLTable.dotted_reference?(raw) ->
        case SQLTable.resolve(raw) do
          {:ok, %{measurement: measurement}} -> {measurement, nil}
          {:error, error} -> {table_name(raw), error}
        end

      String.starts_with?(raw, "\"") ->
        {SQLLiteral.identifier_name(raw), nil}

      true ->
        {LineProtocolParser.unescape_measurement(raw), nil}
    end
  end

  # A qualifier is the table's name or its alias, bare or quoted; a quoted
  # one is dropped only when it is exactly the name (the engine reads
  # `"XQA".v` as another relation).
  #
  # Returns the text without them, and the qualifier each column was written
  # with: the engine names a column it cannot find as it was written
  # (`t.nosuch`).
  @spec drop_qualifiers(binary(), [binary()], {non_neg_integer(), non_neg_integer()}) ::
          {binary(), %{binary() => binary()}, zones()}
  defp drop_qualifiers(sql, qualifiers, from_clause) do
    case Enum.reject(qualifiers, &(&1 == "")) do
      [] -> {sql, %{}, %{}}
      qualifiers -> do_drop_qualifiers(sql, qualifiers, from_clause)
    end
  end

  @spec do_drop_qualifiers(binary(), [binary()], {non_neg_integer(), non_neg_integer()}) ::
          {binary(), %{binary() => binary()}, zones()}
  defp do_drop_qualifiers(sql, qualifiers, {from_start, from_length}) do
    qualifiers = Enum.sort_by(qualifiers, &(-byte_size(&1)))
    pattern = qualifier_pattern(qualifiers)
    from_end = from_start + from_length

    clauses = clause_starts(sql, from_end)

    written =
      pattern
      |> Regex.scan(sql, return: :index)
      |> Enum.flat_map(fn [{start, length} | _groups] ->
        token = binary_part(sql, start, length)
        after_token = binary_part(sql, start + length, byte_size(sql) - start - length)

        if (start < from_start or start >= from_end) and qualifier_token?(token),
          do:
            for(
              {column, qualifier} <- written_with(token, after_token),
              do: {column, qualifier, clause_at(clauses, start)}
            ),
          else: []
      end)

    qualified = Map.new(written, fn {column, qualifier, _clause} -> {column, qualifier} end)

    zones =
      Enum.reduce(written, %{}, fn
        {column, _qualifier, clause}, acc when clause in [:group, :having, :order] ->
          Map.update(acc, clause, MapSet.new([column]), &MapSet.put(&1, column))

        _other, acc ->
          acc
      end)

    before_from = binary_part(sql, 0, from_start)
    from_text = binary_part(sql, from_start, from_length)
    after_from = binary_part(sql, from_end, byte_size(sql) - from_end)

    stripped =
      strip_segment(before_from, pattern) <> from_text <> strip_segment(after_from, pattern)

    {stripped, qualified, zones}
  end

  @spec strip_segment(binary(), Regex.t()) :: binary()
  defp strip_segment(segment, pattern) do
    Regex.replace(pattern, segment, fn token ->
      if qualifier_token?(token), do: "", else: token
    end)
  end

  # The names are in the pattern, which the regex engine bounds: a name past that is a
  # name the double does not match.
  @spec qualifier_pattern([binary()]) :: Regex.t()
  defp qualifier_pattern(qualifiers) do
    quoted =
      Enum.map_join(qualifiers, "|", &(&1 |> SQLLiteral.quote_identifier() |> Regex.escape()))

    bare_branch =
      case Enum.filter(qualifiers, &bare_qualifier?/1) do
        [] ->
          ""

        bare ->
          ~s<|(?<![\\p{L}\\p{N}_$."])(?:#{Enum.map_join(bare, "|", &Regex.escape/1)})\\.(?=[\\p{L}\\p{N}_"])>
      end

    case Regex.compile(
           ~s<'(?:[^']|'')*'|(?<![\\p{L}\\p{N}_$."])(?:#{quoted})\\.(?=[\\p{L}\\p{N}_"])|"(?:[^"]|"")*"#{bare_branch}>,
           "u"
         ) do
      {:ok, pattern} -> pattern
      {:error, _reason} -> throw(:long_name)
    end
  end

  @spec bare_qualifier?(binary()) :: boolean()
  defp bare_qualifier?(q) do
    SQLIdentifiers.plain_word?(q) or
      (String.starts_with?(q, ["iox.", "public.", "information_schema."]) and
         SQLTable.dotted_reference?(q))
  end

  @clause_words ~r/(?<![\w$."])(GROUP\s+BY(?![\w$])|#{SQLLimit.having_start_source()}|ORDER\s+BY(?![\w$])|#{SQLLimit.start_source()})/iu

  # Where each clause of the query itself (not of a call or a subquery in parentheses) starts.
  @spec clause_starts(binary(), non_neg_integer()) :: [{non_neg_integer(), atom()}]
  defp clause_starts(sql, from_end) do
    masked = SQLMask.mask(sql)

    @clause_words
    |> Regex.scan(masked, return: :index)
    |> Enum.reduce({[], :other}, fn [{start, size} | _groups], {acc, current} ->
      if start >= from_end and depth(masked, start) == 0 do
        found =
          next_clause(current, clause(masked |> binary_part(start, size) |> String.upcase()))

        {[{start, found} | acc], found}
      else
        {acc, current}
      end
    end)
    |> elem(0)
    |> Enum.reverse()
  end

  @spec next_clause(atom(), atom()) :: atom()
  defp next_clause(:order, clause) when clause in [:group, :having], do: :order
  defp next_clause(:having, :group), do: :having
  defp next_clause(_current, clause), do: clause

  @spec clause(binary()) :: atom()
  defp clause("GROUP" <> _by), do: :group
  defp clause("HAVING"), do: :having
  defp clause("ORDER" <> _by), do: :order
  defp clause(_other), do: :other

  # The parentheses open at `at`.
  @spec depth(binary(), non_neg_integer()) :: non_neg_integer()
  defp depth(masked, at) do
    masked
    |> binary_part(0, at)
    |> :binary.bin_to_list()
    |> Enum.reduce(0, fn
      ?(, depth -> depth + 1
      ?), depth -> max(depth - 1, 0)
      _byte, depth -> depth
    end)
  end

  # The clause a position is in: that of the last clause word before it.
  @spec clause_at([{non_neg_integer(), atom()}], non_neg_integer()) :: atom()
  defp clause_at(clauses, position) do
    clauses
    |> Enum.take_while(fn {start, _clause} -> start <= position end)
    |> List.last()
    |> case do
      {_start, clause} -> clause
      nil -> :other
    end
  end

  # A match that is a qualifier: not a string literal, and a quoted token
  # only when the dot after it is part of it.
  @spec qualifier_token?(binary()) :: boolean()
  defp qualifier_token?("'" <> _rest), do: false
  defp qualifier_token?("\"" <> _rest = token), do: String.ends_with?(token, "\".")
  defp qualifier_token?(_bare), do: true

  # `[{column, qualifier}]` for the column that follows a qualifier.
  @spec written_with(binary(), binary()) :: [{binary(), binary()}]
  defp written_with(token, rest) do
    qualifier = token |> String.trim_trailing(".") |> table_name()

    case Regex.run(~r/\A(?:("(?:[^"]|"")*")|([\p{L}\p{N}_]+))/u, rest) do
      [_full, column] -> [{SQLLiteral.unquoted(column), qualifier}]
      [_full, "", column] -> [{column, qualifier}]
      nil -> []
    end
  end
end
