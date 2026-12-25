defmodule InfluxElixir.Client.Local.SQLWhere do
  @moduledoc false
  # The `WHERE` clause of a SQL text: a boolean expression over predicates
  # (verified against InfluxDB 3 Core).
  #
  #     expr   := term (OR term)*
  #     term   := factor (AND factor)*
  #     factor := NOT factor | '(' expr ')' | predicate
  #
  # AND binds tighter than OR, as in SQL. The result is a conjunction list; OR
  # and NOT appear as nodes inside it, so a plain `a AND b` is still the flat
  # list every executor path already understands. A predicate is a comparison,
  # `IN`, `BETWEEN`, `LIKE` / `ILIKE`, a regular-expression match, `IS [NOT]
  # NULL` or a bare boolean column; a `$name` is kept as a node for
  # `InfluxElixir.Client.Local.SQLBind`.

  alias InfluxElixir.Client.Local.{
    SQLError,
    SQLExpr,
    SQLIdentifiers,
    SQLLimit,
    SQLMask,
    SQLPredicate
  }

  @typedoc "A predicate: operator, left operand, right side."
  @type clause :: SQLPredicate.clause()

  @typedoc """
  A WHERE conjunction is a list of nodes: a predicate, an `{:or, branches}`
  node whose branches are conjunctions, or a `{:not, conjunction}` node.
  """
  @type node_t :: clause() | {:or, [[node_t()]]} | {:not, [node_t()]}

  @typedoc """
  A `WHERE` as written, in binary nodes: `AND` and `OR` of two, a `NOT`, a
  predicate, or a constant `true` or `false`.
  """
  @type tree ::
          {:and, tree(), tree()}
          | {:or, tree(), tree()}
          | {:not, tree()}
          | {:leaf, clause()}
          | {:const, boolean()}

  @limit_start SQLLimit.start_source()

  @doc """
  Parses a stand-alone `WHERE ...` clause where no trailing `GROUP BY`, `HAVING`,
  `ORDER BY` or `LIMIT` clause may follow.
  """
  @spec only(binary()) :: {:ok, [node_t()]} | {:error, SQLError.t()}
  def only(rest) do
    if String.valid?(rest) do
      trimmed = String.trim(rest)

      case Regex.run(~r/\AWHERE\s+(.+)\z/isu, trimmed) do
        [_full, clauses_str] ->
          with {:ok, conj, _tree} <- parse_clauses(clauses_str), do: {:ok, conj}

        nil ->
          {:error, SQLError.refusal("unsupported WHERE clause: #{trimmed}")}
      end
    else
      {:error, SQLError.refusal("the SQL text is not valid UTF-8")}
    end
  end

  @doc """
  Both readings of the `WHERE ...` clause out of one parse: the conjunction list and
  the binary `AND`/`OR` tree (`nil` when there is no `WHERE`).
  """
  @spec parsed(binary()) :: {:ok, [node_t()], tree() | nil} | {:error, SQLError.t()}
  def parsed(rest) do
    if String.valid?(rest) do
      case SQLMask.run(
             ~r/(?i)(?<![\w$."])WHERE\s+(.+?)(?<=\S)(?:\s+GROUP\s+BY(?![\w$])|\s+#{SQLLimit.having_start_source()}|\s+ORDER\s+BY(?![\w$])|\s+#{@limit_start}|\s*$)/su,
             rest
           ) do
        [_full_match, clauses_str] -> parse_clauses(clauses_str)
        _no_match -> {:ok, [], nil}
      end
    else
      {:error, SQLError.refusal("the SQL text is not valid UTF-8")}
    end
  end

  @spec parse_clauses(binary()) :: {:ok, [node_t()], tree()} | {:error, map()}
  defp parse_clauses(str) do
    with {:ok, tokens} <- tokenize_where(str),
         {:ok, conj, tree, []} <- where_or(tokens),
         :ok <- lone_literal(tree) do
      {:ok, conj, tree}
    else
      {:ok, _conj, _tree, leftover} ->
        {:error, SQLError.refusal("unsupported WHERE clause: #{str} (#{stray(leftover)})")}

      {:error, _reason} = error ->
        error
    end
  end

  # A `WHERE` that is one literal which is no boolean is the planner's error.
  @spec lone_literal(tree()) :: :ok | {:error, SQLError.t()}
  defp lone_literal({:leaf, {:non_boolean, _operand, {expression, type}}}),
    do: {:error, SQLPredicate.non_boolean_error(expression, type)}

  defp lone_literal(_tree), do: :ok

  @typep where_token :: :lparen | :rparen | :and | :or | :not | {:pred, binary()}

  # Scans the clause text into grouping parentheses, the three keywords and
  # predicate text. Parentheses that belong to a predicate (`IN (...)`,
  # `now()`) and keywords that belong to one (`NOT IN`, `NOT LIKE`, the AND of
  # `BETWEEN a AND b`) stay inside its text; string literals are opaque.
  @spec tokenize_where(binary()) :: {:ok, [where_token()]} | {:error, map()}
  defp tokenize_where(str) do
    scan_where(str, %{
      buf: "",
      tail: "",
      depth: 0,
      case_depth: 0,
      between: false,
      distinct: false,
      tokens: []
    })
  end

  @spec scan_where(binary(), map()) :: {:ok, [where_token()]} | {:error, map()}
  defp scan_where(<<>>, state),
    do: {:ok, state |> flush_pred() |> Map.fetch!(:tokens) |> Enum.reverse()}

  defp scan_where(<<q, rest::binary>>, state) when q in [?', ?"] do
    case SQLIdentifiers.take_quoted(rest, q) do
      {:ok, body, after_quote} ->
        scan_where(after_quote, append(state, <<q>> <> body <> <<q>>, after_quote))

      :error ->
        {:error, SQLError.refusal("unterminated string literal in WHERE: #{rest}")}
    end
  end

  defp scan_where(<<"(", rest::binary>>, state) do
    if state.depth == 0 and String.trim(state.buf) == "" and grouping?(rest),
      do: scan_where(rest, emit(state, :lparen)),
      else: scan_where(rest, %{append(state, "(", rest) | depth: state.depth + 1})
  end

  defp scan_where(<<")", rest::binary>>, %{depth: 0} = state),
    do: scan_where(rest, state |> flush_pred() |> emit(:rparen))

  defp scan_where(<<")", rest::binary>>, state),
    do: scan_where(rest, %{append(state, ")", rest) | depth: state.depth - 1})

  defp scan_where(str, %{depth: 0} = state) do
    case {word_boundary?(state.buf), keyword_prefix(str)} do
      {true, {keyword, rest}} ->
        scan_keyword(keyword, rest, state)

      _not_a_keyword ->
        <<c::utf8, rest::binary>> = str
        scan_where(rest, append(state, <<c::utf8>>, rest))
    end
  end

  defp scan_where(<<c::utf8, rest::binary>>, state),
    do: scan_where(rest, append(state, <<c::utf8>>, rest))

  # The `AND`, `OR` or `NOT` (any case) the text starts with, as `{keyword, rest}`, when a
  # blank, a parenthesis or the end follows it. Read from the first bytes only: a pattern run
  # on the whole of the rest would check all of it for UTF-8 each time, which is quadratic.
  @spec keyword_prefix(binary()) :: {binary(), binary()} | nil
  defp keyword_prefix(str) do
    Enum.find_value(["AND", "OR", "NOT"], fn word ->
      size = byte_size(word)

      with <<head::binary-size(size), rest::binary>> <- str,
           true <- String.upcase(head, :ascii) == word,
           true <- keyword_end?(rest) do
        {word, rest}
      else
        _no_keyword -> nil
      end
    end)
  end

  defp keyword_end?(<<>>), do: true
  defp keyword_end?(<<c, _rest::binary>>), do: c in [?\s, ?\t, ?\n, ?\r, ?\v, ?\f, ?(]

  # A parenthesis that opens a predicate groups conditions when what follows
  # its closing one is the end, another closing parenthesis, `AND` or `OR`;
  # otherwise it is part of the predicate's text (`(n + 1) > 5`, `(n) IS NULL`).
  @spec grouping?(binary()) :: boolean()
  defp grouping?(rest) do
    case SQLMask.balanced(rest) do
      :error -> true
      {:ok, _body, tail} -> Regex.match?(~r/\A\s*(?:\z|\)|(?:AND|OR)(?=\s|\(|\z))/iu, tail)
    end
  end

  @spec scan_keyword(binary(), binary(), map()) :: {:ok, [where_token()]} | {:error, map()}
  defp scan_keyword("AND", rest, %{between: true} = state),
    do: scan_where(rest, %{append(state, "AND", rest) | between: false})

  defp scan_keyword(word, rest, %{case_depth: case_depth} = state)
       when case_depth > 0 and word in ["AND", "OR"],
       do: scan_where(rest, append(state, word, rest))

  # The right side of `IS [NOT] DISTINCT FROM` takes whatever follows it at
  # its depth, `AND` and `OR` included (verified: `n IS DISTINCT FROM 4 AND b`
  # is `n IS DISTINCT FROM (4 AND b)`).
  defp scan_keyword(word, rest, %{distinct: true} = state) when word in ["AND", "OR"],
    do: scan_where(rest, append(state, word, rest))

  defp scan_keyword("AND", rest, state), do: scan_where(rest, state |> flush_pred() |> emit(:and))
  defp scan_keyword("OR", rest, state), do: scan_where(rest, state |> flush_pred() |> emit(:or))

  # A leading NOT negates; one inside a predicate is `NOT IN` / `NOT LIKE` /
  # `NOT BETWEEN`.
  defp scan_keyword("NOT", rest, state) do
    if String.trim(state.buf) == "",
      do: scan_where(rest, emit(state, :not)),
      else: scan_where(rest, append(state, "NOT", rest))
  end

  @spec word_boundary?(binary()) :: boolean()
  defp word_boundary?(""), do: true

  defp word_boundary?(buf),
    do: String.ends_with?(buf, [" ", "\n", "\t", "\r", "(", ")", "'", "\""])

  # The keywords that change how the text after them is read are looked for at the end of the
  # predicate so far, and only in its last characters (`tail`): reading the whole of a long
  # predicate for every character added to it would be quadratic in its length.
  @tail_length 120

  @spec append(map(), binary(), binary()) :: map()
  defp append(state, text, rest) do
    buf = state.buf <> text
    tail = tail_of(state.tail <> text)

    # Only the end of a keyword at top level, with no word character following, can complete one
    # of them.
    if state.depth == 0 and closes_keyword?(text, rest) do
      case_depth = next_case_depth(state.case_depth, tail, rest)
      end_case? = case_depth < state.case_depth

      between =
        not end_case? and
          (state.between or Regex.match?(~r/(?<![\p{L}\p{N}_.$])BETWEEN\s*$/iu, tail))

      distinct =
        (state.distinct and
           not Regex.match?(~r/(?<![\p{L}\p{N}_.$])(?:THEN|ELSE|END)\s*$/iu, tail)) or
          Regex.match?(~r/(?<![\p{L}\p{N}_.$])IS\s+(?:NOT\s+)?DISTINCT\s+FROM\s*$/iu, tail)

      %{
        state
        | buf: buf,
          tail: tail,
          case_depth: case_depth,
          between: between,
          distinct: distinct
      }
    else
      %{state | buf: buf, tail: tail}
    end
  end

  @spec next_case_depth(non_neg_integer(), binary(), binary()) :: non_neg_integer()
  defp next_case_depth(case_depth, tail, rest) do
    cond do
      Regex.match?(~r/(?<![\p{L}\p{N}_.$])CASE\z/iu, tail) and SQLPredicate.opens_case?(rest) ->
        case_depth + 1

      case_depth > 0 and Regex.match?(~r/(?<![\p{L}\p{N}_.$])END\z/iu, tail) ->
        case_depth - 1

      true ->
        case_depth
    end
  end

  # `BETWEEN` and `THEN` end in `N`, `FROM` in `M`, `ELSE` in `E`, `END` in `D`, with no word
  # character after it.
  @spec closes_keyword?(binary(), binary()) :: boolean()
  defp closes_keyword?(text, rest),
    do: text in ["n", "N", "m", "M", "e", "E", "d", "D"] and not word_continues?(rest)

  @spec word_continues?(binary()) :: boolean()
  defp word_continues?(<<c::utf8, _rest::binary>>), do: SQLIdentifiers.word_char?(c) or c == ?$
  defp word_continues?(_rest), do: false

  # The last characters of a text, cut at a character.
  @spec tail_of(binary()) :: binary()
  defp tail_of(text) when byte_size(text) <= 2 * @tail_length, do: text

  defp tail_of(text) do
    cut = byte_size(text) - @tail_length
    <<_head::binary-size(^cut), rest::binary>> = text
    drop_partial(rest)
  end

  # A cut can land inside a multibyte character: its bytes are dropped.
  @spec drop_partial(binary()) :: binary()
  defp drop_partial(<<byte, rest::binary>>) when Bitwise.band(byte, 0xC0) == 0x80,
    do: drop_partial(rest)

  defp drop_partial(text), do: text

  @spec emit(map(), where_token()) :: map()
  defp emit(state, token), do: %{state | tokens: [token | state.tokens]}

  @spec flush_pred(map()) :: map()
  defp flush_pred(state) do
    case String.trim(state.buf) do
      "" ->
        %{state | buf: "", tail: "", case_depth: 0, between: false, distinct: false}

      text ->
        %{
          state
          | buf: "",
            tail: "",
            case_depth: 0,
            between: false,
            distinct: false,
            tokens: [{:pred, text} | state.tokens]
        }
    end
  end

  @typep parsed :: {:ok, [node_t()], tree(), [where_token()]} | {:error, map()}

  @spec where_or([where_token()]) :: parsed()
  defp where_or(tokens) do
    with {:ok, first, tree, rest} <- where_and(tokens) do
      where_collect_or(rest, [first], tree)
    end
  end

  defp where_collect_or([:or | rest], branches, tree) do
    with {:ok, branch, branch_tree, rest} <- where_and(rest),
         do: where_collect_or(rest, [branch | branches], {:or, tree, branch_tree})
  end

  defp where_collect_or(rest, [single], tree), do: {:ok, single, tree, rest}

  defp where_collect_or(rest, branches, tree),
    do: {:ok, [{:or, Enum.reverse(branches)}], tree, rest}

  @spec where_and([where_token()]) :: parsed()
  defp where_and(tokens) do
    with {:ok, first, tree, rest} <- where_factor(tokens) do
      where_collect_and(rest, first, tree)
    end
  end

  defp where_collect_and([:and | rest], conj, tree) do
    with {:ok, next, next_tree, rest} <- where_factor(rest),
         do: where_collect_and(rest, conj ++ next, {:and, tree, next_tree})
  end

  defp where_collect_and(rest, conj, tree), do: {:ok, conj, tree, rest}

  @spec where_factor([where_token()]) :: parsed()
  defp where_factor([:not | rest]) do
    with {:ok, conj, tree, rest} <- where_factor(rest),
         do: {:ok, [{:not, conj}], {:not, tree}, rest}
  end

  defp where_factor([:lparen | rest]) do
    case where_or(rest) do
      {:ok, conj, tree, [:rparen | rest]} -> {:ok, conj, tree, rest}
      {:ok, _conj, _tree, _rest} -> {:error, SQLError.refusal("unbalanced parenthesis in WHERE")}
      {:error, _reason} = error -> error
    end
  end

  # A constant predicate is no condition (`[]`, true for every row) or one no
  # row meets (an OR of nothing).
  defp where_factor([{:pred, text} | rest]) do
    case SQLPredicate.parse(text) do
      {:ok, :always} -> {:ok, [], {:const, true}, rest}
      {:ok, :never} -> {:ok, [{:or, []}], {:const, false}, rest}
      {:ok, clause} -> {:ok, [clause], {:leaf, clause}, rest}
      {:error, _reason} = error -> error
    end
  end

  defp where_factor(tokens),
    do: {:error, SQLError.refusal("unsupported WHERE clause (#{wanted(tokens)})")}

  # What stands where a condition is wanted, or after the last one.
  @spec wanted([where_token()]) :: binary()
  defp wanted([]), do: "the clause ends where a condition is expected"
  defp wanted([token | _rest]), do: "#{token_name(token)} stands where a condition is expected"

  @spec stray([where_token()]) :: binary()
  defp stray([token | _rest]), do: "#{token_name(token)} follows a complete condition"

  @spec token_name(where_token()) :: binary()
  defp token_name(:and), do: "AND"
  defp token_name(:or), do: "OR"
  defp token_name(:not), do: "NOT"
  defp token_name(:lparen), do: "("
  defp token_name(:rparen), do: ")"
  defp token_name({:pred, text}), do: text

  # ---------------------------------------------------------------------------
  # What a node reads
  # ---------------------------------------------------------------------------

  @doc "The columns a `WHERE` tree uses as a condition on their own (`WHERE b AND n > 1`)."
  @spec truthy_columns(tree()) :: [binary()]
  def truthy_columns({:leaf, {:truthy, column, _nil}}), do: [column]

  def truthy_columns({kind, left, right}) when kind in [:and, :or],
    do: truthy_columns(left) ++ truthy_columns(right)

  def truthy_columns({:not, inner}), do: truthy_columns(inner)
  def truthy_columns(_leaf), do: []

  @doc """
  Replaces the `{:leaf, clause}` nodes of `tree` with the predicates of `nodes`, in the order
  they were written, or `:error` when `tree` is `nil` or the leaf counts do not match.
  """
  @spec bind_leaves(tree() | nil, [node_t()]) :: {:ok, tree()} | :error
  def bind_leaves(nil, _nodes), do: :error

  def bind_leaves(tree, nodes) do
    {bound, rest} = put_leaves(tree, leaves(nodes))
    if rest == [], do: {:ok, bound}, else: :error
  catch
    :mismatch -> :error
  end

  @doc """
  Updates the leaf predicates of `tree` to match `nodes`, or returns `tree` unchanged.
  """
  @spec sync_tree(tree() | nil, [node_t()]) :: tree() | nil
  def sync_tree(tree, nodes) do
    case bind_leaves(tree, nodes) do
      {:ok, bound} -> bound
      :error -> tree
    end
  end

  @spec leaves([node_t()]) :: [clause()]
  defp leaves(nodes) do
    Enum.flat_map(nodes, fn
      {:or, branches} -> Enum.flat_map(branches, &leaves/1)
      {:not, conjunction} -> leaves(conjunction)
      clause -> [clause]
    end)
  end

  @spec put_leaves(tree(), [clause()]) :: {tree(), [clause()]}
  defp put_leaves({:leaf, _clause}, [leaf | rest]), do: {{:leaf, leaf}, rest}
  defp put_leaves({:leaf, _clause}, []), do: throw(:mismatch)
  defp put_leaves({:const, _value} = const, leaves), do: {const, leaves}

  defp put_leaves({:not, inner}, leaves) do
    {inner, rest} = put_leaves(inner, leaves)
    {{:not, inner}, rest}
  end

  defp put_leaves({op, left, right}, leaves) when op in [:and, :or] do
    {left, rest} = put_leaves(left, leaves)
    {right, rest} = put_leaves(right, rest)
    {{op, left, right}, rest}
  end

  @doc """
  The arithmetic expressions a node holds, in the order written: the operands
  of a predicate that are expressions, and those of every predicate inside an
  `OR` or a `NOT`.
  """
  @spec exprs(node_t()) :: [SQLExpr.t()]
  def exprs({:or, branches}), do: Enum.flat_map(branches, &conjunction_exprs/1)
  def exprs({:not, conjunction}), do: conjunction_exprs(conjunction)

  def exprs({op, left, right}),
    do: operand_exprs(left) ++ right_exprs(op, right)

  @doc "The same as `exprs/1` for each node of a conjunction."
  @spec conjunction_exprs([node_t()]) :: [SQLExpr.t()]
  def conjunction_exprs(conjunction), do: Enum.flat_map(conjunction, &exprs/1)

  @doc """
  The column references a node reads: a predicate's column operands and the
  columns inside its expressions.
  """
  @spec refs(node_t()) :: [SQLExpr.column_ref()]
  def refs({:or, branches}), do: Enum.flat_map(branches, &conjunction_refs/1)
  def refs({:not, conjunction}), do: conjunction_refs(conjunction)

  # The `NULL` literal read as a condition (`NULL = NULL`, `HAVING NULL`) never holds and reads
  # no column (not even `time`, which a table made by a `WITH` may not have).
  def refs({:eq, :null, nil}), do: []

  def refs({_op, left, _right} = clause) do
    own = if is_binary(left), do: [left], else: []
    own ++ Enum.flat_map(exprs(clause), &SQLExpr.columns/1)
  end

  @doc "The same as `refs/1` for each node of a conjunction."
  @spec conjunction_refs([node_t()]) :: [SQLExpr.column_ref()]
  def conjunction_refs(conjunction), do: Enum.flat_map(conjunction, &refs/1)

  @doc """
  The names of the columns a node reads: a predicate's column operands and the
  columns inside its expressions. A reference to a relation the query does
  not have is not one.
  """
  @spec columns(node_t()) :: [binary()]
  def columns(node), do: Enum.filter(refs(node), &is_binary/1)

  @doc "The same as `columns/1` for each node of a conjunction."
  @spec conjunction_columns([node_t()]) :: [binary()]
  def conjunction_columns(conjunction),
    do: Enum.filter(conjunction_refs(conjunction), &is_binary/1)

  @spec operand_exprs(term()) :: [SQLExpr.t()]
  defp operand_exprs({:expr, expr}), do: [expr]
  defp operand_exprs(_literal_or_column), do: []

  # The right side of a predicate: a pair for `BETWEEN`, a list for `IN`, one
  # operand for anything else.
  @spec right_operands(atom(), term()) :: [term()]
  defp right_operands(op, {low, high}) when op in [:between, :not_between], do: [low, high]
  defp right_operands(op, values) when op in [:in, :not_in], do: values
  defp right_operands(_op, operand), do: [operand]

  @spec right_exprs(atom(), term()) :: [SQLExpr.t()]
  defp right_exprs(op, right),
    do: op |> right_operands(right) |> Enum.flat_map(&operand_exprs/1)
end
