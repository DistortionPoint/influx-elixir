defmodule InfluxElixir.Client.Local.SQLDmlName do
  @moduledoc false
  # How the engine prints the names of an `INSERT` or an `UPDATE` and words its schema error for
  # a field the table lacks (verified against InfluxDB 3 Core):
  #
  #   * a name is printed bare when it is lower case letters, digits and `_` (not starting with a
  #     digit), else in double quotes with a quote inside doubled
  #   * `No field named <name>. Valid fields are <field>, ...` lists the fields qualified by the
  #     relation the statement names the table by (none for an `INSERT`)
  #   * the first listed field that is within half its length in edits of the name's last part
  #     is the suggestion instead: `No field named <name>. Did you mean '<field>'?`
  #   * a qualified name that only differs from a field by case says so
  #     (`Column names are case sensitive. You can use double quotes ...`)

  alias InfluxElixir.Client.Local.{
    SQLDml,
    SQLError,
    SQLIdentifiers,
    SQLLiteral,
    SQLTable,
    SQLTokenizer
  }

  @typep token :: SQLTokenizer.token()

  @doc """
  A table name from the tokens: one to many parts, each a word (read in lower case), a quoted
  name or a string, and the tokens after it.
  """
  @spec reference([token()]) :: {:ok, [binary()], [token()]} | {:refuse, SQLDml.reason()}
  def reference([{:word, _p, "TABLE", _l, _c} | _rest]), do: {:refuse, "TABLE as a table name"}

  def reference([{kind, printed, _u, _l, _c} | rest]) when kind in [:word, :quoted, :string] do
    part = part(kind, printed)

    case rest do
      [{:symbol, ".", _u2, _l2, _c2} | more] ->
        with {:ok, parts, rest} <- reference(more), do: {:ok, [part | parts], rest}

      _end_of_name ->
        {:ok, [part], rest}
    end
  end

  def reference(_tokens), do: {:refuse, "that spelling"}

  @doc false
  @spec part(atom(), binary()) :: binary()
  def part(:word, printed), do: String.downcase(printed, :ascii)
  def part(kind, printed) when kind in [:quoted, :string], do: unquote_token(printed)

  @doc "The text between the quotes of a `:quoted`, `:string`, or string `:literal` token."
  @spec unquote_token(binary()) :: binary()
  def unquote_token("E'" <> rest), do: binary_part(rest, 0, byte_size(rest) - 1)

  def unquote_token("$" <> after_dollar) do
    {:ok, _tag, body, _after_body} = SQLIdentifiers.take_dollar(after_dollar)
    body
  end

  def unquote_token(printed), do: binary_part(printed, 1, byte_size(printed) - 2)

  @doc """
  The table a statement names (verified against InfluxDB 3 Core, the same for `INSERT`, `UPDATE`
  and `DELETE`), resolved by `SQLTable.locate/1`, the resolver a query uses too: `{:ok, table}`
  for a table of the database's schema that is there, `{:ok, {:catalog, columns}}` for one of
  the engine's own (`system`, `information_schema`), else the planner's error as it prints the
  name it looked for.
  """
  @spec lookup([binary()], [binary()]) ::
          {:ok, binary() | {:catalog, [SQLTable.column()]}} | {:error, SQLError.t()}
  def lookup(parts, tables) do
    case SQLTable.locate(parts) do
      {:iox, table} -> iox(table, tables)
      {:engine, _schema, _table, columns} -> {:ok, {:catalog, columns}}
      {:error, _error} = error -> error
    end
  end

  @spec iox(binary(), [binary()]) :: {:ok, binary()} | {:error, SQLError.t()}
  defp iox(table, tables) do
    if table in tables, do: {:ok, table}, else: {:error, SQLTable.iox_not_found(table)}
  end

  @doc """
  A table named with more than three parts is an error the planner finds as it reads the
  statement, before it refuses a clause of it.
  """
  @spec arity([binary()]) :: :ok | {:error, SQLError.t()}
  def arity(parts) when length(parts) > 3, do: {:error, SQLTable.compound(parts)}
  def arity(_parts), do: :ok

  @doc "A name as the engine prints it."
  @spec quote_ident(binary()) :: binary()
  def quote_ident(""), do: ~s|""|
  def quote_ident(name), do: SQLLiteral.render_identifier(name)

  @doc "A name written in a statement (its text and whether it was quoted), as printed."
  @spec quote_name({binary(), boolean()} | binary()) :: binary()
  def quote_name({text, _quoted}), do: quote_ident(text)
  def quote_name(text), do: quote_ident(text)

  @doc "A dotted list of names as printed (`a.b`, `a.\"B\"`)."
  @spec quote_names([{binary(), boolean()} | binary()]) :: binary()
  def quote_names(parts), do: Enum.map_join(parts, ".", &quote_name/1)

  @doc """
  The engine's schema error for `printed`, a name written with `name` as its last part.
  `qualifier` is the relation the fields are listed through (`nil` for none), `columns` the table's.
  """
  @spec no_field(binary(), binary(), binary() | nil, [binary()]) :: map()
  def no_field(printed, _name, _qualifier, []),
    do: %{status: 500, body: "Schema error: No field named #{printed}."}

  def no_field(printed, name, qualifier, columns) do
    fields = Enum.map(columns, &field(qualifier, &1))
    folded? = qualifier != nil and String.contains?(printed, ".") and folded?(printed, fields)

    %{
      status: 500,
      body: "Schema error: No field named #{printed}." <> detail(printed, name, fields, folded?)
    }
  end

  @doc """
  The error for a quoted name that differs from a column only by case (`INSERT INTO n ("K")`).
  """
  @spec case_hint(binary(), [binary()]) :: map()
  def case_hint(name, columns) do
    printed = SQLLiteral.quote_identifier(name)

    %{
      status: 500,
      body: "Schema error: No field named #{printed}." <> detail(printed, name, columns, true)
    }
  end

  @doc "The engine's hint when a column name differs only by case."
  @spec case_sensitive_hint(binary()) :: binary()
  def case_sensitive_hint(printed) do
    "Column names are case sensitive. You can use double quotes to refer to the " <>
      ~s|"#{printed}" column or set the datafusion.sql_parser.enable_ident_normalization configuration.|
  end

  @spec detail(binary(), binary(), [binary()], boolean()) :: binary()
  defp detail(printed, name, fields, folded?) do
    valid = Enum.join(fields, ", ")
    hint = if folded?, do: " " <> case_sensitive_hint(printed), else: ""

    case Enum.find(fields, &close?(name, &1)) do
      nil -> hint <> " Valid fields are #{valid}."
      field -> hint <> " Did you mean '#{field}'?."
    end
  end

  @spec field(binary() | nil, binary()) :: binary()
  defp field(nil, column), do: column
  defp field(qualifier, column), do: qualifier <> "." <> quote_ident(column)

  # Whether the name written, folded to lower case with its quotes taken off, is a listed field.
  @spec folded?(binary(), [binary()]) :: boolean()
  defp folded?(printed, fields) do
    flat = printed |> String.replace(~s|"|, "") |> String.downcase()
    Enum.any?(fields, &(&1 |> String.replace(~s|"|, "") |> String.downcase() == flat))
  end

  @doc "Whether two names are within a share of the longer one's length of each other in edits."
  @spec close?(binary(), binary(), {pos_integer(), pos_integer()}) :: boolean()
  def close?(left, right, {numerator, denominator} \\ {1, 2}) do
    longest = max(String.length(left), String.length(right))
    longest > 0 and edit_distance(left, right) * denominator <= longest * numerator
  end

  @doc false
  @spec edit_distance(binary(), binary()) :: non_neg_integer()
  def edit_distance(left, right) do
    initial = Enum.to_list(0..String.length(right))

    left
    |> String.graphemes()
    |> Enum.with_index(1)
    |> Enum.reduce(initial, fn {a, row}, previous ->
      right
      |> String.graphemes()
      |> Enum.zip(Enum.zip(previous, tl(previous)))
      |> Enum.reduce([row], fn {b, {diagonal, above}}, [left_cell | _older] = acc ->
        cost = if a == b, do: 0, else: 1
        [min(min(above + 1, left_cell + 1), diagonal + cost) | acc]
      end)
      |> Enum.reverse()
    end)
    |> List.last()
  end
end
