defmodule InfluxElixir.Client.Local.SQLSelect do
  @moduledoc false
  # The select list of an aggregate or grouped query: `DATE_BIN(...) AS alias`,
  # `AGG(expr) AS alias`, the selectors, `first_value` / `last_value`, constants
  # and grouping columns (all verified against InfluxDB 3 Core).
  #
  # A column is read by the shape only it can have, and what the engine refuses
  # it refuses in the engine's words: `AVG(time)`, the InfluxQL-only `FIRST()` /
  # `LAST()`.
  #
  # A column with no alias is named as the engine names it: the function as it
  # was written, in lower case, over the expression with its columns qualified
  # by the table or its alias (`sum(rvt.v * Int64(2))`, `count(*)`,
  # `count(DISTINCT rvt.h)`, `first_value(rvt.v) ORDER BY [rvt.time ASC NULLS
  # LAST]`, `selector_first(rvt.v,rvt.time)[value]`, `date_bin(...)`). A name
  # that depends on which side of a `CROSS JOIN` holds a column is refused by
  # name, and so is a cast, whose place in a name the double does not model.

  alias InfluxElixir.Client.Local.{
    SQLCastType,
    SQLError,
    SQLExpr,
    SQLLimit,
    SQLLimits,
    SQLLiteral,
    SQLMask,
    SQLTime,
    SQLWhere
  }

  @typedoc "Plain aggregates; `:stddev`/`:var` are the sample forms, as in InfluxDB."
  @type aggregate ::
          :avg
          | :sum
          | :count
          | :count_distinct
          | :sum_distinct
          | :min
          | :max
          | :median
          | :stddev
          | :stddev_pop
          | :var
          | :var_pop

  @typedoc "One column of an aggregate or grouped select list."
  @type column ::
          {:time_bucket, binary()}
          | {:aggregate, aggregate(), SQLExpr.t(), binary()}
          | {:count_star, binary()}
          | {:count_distinct, binary(), binary()}
          | {:ordered_aggregate, :first | :last, binary(), binary(), binary()}
          | {:selector, :first | :last | :min | :max, binary(), binary(),
             :value | :time | :struct, binary()}
          | {:grouping_column, binary(), binary()}
          | {:constant, term(), binary()}

  # The aggregate functions, in one place (all verified against InfluxDB 3
  # Core; VARIANCE is *not* one of them). The plain ones take one expression
  # and map to the executor's atoms; `:stddev`/`:var` are the sample forms.
  @plain_aggregates %{
    "avg" => :avg,
    "sum" => :sum,
    "count" => :count,
    "min" => :min,
    "max" => :max,
    "stddev" => :stddev,
    "stddev_samp" => :stddev,
    "stddev_pop" => :stddev_pop,
    "var" => :var,
    "var_samp" => :var,
    "var_pop" => :var_pop,
    "median" => :median
  }

  @ordered_aggregates ~w(first_value last_value)
  @selector_aggregates ~w(selector_first selector_last selector_min selector_max)

  # InfluxQL selector functions that InfluxDB v3 SQL does not provide. They
  # are recognised only so the rejection can be the engine's own, which
  # suggests a (different, arbitrary) function name; the double picks one.
  @influxql_only_functions %{"first" => "cbrt", "last" => "least"}

  @plain_alternation @plain_aggregates
                     |> Map.keys()
                     |> Enum.sort_by(&(-byte_size(&1)))
                     |> Enum.join("|")

  @aggregate_alternation Enum.join(
                           Map.keys(@plain_aggregates) ++
                             @ordered_aggregates ++ @selector_aggregates,
                           "|"
                         )

  # A call to an aggregate, or to an InfluxQL-only selector.
  @aggregate_call ~r/(?i)(?<![\w$."])(?:#{@aggregate_alternation})\s*\(/u
  @influxql_call ~r/(?i)(?<![\w$."])(?:#{Enum.join(Map.keys(@influxql_only_functions), "|")})\s*\(/u

  # A column name: a word, or a quoted identifier, optionally wrapped in parentheses.
  @bare_name ~S<(?:[\p{L}\p{N}_]+|"(?:[^"]|"")*")>
  @name ~s<((?:\\(+\\s*#{@bare_name}(?:\\s*\\))+|#{@bare_name}))>

  # selector_first|last|min|max(field, time)[['value'|'time']]
  @selector_pattern ~r/(?i)^\s*SELECTOR_(FIRST|LAST|MIN|MAX)\s*\(\s*#{@name}\s*,\s*#{@name}\s*\)\s*(?:\[\s*'(value|time)'\s*\])?\s*$/u

  # first_value(field ORDER BY col [ASC|DESC])  (and last_value).
  # The ORDER BY group is optional in the grammar so a missing one can be
  # reported specifically instead of as a generic parse failure.
  @ordered_agg_pattern ~r/(?i)^\s*(?<func>FIRST_VALUE|LAST_VALUE)\s*\(\s*(?<field>(?:\(+\s*#{@bare_name}(?:\s*\))+|#{@bare_name}))\s*(?:ORDER\s+BY\s+(?<ordering>(?:\(+\s*#{@bare_name}(?:\s*\))+|#{@bare_name}))(?:\s+(?<direction>ASC|DESC))?\s*)?\)\s*$/u

  @doc """
  Whether a text selects an aggregate or groups: a `DATE_BIN`, a `GROUP BY`
  (a grouped query without an aggregate still gives one row per group), or a
  call of an aggregate or of an InfluxQL-only selector.
  """
  @spec aggregate_query?(binary()) :: boolean()
  def aggregate_query?(sql) do
    masked = SQLMask.mask(sql)

    Regex.match?(
      ~r/(?i)(?<![\w$."])(?:DATE_BIN\s*\(|GROUP\s+BY(?![\w$])|#{SQLLimit.having_start_source()})/u,
      masked
    ) or
      Regex.match?(@aggregate_call, masked) or Regex.match?(@influxql_call, masked)
  end

  @doc "Whether a text calls an aggregate function."
  @spec aggregate_call?(binary()) :: boolean()
  def aggregate_call?(text), do: SQLMask.match?(@aggregate_call, text)

  @doc "Whether a text calls an InfluxQL-only function (`FIRST`, `LAST`), which SQL does not have."
  @spec influxql_call?(binary()) :: boolean()
  def influxql_call?(text), do: SQLMask.match?(@influxql_call, text)

  @doc """
  The calls of aggregate functions in a text, outermost only, as
  `{start, length}` byte spans: the name, the parenthesised arguments and, for
  a selector, its `['value']` or `['time']` subscript.
  """
  @spec aggregate_spans(binary()) :: [{non_neg_integer(), pos_integer()}]
  def aggregate_spans(text) do
    @aggregate_call
    |> Regex.scan(SQLMask.mask(text), return: :index)
    |> Enum.map(fn [{start, length}] -> {start, length} end)
    |> Enum.reduce({[], 0}, fn {start, length}, {spans, covered} ->
      if start < covered, do: {spans, covered}, else: take_span(text, start, length, spans)
    end)
    |> elem(0)
    |> Enum.reverse()
  end

  @typep span :: {non_neg_integer(), pos_integer()}

  @spec take_span(binary(), non_neg_integer(), pos_integer(), [span()]) ::
          {[span()], non_neg_integer()}
  defp take_span(text, start, length, spans) do
    after_open = binary_part(text, start + length, byte_size(text) - start - length)

    case SQLMask.balanced(after_open) do
      {:ok, _inside, tail} ->
        tail =
          if String.valid?(tail),
            do: Regex.replace(~r/\A\s*\[\s*'(?:value|time)'\s*\]/u, tail, ""),
            else: tail

        stop = byte_size(text) - byte_size(tail)
        {[{start, stop - start} | spans], stop}

      :error ->
        {spans, byte_size(text)}
    end
  end

  @doc """
  One select item parsed as an aggregate item: the column, or the error.
  `qualifier` is the table, or its alias, that names a column in an unaliased
  item's name; `nil` when the table is joined.
  """
  @spec parse_item(binary(), binary() | nil) :: {:ok, column()} | {:error, term()}
  def parse_item(col, qualifier) do
    if String.valid?(col) do
      masked = SQLMask.mask(col)
      {body, alias_name} = split_alias(col)
      body = SQLLiteral.unparenthesize(body)

      cond do
        String.match?(masked, ~r/(?i)(?<![\w$."])DATE_BIN\s*\(/u) ->
          parse_date_bin_column(col, body, alias_name, qualifier)

        String.match?(masked, ~r/(?i)(?<![\w$."])(FIRST_VALUE|LAST_VALUE)\s*\(/u) ->
          parse_ordered_agg_column(col, body, alias_name, qualifier)

        String.match?(masked, ~r/(?i)(?<![\w$."])SELECTOR_(FIRST|LAST|MIN|MAX)\s*\(/u) ->
          parse_selector_column(col, body, alias_name, qualifier)

        match = Regex.run(@influxql_call, masked) ->
          {:error, invalid_function(hd(match))}

        String.match?(masked, ~r/(?i)(?<![\w$."])(?:#{@plain_alternation})\s*\(/u) ->
          parse_agg_column(col, body, alias_name, qualifier)

        constant = constant(body) ->
          parse_constant_column(col, constant, alias_name)

        SQLLiteral.name_token?(body) ->
          parse_grouping_column(body, alias_name)

        true ->
          {:error, SQLError.refusal("unsupported column expression: #{col}")}
      end
    else
      {:error, SQLError.refusal("unsupported column expression: #{col}")}
    end
  end

  @doc """
  A select item as `{body, alias}`: the text before a final `AS name` and the
  name (a quoted one without its quotes), or `{item, nil}` when the item has
  no alias.
  """
  @spec split_alias(binary()) :: {binary(), binary() | nil}
  def split_alias(item) do
    case SQLMask.run(
           ~r/^(.+?)(?<=\S)\s+AS\s+([\p{L}\p{N}_]+|"(?:[^"]|"")*"|'(?:[^']|'')*')\s*$/isu,
           item
         ) do
      [_full, body, alias_text] -> {String.trim(body), name(alias_text)}
      nil -> implicit_alias(item)
    end
  end

  # Words that go on an expression or end one: the last word of a text is an
  # alias only when it is none of them and the text before it is a whole
  # expression (`n a`, `count(*) c`, `CASE ... END k`; not `n + a`, `n IS NULL`).
  @continuations ~w(AND OR NOT IS IN LIKE ILIKE BETWEEN WHEN THEN ELSE CASE DISTINCT FROM ON BY
    ESCAPE ASC DESC NULLS FIRST LAST INTERVAL OVER FILTER WITHIN GROUP)
  @alias_stops ~w(END NULL TRUE FALSE)

  @spec implicit_alias(binary()) :: {binary(), binary() | nil}
  defp implicit_alias(item) do
    case SQLMask.run(
           ~r/^(.*?(?:[\p{L}\p{N}_)"'\]]|\d\.))\s+([\p{L}_][\p{L}\p{N}_]*|"(?:[^"]|"")*")\s*$/su,
           item
         ) do
      [_full, body, word] ->
        if alias_word?(word) and expression_end?(body) and not type_word?(body, word),
          do: {String.trim(body), name(word)},
          else: {String.trim(item), nil}

      nil ->
        {String.trim(item), nil}
    end
  end

  # Whether the last word goes on the type a cast before it names (`n::BIGINT UNSIGNED`,
  # `n::TIMESTAMP WITH TIME ZONE`), rather than naming the item (`n::INT ARRAY`).
  @spec type_word?(binary(), binary()) :: boolean()
  defp type_word?(body, word) do
    case SQLMask.run(~r/::\s*([^:]+)$/su, body) do
      [_full, tail] -> SQLCastType.type?(tail <> " " <> word)
      nil -> false
    end
  end

  @spec alias_word?(binary()) :: boolean()
  defp alias_word?(word), do: String.upcase(word) not in (@continuations ++ @alias_stops)

  # Whether the text ends an expression: its last word outside quotes is not
  # one that goes on, and it does not end with an operator.
  @spec expression_end?(binary()) :: boolean()
  defp expression_end?(body) do
    String.valid?(body) and
      case Regex.run(~r/(?<![\p{L}\p{N}_$"'])([\p{L}\p{N}_]+)\z/u, SQLMask.mask(body)) do
        [_full, last] -> String.upcase(last) not in @continuations
        nil -> true
      end
  end

  @doc "The output name (last element) of a parsed select column tuple."
  @spec column_output(tuple()) :: binary()
  def column_output(column) when is_tuple(column), do: elem(column, tuple_size(column) - 1)

  @doc "A column name as written (a word, or a quoted identifier) as the name it holds."
  @spec name(binary()) :: binary()
  defdelegate name(text), to: SQLLiteral, as: :unquoted

  # A constant select item: a number, a string, a boolean, NULL or a `$name`.
  @constant ~r/^(?:-?(?:[0-9]+\.[0-9]*|\.[0-9]+|[0-9]+)(?:[eE][+-]?[0-9]+)?|'(?:[^']|'')*'|true|false|null|\$[\p{L}\p{N}_]+)$/iu

  @doc """
  A constant select item as `{expression, name}` (`0.0` is `{{:lit, 0.0},
  "Float64(0)"}`), or `nil` when the item is not a constant. A name that
  cannot be written is `nil`.
  """
  @spec constant(binary()) :: {SQLExpr.t(), binary() | nil} | nil
  def constant(body) do
    if SQLMask.match?(@constant, body) do
      expr = constant_expr(body)
      {expr, rendered(expr, nil)}
    end
  end

  @spec constant_expr(binary()) :: SQLExpr.t()
  defp constant_expr(body) do
    cond do
      SQLLiteral.string?(body) ->
        {:lit, SQLLiteral.body(body)}

      name = SQLLiteral.param_name(body) ->
        {:param, name}

      true ->
        {:ok, expr} = SQLExpr.parse(body)
        expr
    end
  end

  @spec rendered(SQLExpr.t(), binary() | nil) :: binary() | nil
  defp rendered(expr, qualifier) do
    SQLExpr.render(expr, qualifier, :drop)
  catch
    :unrenderable -> nil
  end

  # An item with no alias is named by the engine; a name the double cannot write is refused,
  # and an alias spares the question. The refusal is not made where the item is read: the
  # engine's own errors for the rest of the query (a function of the wrong type in another
  # item) come before the answer it computes, and so before this refusal. The item is given a
  # name no query can write, and `check_named/1` refuses it once the query has planned.
  @unnamed "\u0000unnamed\u0000"

  @doc "Whether an output column name is a placeholder for an unrenderable default name."
  @spec unnamed?(term()) :: boolean()
  def unnamed?(name), do: is_binary(name) and String.starts_with?(name, @unnamed)

  @doc """
  The output name of select item `col`: its `alias_name`, else the name
  `default` writes for it. A `default` that throws `:unrenderable` has the name of an item
  that `check_named/1` refuses.
  """
  @spec output_name(binary(), binary() | nil, (-> binary())) :: {:ok, binary()}
  def output_name(_col, alias_name, _default) when is_binary(alias_name), do: {:ok, alias_name}

  def output_name(col, nil, default) do
    {:ok, default.()}
  catch
    :unrenderable ->
      {:ok, @unnamed <> col}
  end

  @doc "The output column names of a query's explicit select list (`[]` for `SELECT *`)."
  @spec output_names(map()) :: [binary()]
  def output_names(query) do
    Enum.map(
      (query.projection_columns || []) ++ (query.select_columns || []),
      &column_output/1
    ) ++
      (query.distinct_columns || [])
  end

  @doc "The expressions in the query's projection list (`SELECT expr, ...`)."
  @spec projected_exprs(map()) :: [SQLExpr.t()]
  def projected_exprs(query) do
    for {expr, _output} <- query.projection_columns || [], is_tuple(expr), do: expr
  end

  @doc "The expressions in the query's aggregate select list (`query.select_columns`)."
  @spec select_exprs(map()) :: [SQLExpr.t()]
  def select_exprs(query), do: Enum.flat_map(query.select_columns || [], &column_exprs/1)

  @doc "The expressions in the query's `HAVING` clause (`query.having`)."
  @spec having_exprs(map()) :: [SQLExpr.t()]
  def having_exprs(%{having: %{nodes: nodes, aggs: aggs}}) do
    Enum.flat_map(aggs, fn {_name, column} -> column_exprs(column) end) ++
      SQLWhere.conjunction_exprs(nodes)
  end

  def having_exprs(_query), do: []

  @spec column_exprs(tuple()) :: [SQLExpr.t()]
  defp column_exprs({:aggregate, _agg, expr, _output}), do: [expr]

  defp column_exprs({:expression, expr, aggs, _output}),
    do: Enum.flat_map(aggs, fn {_name, column} -> column_exprs(column) end) ++ [expr]

  defp column_exprs(_column), do: []

  @doc "The expressions in the query's `ORDER BY` clause."
  @spec ordered_exprs(map()) :: [SQLExpr.t()]
  def ordered_exprs(query) do
    for {{:expr, expr}, _direction} <- query.order_by, do: expr
  end

  @doc "The expressions in the query's `GROUP BY` clause (`query.group_by_columns`)."
  @spec grouped_exprs(map()) :: [SQLExpr.t()]
  def grouped_exprs(query) do
    for {:expr, expr} <- query.group_by_columns || [], do: expr
  end

  @doc "Every expression a query holds, in the order written."
  @spec expressions(map()) :: [SQLExpr.t()]
  def expressions(query) do
    projected_exprs(query) ++
      select_exprs(query) ++
      SQLWhere.conjunction_exprs(query.where) ++
      grouped_exprs(query) ++
      having_exprs(query) ++
      ordered_exprs(query)
  end

  @doc """
  The refusal of a query with a select item whose name the engine gives and the double cannot
  write (see `output_name/3`), or `:ok`.
  """
  @spec check_named(map()) :: :ok | {:error, map()}
  def check_named(query) do
    case Enum.find(output_names(query), &unnamed?/1) do
      nil ->
        :ok

      @unnamed <> col ->
        {:error,
         SQLError.refusal(
           "the name the engine gives this select item cannot be written here (it holds a " <>
             "column of a joined table, or a cast the double does not write in a name); " <>
             "add AS alias: " <> col
         )}
    end
  end

  @spec parse_constant_column(binary(), {SQLExpr.t(), binary() | nil}, binary() | nil) ::
          {:ok, column()} | {:error, map()}
  defp parse_constant_column(col, {expr, default}, alias_name) do
    with {:ok, output} <-
           output_name(col, alias_name, fn -> default || throw(:unrenderable) end) do
      {:ok, {:constant, constant_value(expr), output}}
    end
  end

  @spec constant_value(SQLExpr.t()) :: term()
  defp constant_value({kind, value}) when kind in [:lit, :uint], do: value
  defp constant_value({:param, _name} = param), do: param

  # FIRST()/LAST() are InfluxQL selectors, not SQL functions: the engine
  # fails planning, suggesting some other function by edit distance. The
  # double names one, always the same.
  @spec invalid_function(binary()) :: map()
  defp invalid_function(call) do
    name = call |> String.replace(~r/\s*\($/u, "") |> String.downcase()

    SQLError.planning(
      "Invalid function '#{name}'.\nDid you mean '#{Map.fetch!(@influxql_only_functions, name)}'?"
    )
  end

  # Parse: first_value(field ORDER BY col [ASC|DESC])  (and last_value).
  #
  # Direction is folded into the aggregate atom at parse time: `:first` always
  # means "the point with the smallest ordering value" and `:last` the largest,
  # so first_value(... DESC) and last_value(... ASC) share one executor.
  #
  # ORDER BY is mandatory. DataFusion returns an arbitrary group member when it
  # is omitted, which the double cannot reproduce — accepting the query would
  # certify a non-deterministic result.
  @spec parse_ordered_agg_column(binary(), binary(), binary() | nil, binary() | nil) ::
          {:ok, column()} | {:error, term()}
  defp parse_ordered_agg_column(col, body, alias_name, qualifier) do
    case Regex.named_captures(@ordered_agg_pattern, body) do
      %{"func" => func, "field" => field, "ordering" => ordering, "direction" => direction}
      when ordering != "" ->
        ordered_aggregate(col, {func, field, ordering, direction}, alias_name, qualifier)

      %{"func" => func} ->
        {:error,
         SQLError.refusal(
           "#{func}() needs ORDER BY inside the call: InfluxDB v3 returns an " <>
             "arbitrary row from the group without one, which this test double " <>
             "cannot reproduce. Write #{func}(field ORDER BY time): #{col}"
         )}

      nil ->
        {:error, SQLError.refusal("invalid aggregate: #{col}")}
    end
  end

  # A number or a keyword is no column (`first_value(1e3 ORDER BY time)` takes a constant,
  # which the double does not model).
  @spec ordered_aggregate(
          binary(),
          {binary(), binary(), binary(), binary()},
          binary() | nil,
          binary() | nil
        ) :: {:ok, column()} | {:error, term()}
  defp ordered_aggregate(col, {func, field, ordering, direction}, alias_name, qualifier) do
    field = SQLLiteral.unparenthesize(field)
    ordering = SQLLiteral.unparenthesize(ordering)

    if SQLLiteral.column_token?(field) and SQLLiteral.column_token?(ordering) do
      {field, ordering} = {name(field), name(ordering)}

      with {:ok, output} <-
             output_name(col, alias_name, fn ->
               ordered_name(func, field, ordering, direction, qualifier)
             end) do
        {:ok, {:ordered_aggregate, ordered_agg_end(func, direction), field, ordering, output}}
      end
    else
      {:error, SQLError.refusal("invalid aggregate: #{col}")}
    end
  end

  @spec ordered_name(binary(), binary(), binary(), binary(), binary() | nil) :: binary()
  defp ordered_name(func, field, ordering, direction, qualifier) do
    order =
      if String.upcase(direction) == "DESC", do: "DESC NULLS FIRST", else: "ASC NULLS LAST"

    "#{String.downcase(func)}(#{column_name(field, qualifier)}) ORDER BY " <>
      "[#{column_name(ordering, qualifier)} #{order}]"
  end

  @spec column_name(binary(), binary() | nil) :: binary()
  defp column_name(column, qualifier), do: SQLExpr.render({:field, column}, qualifier, :drop)

  @spec ordered_agg_end(binary(), binary()) :: :first | :last
  defp ordered_agg_end(func, direction) do
    case {String.downcase(func), String.upcase(direction)} do
      {"first_value", "DESC"} -> :last
      {"first_value", _asc} -> :first
      {"last_value", "DESC"} -> :first
      {"last_value", _asc} -> :last
    end
  end

  # Parse a bare grouping column: `name` or `name AS alias`.
  @spec parse_grouping_column(binary(), binary() | nil) :: {:ok, column()}
  defp parse_grouping_column(body, alias_name) do
    source = name(body)
    {:ok, {:grouping_column, source, alias_name || source}}
  end

  # Parse: DATE_BIN(INTERVAL 'N unit', time) [AS alias]
  @spec parse_date_bin_column(binary(), binary(), binary() | nil, binary() | nil) ::
          {:ok, column()} | {:error, term()}
  defp parse_date_bin_column(col, body, alias_name, qualifier) do
    case date_bin_time_interval(body) do
      interval when is_binary(interval) ->
        with {:ok, output} <-
               output_name(col, alias_name, fn -> date_bin_name(interval, qualifier) end) do
          {:ok, {:time_bucket, output}}
        end

      nil ->
        {:error, SQLError.refusal("invalid DATE_BIN: #{col}")}
    end
  end

  @doc "Extracts the interval literal from `DATE_BIN(INTERVAL '<interval>', time)`, or `nil`."
  @spec date_bin_time_interval(binary()) :: binary() | nil
  def date_bin_time_interval(text) do
    unwrapped = text |> String.trim() |> SQLLiteral.unparenthesize()

    case Regex.run(
           ~r/(?i)^\s*DATE_BIN\s*\(\s*((?:\(\s*)*INTERVAL\s*'[^']+'(?:\s*\))*)\s*,\s*(.+?)\s*\)\s*$/u,
           unwrapped
         ) do
      [_full, interval_arg, time_arg] ->
        with [_all, interval] <-
               Regex.run(
                 ~r/(?i)^\s*INTERVAL\s*'([^']+)'\s*$/u,
                 SQLLiteral.unparenthesize(interval_arg)
               ),
             "time" <- SQLLiteral.plain_column(time_arg) do
          interval
        else
          _no_match -> nil
        end

      nil ->
        nil
    end
  end

  # The engine writes the interval as months, days and nanoseconds: a unit of
  # days is days, anything shorter nanoseconds (verified).
  @spec date_bin_name(binary(), binary() | nil) :: binary()
  defp date_bin_name(interval, qualifier) do
    {days, nanoseconds} =
      case Regex.run(~r/^\s*([0-9]+)\s+(days?)\s*$/iu, interval) do
        [_full, count, _unit] -> {String.to_integer(count), 0}
        nil -> {0, interval_nanoseconds(interval)}
      end

    format_date_bin(days, nanoseconds, qualifier)
  end

  @doc "Formats DataFusion's `date_bin(IntervalMonthDayNano(...), <time>)` expression name."
  @spec format_date_bin(non_neg_integer(), non_neg_integer(), binary() | nil) :: binary()
  def format_date_bin(days, nanoseconds, qualifier) do
    interval_text =
      "IntervalMonthDayNano { months: 0, days: #{days}, nanoseconds: #{nanoseconds} }"

    ~s|date_bin(IntervalMonthDayNano("#{interval_text}"),#{column_name("time", qualifier)})|
  end

  @spec interval_nanoseconds(binary()) :: non_neg_integer()
  defp interval_nanoseconds(interval) do
    case SQLTime.interval(interval) do
      {:ok, nanoseconds} -> nanoseconds
      {:error, _reason} -> throw(:unrenderable)
    end
  end

  # Parse: AGG(field) [AS alias].
  # COUNT(*) is special-cased — it counts rows regardless of field nullity
  # (matching real InfluxDB v3 / SQL semantics), so it doesn't fit the
  # one-expression shape used for the other aggregates.
  @spec parse_agg_column(binary(), binary(), binary() | nil, binary() | nil) ::
          {:ok, column()} | {:error, term()}
  defp parse_agg_column(col, body, alias_name, qualifier) do
    count_star = ~r/(?i)^\s*COUNT\s*\(\s*\*\s*\)\s*$/u
    distinct = ~r/(?i)^\s*(COUNT|SUM)\s*\(\s*DISTINCT(?:\s+|\s*(?=\())(.+?)(?<=\S)\s*\)\s*$/us

    cond do
      Regex.match?(count_star, body) ->
        with {:ok, output} <- output_name(col, alias_name, fn -> "count(*)" end) do
          {:ok, {:count_star, output}}
        end

      match = Regex.run(distinct, body) ->
        [_full, func, argument] = match
        distinct_column(col, String.downcase(func), argument, alias_name, qualifier)

      true ->
        parse_agg_column_arg(col, body, alias_name, qualifier)
    end
  end

  # `COUNT(DISTINCT x)` and `SUM(DISTINCT x)`: of a column, of a constant (`1`, `-1`, `NULL`,
  # `true`: one value over any rows, none over none) or of any expression. A leading `+` is
  # the engine's no-op (`+n` is the column `n`).
  @spec distinct_column(binary(), binary(), binary(), binary() | nil, binary() | nil) ::
          {:ok, column()} | {:error, term()}
  defp distinct_column(col, "count", word, alias_name, qualifier) do
    unwrapped = SQLLiteral.unparenthesize(word)

    case plus_expression(word) do
      {:ok, {:field, _name} = expr} ->
        if SQLLiteral.name_token?(unwrapped),
          do: count_distinct_field(col, unwrapped, alias_name, qualifier),
          else: distinct_expression(col, :count_distinct, expr, alias_name, qualifier)

      {:ok, expr} ->
        distinct_expression(col, :count_distinct, expr, alias_name, qualifier)

      {:error, _reason} ->
        {:error, SQLError.refusal("invalid aggregate: #{col}")}
    end
  end

  defp distinct_column(col, "sum", word, alias_name, qualifier) do
    case plus_expression(word) do
      {:ok, expr} -> distinct_expression(col, :sum_distinct, expr, alias_name, qualifier)
      {:error, _reason} -> {:error, SQLError.refusal("invalid aggregate: #{col}")}
    end
  end

  @spec count_distinct_field(binary(), binary(), binary() | nil, binary() | nil) ::
          {:ok, column()} | {:error, term()}
  defp count_distinct_field(col, word, alias_name, qualifier) do
    column = name(word)

    with {:ok, output} <-
           output_name(col, alias_name, fn ->
             "count(DISTINCT #{column_name(column, qualifier)})"
           end) do
      {:ok, {:count_distinct, column, output}}
    end
  end

  @spec distinct_expression(
          binary(),
          :count_distinct | :sum_distinct,
          SQLExpr.t(),
          binary() | nil,
          binary() | nil
        ) :: {:ok, column()} | {:error, term()}
  defp distinct_expression(col, agg, expr, alias_name, qualifier) do
    function = agg |> Atom.to_string() |> String.replace_suffix("_distinct", "")

    with {:ok, output} <-
           output_name(col, alias_name, fn ->
             "#{function}(DISTINCT #{SQLExpr.render(expr, qualifier, :drop)})"
           end) do
      {:ok, {:aggregate, agg, expr, output}}
    end
  end

  # The argument with its leading `+` signs as the unary plus (a number's own sign is part of
  # the number).
  @spec plus_expression(binary()) :: {:ok, SQLExpr.t()} | {:error, term()}
  defp plus_expression(text) do
    {signs, rest} = split_plus(text, 0)

    with {:ok, expr} <- SQLExpr.parse(rest) do
      {:ok, if(number?(expr), do: expr, else: wrap_plus(expr, signs))}
    end
  end

  @spec split_plus(binary(), non_neg_integer()) :: {non_neg_integer(), binary()}
  defp split_plus(text, count) do
    case Regex.run(~r/\A\s*\+(.*)\z/s, text) do
      [_all, rest] -> split_plus(rest, count + 1)
      nil -> {count, String.trim(text)}
    end
  end

  @spec number?(SQLExpr.t()) :: boolean()
  defp number?({:lit, value}), do: is_number(value)
  defp number?({:uint, _value}), do: true
  defp number?(_expr), do: false

  @spec wrap_plus(SQLExpr.t(), non_neg_integer()) :: SQLExpr.t()
  defp wrap_plus(expr, 0), do: expr
  defp wrap_plus(expr, count), do: wrap_plus({:pos, expr}, count - 1)

  # One argument, which may be an arithmetic expression over fields and
  # numeric literals (`SUM(value * value)`), as the real engine allows.
  # `AVG(field, other)` is not SQL: the expression parser rejects the comma.
  @spec parse_agg_column_arg(binary(), binary(), binary() | nil, binary() | nil) ::
          {:ok, column()} | {:error, term()}
  defp parse_agg_column_arg(col, body, alias_name, qualifier) do
    one_arg = ~r/(?i)^\s*(#{@plain_alternation})\s*\((.+)\)\s*$/su

    # `DISTINCT +n` is the engine's `DISTINCT` of `+n`, which reads as the sum of a column
    # `distinct` and `n`: only `COUNT` and `SUM` take a `DISTINCT` (see `distinct_column/5`).
    case Regex.run(one_arg, body) do
      [_full, func, expr_str] ->
        if Regex.match?(~r/\A\s*DISTINCT(?![\p{L}\p{N}_$])/iu, expr_str),
          do: {:error, SQLError.refusal("invalid aggregate: #{col}")},
          else: parse_agg_expr(col, func, expr_str, alias_name, qualifier)

      nil ->
        {:error, SQLError.refusal("invalid aggregate: #{col}")}
    end
  end

  @spec parse_agg_expr(binary(), binary(), binary(), binary() | nil, binary() | nil) ::
          {:ok, column()} | {:error, term()}
  defp parse_agg_expr(col, func, expr_str, alias_name, qualifier) do
    case SQLExpr.parse(expr_str) do
      {:ok, expr} ->
        agg = Map.fetch!(@plain_aggregates, String.downcase(func))

        {:ok, output} =
          output_name(col, alias_name, fn ->
            "#{String.downcase(func)}(#{SQLExpr.render(expr, qualifier, :drop)})"
          end)

        {:ok, {:aggregate, agg, expr, output}}

      {:error, _reason} ->
        {:error, SQLExpr.refusal("aggregate", col, expr_str)}
    end
  end

  # Parse: selector_first|last|min|max(field, time)[['value' | 'time']] [AS alias].
  # selector_first/last pick the row with the smallest/largest second
  # argument; selector_min/max pick the row with the smallest/largest field.
  @spec parse_selector_column(binary(), binary(), binary() | nil, binary() | nil) ::
          {:ok, column()} | {:error, term()}
  defp parse_selector_column(col, body, alias_name, qualifier) do
    with [_full, kind, field, ordering | access] <- Regex.run(@selector_pattern, body),
         field = SQLLiteral.unparenthesize(field),
         ordering = SQLLiteral.unparenthesize(ordering),
         true <- SQLLiteral.name_token?(field) and SQLLiteral.name_token?(ordering) do
      selector = selector_kind(kind)
      access = List.first(access, "")
      literal = literal_type(ordering)
      constant = literal_type(field)
      {field, ordering} = {name(field), name(ordering)}

      # A constant argument is the planner's error or the double's refusal (see
      # `selector_error/1`), found once the columns are: the column reads as `time` until
      # then. The engine names it as the constant it is, which tells it from `time`.
      shown = {{field, constant}, {ordering, literal}}

      {field, ordering} =
        {if(constant, do: "time", else: field), if(literal, do: "time", else: ordering)}

      with {:ok, output} <-
             output_name(col, alias_name, fn ->
               selector_name(kind, shown, access, qualifier)
             end) do
        # Without a subscript the engine returns the whole struct.
        kind = selector_access(access)
        {:ok, {:selector, selector, field, ordering, kind, output}}
      end
    else
      _no_match ->
        {:error,
         SQLError.refusal(
           "selector functions are supported as " <>
             "selector_first|last|min|max(field, time)[['value' | 'time']] [AS alias]: #{col}"
         )}
    end
  end

  @spec selector_kind(binary()) :: :first | :last | :min | :max
  defp selector_kind(kind) do
    case String.downcase(kind) do
      "first" -> :first
      "last" -> :last
      "min" -> :min
      "max" -> :max
    end
  end

  # Without a subscript the engine returns the whole struct.
  @spec selector_access(binary()) :: :value | :time | :struct
  defp selector_access(access) do
    case String.downcase(access) do
      "" -> :struct
      "value" -> :value
      "time" -> :time
    end
  end

  # The type of an argument written as a constant rather than as a column: an integer is the
  # narrowest of `Int64` and `UInt64` it fits, else a `Float64`, as is a number with an
  # exponent (`1e3`).
  @spec literal_type(binary()) :: binary() | nil
  defp literal_type(text) do
    cond do
      Regex.match?(~r/\A\d+\z/, text) -> SQLLimits.integer_type(String.to_integer(text))
      Regex.match?(~r/\A\d+[eE]\d+\z/, text) -> "Float64"
      String.downcase(text) == "null" -> "Null"
      String.downcase(text) in ["true", "false"] -> "Boolean"
      true -> nil
    end
  end

  @doc """
  The planner's error for a selector whose second argument is a constant, which it raises
  once the table and the columns of the statement are found, or `nil`. A selector over a
  constant first argument is the engine's struct of that constant and the time of a row, and
  which row decides it is not modelled: that is the double's refusal, at the same place.
  """
  @spec selector_error(binary()) :: map() | nil
  def selector_error(columns) do
    masked = SQLMask.mask(columns)

    ~r/(?i)(?<![\w$."])SELECTOR_(FIRST|LAST|MIN|MAX)\s*\(\s*#{@name}\s*,\s*#{@name}\s*\)/u
    |> Regex.scan(masked, return: :index)
    |> Enum.find_value(fn spans ->
      [call, selector, field, ordering] = Enum.map(spans, &SQLMask.cut(columns, &1))
      field = SQLLiteral.unparenthesize(field)
      ordering = SQLLiteral.unparenthesize(ordering)

      cond do
        type = literal_type(ordering) ->
          SQLError.selector_second_arg(String.downcase(selector), type)

        literal_type(field) ->
          SQLError.refusal(
            "a selector over a constant instead of a column is not modelled: #{call}"
          )

        true ->
          nil
      end
    end)
  end

  # An argument of a selector as the engine names it: a column by its name, a constant by its
  # type (`Int64(1)`).
  @spec shown_argument(binary(), binary() | nil, binary() | nil) :: binary()
  defp shown_argument(text, nil, qualifier), do: column_name(text, qualifier)
  defp shown_argument(_text, "Null", _qualifier), do: "NULL"
  defp shown_argument(text, type, _qualifier), do: "#{type}(#{text})"

  @spec selector_name(
          binary(),
          {{binary(), binary() | nil}, {binary(), binary() | nil}},
          binary(),
          binary() | nil
        ) :: binary()
  defp selector_name(kind, {{field, constant}, {ordering, literal}}, access, qualifier) do
    subscript = if access == "", do: "", else: "[#{access}]"

    "selector_#{String.downcase(kind)}(#{shown_argument(field, constant, qualifier)}," <>
      "#{shown_argument(ordering, literal, qualifier)})" <> subscript
  end
end
