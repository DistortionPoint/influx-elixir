defmodule InfluxElixir.Client.Local.SQLError do
  @moduledoc false
  # The error maps `InfluxElixir.Client.Local` answers a SQL query with: the
  # engine's own words under the engine's status, and the `Client.Local:`
  # refusal for what the double declines to model.
  #
  # Every constructor returns `%{status: status, body: body}`, the shape
  # `Client.HTTP` returns for a non-success response.

  alias InfluxElixir.Client.Local.SQLNativeType

  # How the bodies of the errors the engine's analyzer and optimizer find begin (`coercion/1`,
  # `between_coercion/2` and `simplify/1` write them with these, `analyzer?/1` reads them).
  @coercion "type_coercion\n"
  @optimizer "Optimizer rule "

  @typedoc "An HTTP-style error answer."
  @type t :: %{status: pos_integer(), body: binary()}

  @doc """
  The refusal of a query the double does not model. The `Client.Local: `
  prefix tells a reader that the double, not InfluxDB, declined.
  """
  @spec refusal(binary()) :: t()
  def refusal(message), do: %{status: 400, body: "Client.Local: " <> message}

  @doc "Throws `{:query_error, refusal(message)}`."
  @spec throw_refusal(binary()) :: no_return()
  def throw_refusal(message), do: throw({:query_error, refusal(message)})

  @doc "Throws `{:query_error, closed()}`."
  @spec throw_closed() :: no_return()
  def throw_closed, do: throw({:query_error, closed()})

  @doc """
  The engine's 405 answer for a feature that is not implemented:
  `This feature is not implemented: <message>`.
  """
  @spec not_implemented(binary()) :: t()
  def not_implemented(message),
    do: %{status: 405, body: "This feature is not implemented: " <> message}

  # The refusals of what the engine computes without a planning error: the double declines
  # to compute it (the cast of a number to text, of text to a timestamp), and the engine's
  # own answer is a value, or an error found when it runs the plan (the connection closes).
  # Whatever planning error the rest of the query has comes before it.
  #
  # Each is one of a closed set of reasons, so that the refusal of a reason that is not in it
  # is a type error caught when the code is checked, not a failure when a query runs, and so
  # that `late?/1` knows exactly the words that were given out.
  @typedoc "A call a refusal names."
  @type call :: :coalesce | :nullif | :greatest | :least

  @typedoc "Why the double declines to compute what the engine computes."
  @type late_reason ::
          :case_condition
          | :case_time_text
          | :case_numbers
          | :compare_time_text
          | :timestamp_concat
          | {:distinct_time_text, :distinct | :not_distinct}
          | {:pattern_number, :like | :ilike, :tag_number | :number_tag}
          | {:no_common_type, :coalesce | :nullif, :integer | :float | :decimal, :tag | :text,
             :select | :where | :order_by}
          | {:numbers_not_combined, call()}
          | {:number_and_text, :greatest | :least}

  @late_messages Map.new(
                   [
                     {:case_condition,
                      "a CASE condition that is not a boolean: the engine casts it"},
                     {:case_numbers,
                      "a CASE whose results are an unsigned integer beside another number: the " <>
                        "engine's common type for them is not modelled"},
                     {:case_time_text,
                      "a CASE comparing time with text: the engine reads the text as a " <>
                        "timestamp, which is not modelled"},
                     {:compare_time_text,
                      "a comparison of time with text or another time in the select list: the " <>
                        "engine reads the other side as a timestamp, which is not modelled"},
                     {:timestamp_concat,
                      "a timestamp concatenated as text: the engine writes its nanoseconds, " <>
                        "which the double keeps only to the microsecond"}
                   ] ++
                     for(
                       {kind, word} <- [
                         distinct: "IS DISTINCT FROM",
                         not_distinct: "IS NOT DISTINCT FROM"
                       ],
                       do:
                         {{:distinct_time_text, kind},
                          "#{word} of a time and text that is not a literal: the engine reads " <>
                            "the text as a timestamp (an error or a closed connection), which " <>
                            "is not modelled"}
                     ) ++
                     for(
                       {pattern, word} <- [like: "LIKE", ilike: "ILIKE"],
                       {order, text} <- [
                         tag_number: "a tag and a number",
                         number_tag: "a number and a tag"
                       ],
                       do:
                         {{:pattern_number, pattern, order},
                          "#{word} of #{text}: the engine matches the number as text, which is " <>
                            "not modelled"}
                     ) ++
                     for(
                       {call, word} <- [coalesce: "COALESCE", nullif: "NULLIF"],
                       {family, shown} <- [
                         integer: "an integer",
                         float: "a float",
                         decimal: "a decimal"
                       ],
                       {text, kind} <- [tag: "a tag", text: "text"],
                       {place, where_} <- [
                         select: "in a select list",
                         where: "in a WHERE",
                         order_by: "in an ORDER BY"
                       ],
                       do:
                         {{:no_common_type, call, family, text, place},
                          "#{word} of #{shown} with #{kind} #{where_}: the engine casts the " <>
                            "text to the number when it runs the plan (and closes the connection " <>
                            "when a value does not cast), which is not modelled"}
                     ) ++
                     for(
                       {call, word} <- [
                         coalesce: "COALESCE",
                         nullif: "NULLIF",
                         greatest: "greatest",
                         least: "least"
                       ],
                       do:
                         {{:numbers_not_combined, call},
                          "#{word} of numbers the double does not combine (an unsigned " <>
                            "integer beside another number)"}
                     ) ++
                     for(
                       call <- [:greatest, :least],
                       do:
                         {{:number_and_text, call},
                          "#{call} of a number and text: the engine casts the text to the " <>
                            "number when it runs the plan, which is not modelled"}
                     )
                 )

  @late_bodies Map.new(@late_messages, fn {_reason, message} ->
                 {"Client.Local: " <> message, true}
               end)

  @doc """
  The refusal of what the engine computes without a planning error (see `late?/1`).
  """
  @spec late_refusal(late_reason()) :: t()
  for {reason, message} <- @late_messages do
    def late_refusal(unquote(Macro.escape(reason))), do: refusal(unquote(message))
  end

  @doc "Whether an error is a refusal of what the engine computes without a planning error."
  @spec late?(term()) :: boolean()
  def late?(%{body: body}), do: is_map_key(@late_bodies, body)
  def late?(_error), do: false

  @doc """
  Whether an error is one the engine's analyzer (the type coercion pass) or its optimizer finds,
  which come before the planner's own errors of the query that reads the table they were found
  in, and after those of the expression itself.
  """
  @spec analyzer?(term()) :: boolean()
  def analyzer?(%{body: body}) when is_binary(body),
    do: String.starts_with?(body, [@coercion, @optimizer])

  def analyzer?(_error), do: false

  @doc "The engine's planning error, `Error during planning: <message>`."
  @spec planning(binary()) :: t()
  def planning(message), do: %{status: 400, body: "Error during planning: " <> message}

  @doc "The engine's planning error for a `$0` placeholder."
  @spec zero_placeholder(binary()) :: t()
  def zero_placeholder(text),
    do: planning("Invalid placeholder, zero is not a valid index: " <> text)

  @doc "The engine's planning error for `SELECT *` with no tables specified."
  @spec no_table_star() :: t()
  def no_table_star, do: planning("SELECT * with no tables specified is not valid")

  @doc "DataFusion's error message for unary `+` on a non-numeric, non-interval, non-timestamp operand."
  @spec unary_plus() :: binary()
  def unary_plus, do: "Unary operator '+' only supports numeric, interval and timestamp types"

  @doc """
  The engine's schema error when both a qualified and an unqualified field with the same name
  are present in a projection/ordering schema, status 500.
  """
  @spec ambiguous_field(binary(), binary()) :: t()
  def ambiguous_field(qualified, unqualified) do
    %{
      status: 500,
      body:
        "Schema error: Schema contains qualified field name #{qualified} and unqualified " <>
          "field name #{unqualified} which would be ambiguous"
    }
  end

  @doc "The engine's planning error when a selector's second argument is not a timestamp."
  @spec selector_second_arg(atom() | binary(), binary()) :: t()
  def selector_second_arg(selector, type),
    do: planning("selector_#{selector} second argument must be a timestamp, but got #{type}")

  @doc """
  The engine's planning error when two projected expressions have the same output name.
  """
  @spec duplicate_projection_name(
          binary(),
          non_neg_integer(),
          binary(),
          non_neg_integer()
        ) :: t()
  def duplicate_projection_name(first_shown, first_pos, second_shown, second_pos) do
    planning(
      "Projections require unique expression names but the expression \"#{first_shown}\" " <>
        "at position #{first_pos} and \"#{second_shown}\" at position #{second_pos} have the " <>
        "same name. Consider aliasing (\"AS\") one of them."
    )
  end

  @doc """
  A planning error found by the type coercion pass, which the engine wraps
  as `type_coercion\\ncaused by\\nError during planning: <message>`.
  """
  @spec coercion(binary()) :: t()
  def coercion(message),
    do: %{status: 400, body: @coercion <> "caused by\nError during planning: " <> message}

  @doc """
  A non-planning error (an `Internal error:` or `Execution error:`) wrapped by the type
  coercion pass (`type_coercion\\ncaused by\\n<message>`), status 500.
  """
  @spec type_coercion_500(binary()) :: t()
  def type_coercion_500(message),
    do: %{status: 500, body: @coercion <> "caused by\n" <> message}

  @doc """
  DataFusion's `Cannot infer common argument type for comparison operation <left> <op> <right>`
  message (`<>` is normalized to `!=`).
  """
  @spec comparison_message(binary(), binary(), binary()) :: binary()
  def comparison_message(left, op, right) do
    op = if op == "<>", do: "!=", else: op
    "Cannot infer common argument type for comparison operation #{left} #{op} #{right}"
  end

  @doc """
  DataFusion's function-signature mismatch message for an aggregate `fun` (`"avg"`, `"sum"`,
  `"median"`, `"stddev"`, `"var_samp"`, `"var_pop"`, ...) given an unsupported Arrow `type`.
  """
  @spec aggregate_signature_error(atom() | binary(), binary()) :: binary()
  def aggregate_signature_error(fun, type) do
    name = to_string(fun)
    no_function_matches(aggregate_head(name, type), name, type, aggregate_candidate(name))
  end

  defp aggregate_head("sum", type) do
    "Execution error: Function 'sum' user-defined coercion failed with " <>
      ~s|"Execution error: Sum not supported for #{unwrapped_dictionary(type)}"|
  end

  defp aggregate_head("avg", type) do
    "Execution error: Function 'avg' user-defined coercion failed with " <>
      ~s|"Error during planning: Avg does not support inputs of type #{unwrapped_dictionary(type)}."|
  end

  defp aggregate_head(agg, type) do
    "Function '#{agg}' expects NativeType::Numeric but received " <>
      "NativeType::#{SQLNativeType.native(type)}"
  end

  defp aggregate_candidate(agg) when agg in ["sum", "avg"], do: "#{agg}(UserDefined)"
  defp aggregate_candidate(agg), do: "#{agg}(Numeric(1))"

  defp unwrapped_dictionary("Dictionary(Int32, Utf8)"), do: "Utf8"
  defp unwrapped_dictionary(type), do: type

  @doc """
  The engine's type coercion error when a `CASE` `WHEN` condition cannot be converted to
  `Boolean`.
  """
  @spec when_coercion(binary()) :: t()
  def when_coercion(message) do
    %{
      status: 400,
      body:
        @coercion <>
          "caused by\nWHEN expressions in CASE couldn't be converted to common type (Boolean)\n" <>
          "caused by\nError during planning: " <> message
    }
  end

  @doc """
  DataFusion's `abs(...)` signature mismatch message (or just its head sentence when `bare?`
  is `true`).
  """
  @spec abs_error([binary()], boolean()) :: binary()
  def abs_error(types, bare? \\ false) do
    head =
      case types do
        [] ->
          "'abs' does not support zero arguments"

        [type] ->
          "Function 'abs' expects NativeType::Numeric but received " <>
            "NativeType::#{SQLNativeType.native(type)}"

        many ->
          "Function 'abs' expects 1 arguments but received #{length(many)}"
      end

    if bare?, do: head, else: no_function_matches(head, :abs, types, "abs(Numeric(1))")
  end

  @doc """
  Appends DataFusion's `No function matches the given name and argument types ...`
  tail and candidate function list to `head`.
  """
  @spec no_function_matches(binary(), binary() | atom(), [binary()] | binary(), binary()) ::
          binary()
  def no_function_matches(head, name, types, candidates) when is_list(types),
    do: no_function_matches(head, name, Enum.join(types, ", "), candidates)

  def no_function_matches(head, name, types, candidates) when is_binary(types) do
    head <>
      " No function matches the given name and argument types '#{name}(#{types})'. " <>
      "You might need to add explicit type casts.\n\tCandidate functions:\n\t" <> candidates
  end

  @doc "The head sentence of a function error, without any `No function matches...` candidate tail."
  @spec strip_candidates(binary()) :: binary()
  def strip_candidates(message),
    do: message |> String.split(" No function matches", parts: 2) |> hd()

  @doc """
  The engine's SQL tokenizer error at a position: `SQL error:
  TokenizerError("<message> at Line: <line>, Column: <column>")`.
  """
  @spec tokenizer(binary(), pos_integer(), pos_integer()) :: t()
  def tokenizer(message, line, column) do
    # The engine prints the error with Rust's Debug format, which escapes a
    # `"` or `\` inside the message (verified: `'\"'`).
    %{
      status: 400,
      body:
        ~s|SQL error: TokenizerError("#{debug_escape(message)} at Line: #{line}, Column: #{column}")|
    }
  end

  @doc """
  The engine's SQL parser error: `SQL error: ParserError("<message>")`, the
  message printed as Rust's Debug does (a double quote or a backslash
  escaped).
  """
  @spec parser(binary()) :: t()
  def parser(message) do
    %{status: 400, body: ~s|SQL error: ParserError("#{debug_escape(message)}")|}
  end

  @spec debug_escape(binary()) :: binary()
  defp debug_escape(message),
    do: message |> String.replace("\\", "\\\\") |> String.replace("\"", "\\\"")

  @doc """
  The engine's parser gives up on a statement nested deeper than its recursion limit of 50:
  `SQL error: RecursionLimitExceeded (current limit: 50)` (verified on 3.10.1).
  """
  @spec recursion() :: t()
  def recursion, do: %{status: 400, body: "SQL error: RecursionLimitExceeded (current limit: 50)"}

  @doc """
  An error the optimizer's `simplify_expressions` pass raises while it folds
  a constant (an unparseable timestamp string, an invalid regular
  expression): `Optimizer rule 'simplify_expressions' failed\\ncaused by\\n<message>`,
  status 500. It comes after the planner's own errors.
  """
  @spec simplify(binary(), pos_integer()) :: t()
  def simplify(message, status \\ 500),
    do: %{
      status: status,
      body: @optimizer <> "'simplify_expressions' failed\ncaused by\n" <> message
    }

  @doc """
  The Arrow kernel's error for the negation of the smallest integer of a type
  that the engine's interval analysis meets while it reads a `WHERE`'s
  constants, status 500. `text` is the integer, as printed (`-9223372036854775808`).
  """
  @spec overflow(binary()) :: t()
  def overflow(text),
    do: %{status: 500, body: "Arrow error: Arithmetic overflow: Overflow happened on: - " <> text}

  @doc """
  What `Client.HTTP` returns when the engine fails a query after it has sent
  `200`: it closes the connection mid-response. An integer divided by zero,
  an overflowing `abs`, a cast that cannot be performed and a bin of zero
  width fail this way.
  """
  @spec closed() :: {:connection_error, Mint.TransportError.t()}
  def closed, do: {:connection_error, %Mint.TransportError{reason: :closed}}

  @doc """
  The physical planner's error for a `WHERE` whose conjuncts on `time` leave
  no instant (`time > X AND time < X`), status 500.
  """
  @spec empty_range() :: t()
  def empty_range do
    %{
      status: 500,
      body:
        "External error: unexpected: provided filters on time column did not produce a " <>
          "valid set of boundaries"
    }
  end

  @doc """
  The engine's internal error for a `WHERE` that leaves a numeric column an
  empty interval (status 500), as raised for the first conjunct of the
  filter: a lower bound reads `lhs:Null, rhs:<type>`, an upper bound
  `lhs:<type>, rhs:Null`, and an `=` is the `intersectable` variant with a
  null on the left.
  """
  @spec interval(atom(), :int64 | :uint64 | :float64) :: t()
  def interval(op, type) do
    {verb, sides} =
      case op do
        :eq -> {"intersectable", "lhs:Null, rhs:#{interval_type(type)}"}
        op when op in [:gt, :gte] -> {"comparable", "lhs:Null, rhs:#{interval_type(type)}"}
        _upper -> {"comparable", "lhs:#{interval_type(type)}, rhs:Null"}
      end

    internal("Only intervals with the same data type are #{verb}, #{sides}.")
  end

  @doc """
  The engine's internal error for a division by zero that forces a column's
  interval to one value its other bounds leave out (`i / 0 = 1 AND i > 0`),
  status 500: the interval arithmetic of the division meets a null where it
  needs the column's type.
  """
  @spec division(:int64 | :uint64 | :float64) :: t()
  def division(type) do
    internal(
      "Intervals must have the same data type for division, lhs:Null, " <>
        "rhs:#{interval_type(type)}."
    )
  end

  @doc """
  Formats a message as DataFusion's `Internal error: <message>\\nThis issue was likely caused by a bug...`.
  """
  @spec internal_message(binary()) :: binary()
  def internal_message(message) do
    "Internal error: " <>
      message <>
      "\nThis issue was likely caused by a bug in DataFusion's code. Please help us to " <>
      "resolve this by filing a bug report in our issue tracker: " <>
      "https://github.com/apache/datafusion/issues"
  end

  @spec internal(binary()) :: t()
  defp internal(message), do: %{status: 500, body: internal_message(message)}

  @doc "The Arrow type name for an interval-analysis numeric column type (`:int64`, `:uint64`, `:float64`), or `nil`."
  @spec interval_type(:int64 | :uint64 | :float64 | term()) :: binary() | nil
  def interval_type(:int64), do: "Int64"
  def interval_type(:uint64), do: "UInt64"
  def interval_type(:float64), do: "Float64"
  def interval_type(_other), do: nil

  @doc """
  The Arrow kernel's error for an unsigned column cast to a signed type of
  `target` and compared with a negative number, status 500.
  """
  @spec cast_to_null(binary()) :: t()
  def cast_to_null(target),
    do: %{
      status: 500,
      body: "Arrow error: Cast error: Casting from #{target} to Null not supported"
    }

  @doc """
  The engine's internal error for a BETWEEN whose operand and bound have no
  common type (a type coercion error, status 500).
  """
  @spec between_coercion(binary(), binary()) :: t()
  def between_coercion(operand_type, bound_type) do
    type_coercion_500(
      internal_message(
        "Failed to coerce types #{operand_type} and #{bound_type} in BETWEEN expression."
      )
    )
  end
end
