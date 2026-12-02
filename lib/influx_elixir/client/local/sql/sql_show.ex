defmodule InfluxElixir.Client.Local.SQLShow do
  @moduledoc false
  # `SHOW TABLES` and `SHOW COLUMNS FROM <table>` for
  # `InfluxElixir.Client.Local` (verified against InfluxDB 3 Core): the engine
  # answers them from the `information_schema` (see
  # `InfluxElixir.Client.Local.SQLInformation`), so they are read as the query
  # it runs:
  #
  #     SHOW TABLES
  #     SELECT * FROM information_schema.tables
  #
  #     SHOW COLUMNS FROM t
  #     SELECT table_catalog, table_schema, table_name, column_name, data_type, is_nullable
  #       FROM information_schema.columns WHERE table_schema = 'iox' AND table_name = 't'
  #
  #     DESCRIBE t   (or DESC t)
  #     SELECT column_name, data_type, is_nullable
  #       FROM information_schema.columns WHERE table_schema = 'iox' AND table_name = 't'
  #
  # `FROM` and `IN` are one. A table of the `iox` schema that does not exist is
  # the planner's "table not found"; one of `information_schema` has no
  # columns (the view is not listed in its own `columns`). Every other
  # `SHOW` is left to the rest of the double.

  alias InfluxElixir.Client.Local.{SQLError, SQLLiteral, SQLTable}

  @part ~S/(?:[\p{L}\p{N}_$]+|"(?:[^"]|"")+")/
  @part_regex ~r/[\p{L}\p{N}_$]+|"(?:[^"]|"")+"/u
  @reference "(?:#{@part}(?:\\.#{@part})*)"

  @show ~r/\A\s*SHOW\s+(?:(TABLES)|COLUMNS\s+(?:FROM|IN)\s+(#{@reference}))\s*\z/iu

  @describe ~r/\A\s*DESC(?:RIBE)?\s+((?:EXTENDED|FORMATTED)\s+)?(#{@reference})\s*\z/iu
  @modifiers ~w(extended formatted)

  @doc """
  The query a `SHOW` or a `DESCRIBE` is, with the `iox` table that must exist for it to be
  answered (`nil` for none), `:nomatch` for any other text, or the engine's
  error.
  """
  @spec rewrite(binary()) :: {:ok, binary(), binary() | nil} | {:error, map()} | :nomatch
  def rewrite(sql) do
    if String.valid?(sql) do
      case {Regex.run(@show, sql), Regex.run(@describe, sql)} do
        {[_all, _tables], _no_describe} ->
          {:ok, "SELECT * FROM information_schema.tables", nil}

        {[_all, "", reference], _no_describe} ->
          columns(parts(reference), :show)

        {nil, [_all, modifier, reference]} ->
          described(modifier, reference)

        {nil, nil} ->
          :nomatch
      end
    else
      :nomatch
    end
  end

  # `DESC EXTENDED t` and `DESC FORMATTED t` describe `t`. Without one of them, an unquoted
  # `extended` or `formatted` is not a table: the parser wants a name after the modifier.
  @spec described(binary(), binary()) ::
          {:ok, binary(), binary() | nil} | {:error, map()} | :nomatch
  defp described("", reference) do
    raw = raw_parts(reference)

    if String.downcase(hd(raw), :ascii) in @modifiers,
      do: :nomatch,
      else: columns(Enum.map(raw, &normalize_part/1), :describe)
  end

  defp described(_modifier, reference), do: columns(parts(reference), :describe)

  @spec raw_parts(binary()) :: [binary()]
  defp raw_parts(reference), do: for([part] <- Regex.scan(@part_regex, reference), do: part)

  @spec parts(binary()) :: [binary()]
  defp parts(reference), do: reference |> raw_parts() |> Enum.map(&normalize_part/1)

  @spec normalize_part(binary()) :: binary()
  defp normalize_part("\"" <> _rest = quoted), do: SQLLiteral.identifier_name(quoted)
  defp normalize_part(bare), do: String.downcase(bare, :ascii)

  @spec columns([binary()], :show | :describe) ::
          {:ok, binary(), binary() | nil} | {:error, map()}
  defp columns([name], form), do: columns("iox", name, form)
  defp columns([schema, name], form), do: columns(schema, name, form)
  defp columns(["public", schema, name], form), do: columns(schema, name, form)
  defp columns(parts, _form), do: SQLTable.locate(parts)

  @spec columns(binary(), binary(), :show | :describe) ::
          {:ok, binary(), binary() | nil} | {:error, map()}
  defp columns("iox", name, form), do: {:ok, columns_sql("iox", name, form), name}

  # The engine describes the views of its other schemas from their definitions, not from the
  # `information_schema`, which the double does not hold.
  defp columns(schema, name, :describe) do
    case SQLTable.locate([schema, name]) do
      {:engine, _schema, _name, _columns} ->
        {:error, SQLError.refusal("DESCRIBE of #{schema}.#{name}: only tables of the iox schema")}

      {:error, _error} = error ->
        error
    end
  end

  defp columns(schema, name, form) do
    if SQLTable.modelled?(schema, name),
      do: {:ok, columns_sql(schema, name, form), nil},
      else: SQLTable.resolve([schema, name])
  end

  @spec columns_sql(binary(), binary(), :show | :describe) :: binary()
  defp columns_sql(schema, name, form) do
    select =
      case form do
        :show -> "table_catalog, table_schema, table_name, column_name, data_type, is_nullable"
        :describe -> "column_name, data_type, is_nullable"
      end

    "SELECT #{select} FROM information_schema.columns " <>
      "WHERE table_schema = #{SQLLiteral.quote_text(schema)} " <>
      "AND table_name = #{SQLLiteral.quote_text(name)}"
  end
end
