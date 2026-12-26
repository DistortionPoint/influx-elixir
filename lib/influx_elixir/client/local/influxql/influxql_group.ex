defmodule InfluxElixir.Client.Local.InfluxQLGroup do
  @moduledoc false
  import InfluxElixir.Client.Local.InfluxQLBlankRegex, only: [sigil_q: 2]
  import InfluxElixir.Client.Local.InfluxQLLex, only: [byte_at: 2]
  # The `GROUP BY` clause of an InfluxQL `SELECT` and the `fill()` after it, read
  # the way the engine's parser reads them (verified), with its errors at its
  # positions:
  #
  #   * a dimension is `time(every[, offset])`, `*` or `*::tag` / `*::field`
  #     (every tag of the measurement; the cast changes nothing), `/regex/` (the
  #     tags whose key matches, unanchored and case-sensitive), or a name, bare or
  #     double-quoted, with an optional `::type` (a cast changes nothing). A name
  #     that is a field groups by its values
  #   * only the first `time()` counts; a later one is read and ignored
  #   * a dimension that cannot be read ends the list at the comma before it
  #     (the statement is then left over from there); a first one that cannot
  #     is "invalid GROUP BY clause"
  #   * `every` and `offset` are durations (`1m`, `1h30m`), `offset` with an
  #     optional sign, `every` too; what a bucket of that size would need is
  #     decided when there are points to put in it (`InfluxQLBuckets`)
  #   * `fill(...)` follows the dimensions: `null`, `none`, `previous`, `linear`
  #     (any case) or a number (`1`, `-2`, `1.5`, `.5`, signed), blanks allowed
  #     inside; an option that is none of them is "invalid FILL option" where
  #     it starts, one that is read but not closed by `)` leaves the statement
  #     from `fill`
  #   * after the clause only `ORDER BY`, `LIMIT`, `OFFSET`, `SLIMIT`,
  #     `SOFFSET` or `tz(` may follow; anything else is left over
  #
  # What the double does not read is refused by name: a name that is `time`, a
  # dotted name, an integer for `every`, an offset that is not a duration.

  alias InfluxElixir.Client.Local.{
    Durations,
    InfluxQLBuckets,
    InfluxQLCheck,
    InfluxQLError,
    InfluxQLLex,
    InfluxQLRegex,
    InfluxQLText,
    InfluxQLTime,
    SQLLimits
  }

  require SQLLimits

  @typedoc "A dimension that is not `time()`."
  @type dimension :: {:tag, binary()} | :wildcard | {:regex, binary()}

  @typedoc "A parsed `GROUP BY`; `fill` is `nil` when the statement has none."
  @type t :: %{
          required(:dimensions) => [dimension()],
          required(:time) => nil | {integer(), integer()},
          required(:fill) => InfluxQLBuckets.fill() | nil,
          optional(:rewrite_error) => binary() | nil
        }

  @after_clause ~q/^(?:ORDER|LIMIT|OFFSET|SLIMIT|SOFFSET)(?![\w$.])|^tz\s*\(/i

  @doc """
  Reads the `GROUP BY` clause (and the `fill()` after it) of `masked_rest`, the
  text after `FROM <measurement>` with its literals masked; `whole` is the
  statement as sent and `at` where `masked_rest` starts in it.

  Returns `{result, masked_rest, rest}`: `result` is `:none` when the text has no
  `GROUP BY` in the place of one (the other checks read the text as it is),
  `{:ok, t()}`, or the error; the text comes back, masked and as sent, with the clause blanked
  to spaces, byte for byte, so that every position stays the engine's.
  """
  @spec extract(binary(), non_neg_integer(), binary()) ::
          {:none | {:ok, t()} | {:error, term()}, binary(), binary()}
  def extract(whole, at, masked_rest) do
    with [{from, length}] <- find_group_by(masked_rest),
         text = binary_part(whole, at, byte_size(masked_rest)),
         start = from + length,
         false <- blank?(text, start) do
      case clause(text, start, at, whole) do
        {:ok, group, stop} ->
          {{:ok, group}, blank(masked_rest, from, stop), blank(text, from, stop)}

        {:error, _error} = error ->
          size = byte_size(masked_rest)
          {error, blank(masked_rest, from, size), blank(text, from, size)}
      end
    else
      _not_a_clause -> {:none, masked_rest, binary_part(whole, at, byte_size(masked_rest))}
    end
  end

  @spec find_group_by(binary()) :: [{non_neg_integer(), non_neg_integer()}] | nil
  defp find_group_by(masked_rest) do
    ~q/(?<![\w$.])GROUP\s+BY(?![\w$.])/i
    |> Regex.scan(masked_rest, return: :index)
    |> Enum.find(fn [{from, _length}] ->
      plain_before?(binary_part(masked_rest, 0, from))
    end)
  end

  # What stands before `GROUP BY`: nothing, or a `WHERE` the keyword cannot be
  # part of (an operator or connective before it wants an operand, which a
  # reserved word is not), with no later clause (`ORDER`, `LIMIT`, `OFFSET`,
  # `SLIMIT`, `SOFFSET`, `fill(...)`, `tz(...)`) already in clause position.
  @later_clause ~q/(?<![\w$.])(?:(?:ORDER|S?LIMIT|S?OFFSET)(?![\w$.])|(?:fill|tz)\s*\()/i

  @spec plain_before?(binary()) :: boolean()
  defp plain_before?(before) do
    cond do
      before =~ ~q/^\s*$/ -> true
      later_clause_in?(before) -> false
      before =~ InfluxQLText.open_operand() -> false
      true -> before =~ ~q/^\s*WHERE(?:\s+\S|(?=#{InfluxQLText.operand_open_class()}))/i
    end
  end

  @spec later_clause_in?(binary()) :: boolean()
  defp later_clause_in?(before) do
    @later_clause
    |> Regex.scan(before, return: :index)
    |> Enum.any?(fn [{at, _size}] -> InfluxQLCheck.fill_clause_position?(before, at) end)
  end

  @spec blank?(binary(), non_neg_integer()) :: boolean()
  defp blank?(text, start),
    do:
      text |> binary_part(start, byte_size(text) - start) |> InfluxQLLex.trim_both_blanks() == ""

  @spec blank(binary(), non_neg_integer(), non_neg_integer()) :: binary()
  defp blank(masked_rest, from, stop),
    do: InfluxQLText.blank_range(masked_rest, from, stop - from)

  # ---------------------------------------------------------------------------
  # Dimensions
  # ---------------------------------------------------------------------------

  @spec clause(binary(), non_neg_integer(), non_neg_integer(), binary()) ::
          {:ok, t(), non_neg_integer()} | {:error, term()}
  defp clause(text, start, at, whole) do
    ctx = %{text: text, at: at, whole: whole}

    first = InfluxQLLex.skip_blanks(text, start)

    with {:ok, dimensions, stop} <- dimensions(ctx, first, [], 0) do
      case fill(ctx, stop) do
        {:ok, fill, stop} -> leftover(ctx, stop, dimensions, fill)
        {:bad_option, pos} -> fail(ctx, :fill, pos)
      end
    end
  end

  # The dimensions, then where the list ends. `first` is the position of the
  # first dimension; a later one that cannot be read ends the list before its
  # comma.
  defp dimensions(ctx, pos, acc, count) do
    case dimension(ctx, pos) do
      {:ok, dimension, stop} ->
        after_blank = InfluxQLLex.skip_blanks(ctx.text, stop)

        if byte_at(ctx.text, after_blank) == ?, do
          dimensions(
            ctx,
            InfluxQLLex.skip_blanks(ctx.text, after_blank + 1),
            [dimension | acc],
            count + 1
          )
          |> backtrack([dimension | acc], stop)
        else
          {:ok, Enum.reverse([dimension | acc]), stop}
        end

      :none when count == 0 ->
        fail(ctx, :group, pos)

      :none ->
        :none

      {:error, _error} = error ->
        error
    end
  end

  # A dimension after a comma that could not be read ends the list before the
  # comma: the comma is the first thing left over.
  defp backtrack(:none, acc, stop), do: {:ok, Enum.reverse(acc), stop}
  defp backtrack(result, _acc, _stop), do: result

  @spec dimension(map(), non_neg_integer()) ::
          {:ok, term(), non_neg_integer()} | :none | {:error, term()}
  defp dimension(%{text: text} = ctx, pos) do
    rest = binary_part(text, pos, byte_size(text) - pos)

    cond do
      rest == "" -> :none
      String.starts_with?(rest, "*") -> wildcard(ctx, pos)
      String.starts_with?(rest, "/") -> regex(ctx, pos)
      String.starts_with?(rest, "\"") -> quoted(ctx, pos)
      time_call?(rest) -> time_call(ctx, pos)
      true -> bare(ctx, pos, rest)
    end
  end

  # `time` is a call where a blank, `(`, an operator, `;` or the end follows it; against `::` it
  # is a name with a cast, and against any other character (a carriage return included) it is a
  # name, whatever stands behind it is left over (verified for each ASCII character).
  @time_call Regex.compile!(
               "^time(?=\\z|[ \\t\\n;" <> InfluxQLText.operator_glue_chars() <> "])",
               "i"
             )

  defp time_call?(rest), do: Regex.match?(@time_call, rest)

  defp wildcard(ctx, pos) do
    after_star = pos + 1

    case cast(ctx, after_star, InfluxQLText.wildcard_types(), :wildcard_type) do
      {:ok, stop} -> {:ok, :wildcard, stop}
      other -> other
    end
  end

  defp regex(ctx, pos) do
    rest = binary_part(ctx.text, pos + 1, byte_size(ctx.text) - pos - 1)

    case InfluxQLRegex.take_regex(rest) do
      {:ok, pattern, size, _after_regex} ->
        {:ok, {:regex, pattern}, pos + size + 2}

      :unterminated ->
        fail(ctx, :unterminated_regex, byte_size(ctx.whole) - ctx.at, pos)
    end
  end

  defp quoted(ctx, pos) do
    rest = binary_part(ctx.text, pos + 1, byte_size(ctx.text) - pos - 1)

    case InfluxQLCheck.skip_literal(rest, ?", pos + 1) do
      {:ok, stop, _after} ->
        inside = binary_part(ctx.text, pos + 1, stop - pos - 2)
        dotted_or_named(ctx, InfluxQLText.unescape(inside), stop)

      {:invalid_escape, escape_at} ->
        fail(ctx, :escape_name, escape_at, pos)

      :unterminated ->
        fail(ctx, :unterminated_string, byte_size(ctx.whole) - ctx.at, pos)
    end
  end

  defp bare(ctx, pos, rest) do
    case Regex.run(~q/^[A-Za-z_][A-Za-z0-9_]*/, rest) do
      [word] ->
        if InfluxQLText.reserved_start(rest) != nil,
          do: :none,
          else: dotted_or_named(ctx, word, pos + byte_size(word))

      nil ->
        :none
    end
  end

  # A name directly against a `.` is a dotted name when a name follows (blanks allowed), which
  # the double does not read; with none it is no dimension.
  defp dotted_or_named(ctx, word, stop) do
    if byte_at(ctx.text, stop) == ?. do
      after_dot = binary_part(ctx.text, stop + 1, byte_size(ctx.text) - stop - 1)

      if InfluxQLLex.trim_blanks(after_dot) =~ ~q/^(?:[A-Za-z_]|")/,
        do: {:error, "unsupported InfluxQL (GROUP BY a dotted name)"},
        else: :none
    else
      named(ctx, word, stop)
    end
  end

  defp named(ctx, name, stop) do
    with {:ok, stop} <- cast(ctx, stop, InfluxQLText.cast_types(), :data_type),
         do: {:ok, {:tag, name}, stop}
  end

  # An optional `::type` right after a name; a type word must be followed by
  # something that cannot continue it.
  @spec cast(map(), non_neg_integer(), [binary()], atom()) ::
          {:ok, non_neg_integer()} | {:error, term()}
  defp cast(ctx, pos, types, kind) do
    if binary_part(ctx.text, pos, min(2, byte_size(ctx.text) - pos)) == "::" do
      rest = binary_part(ctx.text, pos + 2, byte_size(ctx.text) - pos - 2)
      alternatives = Enum.join(types, "|")

      case Regex.run(~q/^(?:#{alternatives})(?![\w:])#{InfluxQLText.keyword_end()}/i, rest) do
        [word] -> {:ok, pos + 2 + byte_size(word)}
        nil -> fail(ctx, kind, pos + 2)
      end
    else
      {:ok, pos}
    end
  end

  # ---------------------------------------------------------------------------
  # time(every[, offset])
  # ---------------------------------------------------------------------------

  defp time_call(ctx, pos) do
    after_word = pos + 4
    open = InfluxQLLex.skip_blanks(ctx.text, after_word)

    if byte_at(ctx.text, open) == ?(,
      do: interval(ctx, open + 1),
      else: fail(ctx, :time_call, after_word)
  end

  # The interval and the offset of `time()` are expressions the engine evaluates (`time(1m+1m)`,
  # `time((1m))`); the double reads durations only.
  @time_expression "unsupported InfluxQL (GROUP BY time() of an expression)"

  # A group that holds a number or a duration and is closed, in as many parentheses as are
  # written (`(1m)`, `((1m))`), or an operand after an operator.
  defp group_ahead?(text, pos),
    do: binary_part(text, pos, byte_size(text) - pos) =~ ~q/^\(+\s*[\d.][^()]*\)/

  defp operand_ahead?(text, pos),
    do: text |> binary_part(pos, byte_size(text) - pos) |> String.trim_leading() =~ ~q/^[\d.(]/

  defp interval(ctx, pos) do
    case duration(ctx.text, InfluxQLLex.skip_blanks(ctx.text, pos)) do
      {:ok, every, stop} ->
        after_interval(ctx, every, stop)

      {:integer, stop} ->
        integer_interval(ctx, stop)

      :big ->
        {:error, "unsupported InfluxQL (a duration beyond 64 bits)"}

      :none ->
        if group_ahead?(ctx.text, pos),
          do: {:error, @time_expression},
          else: fail(ctx, :time_interval, pos)
    end
  end

  # An integer for the interval reads, and then fails planning there: refused
  # by name when the call is otherwise whole, its parse error when it is not.
  defp integer_interval(ctx, stop) do
    case after_interval(ctx, 0, stop) do
      {:ok, _time, _stop} ->
        {:error, "unsupported InfluxQL (GROUP BY time() with an integer interval)"}

      error ->
        error
    end
  end

  defp after_interval(ctx, every, stop) do
    comma = InfluxQLLex.skip_blanks(ctx.text, stop)

    case byte_at(ctx.text, comma) do
      operator when operator in [?+, ?-, ?*, ?/] ->
        if operand_ahead?(ctx.text, comma + 1),
          do: {:error, @time_expression},
          else: fail(ctx, :time_close, stop)

      ?, ->
        offset(ctx, every, stop, InfluxQLLex.skip_blanks(ctx.text, comma + 1))

      ?) ->
        {:ok, {:time, {every, 0}}, comma + 1}

      _other ->
        fail(ctx, :time_close, stop)
    end
  end

  defp offset(ctx, every, interval_stop, pos) do
    case duration(ctx.text, pos) do
      {:ok, offset, stop} ->
        close = InfluxQLLex.skip_blanks(ctx.text, stop)

        if byte_at(ctx.text, close) == ?),
          do: {:ok, {:time, {every, offset}}, close + 1},
          else: fail(ctx, :time_close, stop)

      :big ->
        {:error, "unsupported InfluxQL (a duration beyond 64 bits)"}

      :none when pos < byte_size(ctx.text) ->
        refuse_offset(ctx, every, interval_stop, pos)

      _other ->
        fail(ctx, :time_close, interval_stop)
    end
  end

  defp refuse_offset(ctx, every, interval_stop, pos) do
    rest = binary_part(ctx.text, pos, byte_size(ctx.text) - pos)

    cond do
      group_ahead?(ctx.text, pos) ->
        {:error, @time_expression}

      rest =~ ~q/^now\s*\(/i ->
        {:error, "unsupported InfluxQL (GROUP BY time() offset of now())"}

      String.starts_with?(rest, "'") ->
        quoted_offset(ctx, every, pos, binary_part(rest, 1, byte_size(rest) - 1))

      true ->
        fail(ctx, :time_close, interval_stop)
    end
  end

  # A quoted offset is a timestamp the planner reads: one it cannot read is its
  # error (after the whole statement has been read), one it can is not
  # answered.
  defp quoted_offset(ctx, every, pos, after_quote) do
    case InfluxQLCheck.skip_literal(after_quote, ?', pos + 1) do
      {:ok, stop, _after} ->
        content = InfluxQLText.unescape(binary_part(ctx.text, pos + 1, stop - pos - 2))
        timestamp_offset(ctx, every, stop, content)

      {:invalid_escape, escape_at} ->
        fail(ctx, :escape_string, escape_at, pos)

      :unterminated ->
        fail(ctx, :unterminated_string, byte_size(ctx.whole) - ctx.at, pos)
    end
  end

  defp timestamp_offset(ctx, every, stop, content) do
    close = InfluxQLLex.skip_blanks(ctx.text, stop)

    cond do
      byte_at(ctx.text, close) != ?) ->
        fail(ctx, :time_close, stop)

      InfluxQLTime.classify(content) == :invalid ->
        quoted = "'" <> content <> "'"
        {:ok, {:time, {every, {:invalid, InfluxQLError.offset_error(quoted)}}}, close + 1}

      true ->
        {:error, "unsupported InfluxQL (GROUP BY time() with a timestamp offset)"}
    end
  end

  # A duration with an optional sign, as nanoseconds, or `:integer` for a plain
  # integer (the engine reads it as an interval and fails planning), or `:none`.
  @spec duration(binary(), non_neg_integer()) ::
          {:ok, integer(), non_neg_integer()} | {:integer, non_neg_integer()} | :big | :none
  defp duration(text, pos) do
    rest = binary_part(text, pos, byte_size(text) - pos)

    case Regex.run(~q/^([+-]?)((?:\d+(?:ns|ms|u|µ|s|m|h|d|w))+)/, rest) do
      [whole, sign, parts] ->
        total = Durations.total_ns(parts)

        if total > SQLLimits.int64_max(),
          do: :big,
          else: {:ok, if(sign == "-", do: -total, else: total), pos + byte_size(whole)}

      nil ->
        case Regex.run(~q/^[+-]?\d+/, rest) do
          [digits] -> {:integer, pos + byte_size(digits)}
          nil -> :none
        end
    end
  end

  # ---------------------------------------------------------------------------
  # fill(...)
  # ---------------------------------------------------------------------------

  # `fill` after the dimensions: `{:ok, fill | nil, stop}`; a `fill` that is
  # none (no parenthesis, an option that is not closed) is left over.
  @spec fill(map(), non_neg_integer()) ::
          {:ok, InfluxQLBuckets.fill() | nil, non_neg_integer()}
          | {:bad_option, non_neg_integer()}
  defp fill(ctx, stop) do
    pos = InfluxQLLex.skip_blanks(ctx.text, stop)
    rest = binary_part(ctx.text, pos, byte_size(ctx.text) - pos)

    with [word] <- Regex.run(~q/^fill(?![\w])/i, rest),
         open = InfluxQLLex.skip_blanks(ctx.text, pos + byte_size(word)),
         ?( <- byte_at(ctx.text, open) do
      fill_option(ctx, open + 1, stop)
    else
      _no_fill -> {:ok, nil, stop}
    end
  end

  defp fill_option(ctx, option_at, stop) do
    pos = InfluxQLLex.skip_blanks(ctx.text, option_at)
    rest = binary_part(ctx.text, pos, byte_size(ctx.text) - pos)

    case option(rest) do
      {:ok, fill, size} ->
        close = InfluxQLLex.skip_blanks(ctx.text, pos + size)

        if byte_at(ctx.text, close) == ?),
          do: {:ok, fill, close + 1},
          else: {:ok, nil, stop}

      :error ->
        {:bad_option, option_at}
    end
  end

  @doc """
  Reads the `fill(...)` that starts at `from` in `text` (the statement from where its clauses
  start), the way the clause is read after the dimensions or, with none, after the `WHERE`:
  `{:ok, stop}` where the call ends, `{:bad_option, pos}` for an option that is none of the
  engine's (`pos` is where the option starts) and `{:unclosed, from}` for one read but not
  closed by `)`, which leaves the statement from the `fill`.
  """
  @spec read_fill(binary(), non_neg_integer()) ::
          {:ok, non_neg_integer()}
          | {:bad_option, non_neg_integer()}
          | {:unclosed, non_neg_integer()}
  def read_fill(text, from) do
    case fill(%{text: text}, from) do
      {:ok, nil, _stop} -> {:unclosed, from}
      {:ok, _fill, stop} -> {:ok, stop}
      {:bad_option, _pos} = bad -> bad
    end
  end

  # The option of a `fill()`: a keyword, or a number whose sign may stand apart from its
  # digits (verified: `fill(- 1)` is `-1`, `fill(- - 1)` and `fill(- x)` are no options).
  @spec option(binary()) :: {:ok, InfluxQLBuckets.fill(), non_neg_integer()} | :error
  defp option(rest) do
    case Regex.run(
           ~q/^(?:(null|none|previous|linear)(?![\w])|([+-]?)[ \t\r\n]*(\d*\.\d+|\d+))/i,
           rest
         ) do
      [word, keyword] when keyword != "" and byte_size(word) > 0 ->
        {:ok, option_atom(String.downcase(keyword)), byte_size(word)}

      [word, "", sign, number] ->
        number(sign, number, byte_size(word))

      _other ->
        :error
    end
  end

  # The fill a keyword names, as a literal: an atom is never made from the statement's text.
  @spec option_atom(binary()) :: :null | :none | :previous | :linear
  defp option_atom("null"), do: :null
  defp option_atom("none"), do: :none
  defp option_atom("previous"), do: :previous
  defp option_atom("linear"), do: :linear

  @spec number(binary(), binary(), non_neg_integer()) ::
          {:ok, InfluxQLBuckets.fill(), non_neg_integer()} | :error
  defp number(sign, text, size) do
    if String.contains?(text, ".") do
      case text |> InfluxQLText.leading_zero() |> Float.parse() do
        {float, ""} when abs(float) < 1.0e308 -> {:ok, {:number, signed(sign, float)}, size}
        _other -> :error
      end
    else
      value = String.to_integer(text)

      if value > SQLLimits.int64_max(),
        do: :error,
        else: {:ok, {:number, signed(sign, value)}, size}
    end
  end

  defp signed("-", number), do: -number
  defp signed(_sign, number), do: number

  @doc """
  The option of a `fill()` that follows no `GROUP BY` (`nil` when there is
  none): it is read, and changes nothing.
  """
  @spec parse_loose_fill(binary() | nil) ::
          {:ok, InfluxQLBuckets.fill() | nil} | {:error, binary()}
  def parse_loose_fill(nil), do: {:ok, nil}

  def parse_loose_fill(option) do
    case option(InfluxQLLex.trim_both_blanks(option)) do
      {:ok, fill, _size} -> {:ok, fill}
      :error -> {:error, "unsupported InfluxQL (fill(#{InfluxQLLex.trim_both_blanks(option)}))"}
    end
  end

  # ---------------------------------------------------------------------------
  # What follows
  # ---------------------------------------------------------------------------

  defp leftover(ctx, stop, dimensions, fill) do
    pos = InfluxQLLex.skip_blanks(ctx.text, stop)
    rest = binary_part(ctx.text, pos, byte_size(ctx.text) - pos)

    if rest == "" or rest =~ @after_clause do
      times = for {:time, time} <- dimensions, do: time
      others = for dimension <- dimensions, not match?({:time, _time}, dimension), do: dimension
      {time, rewrite_error} = first_time(times)

      {:ok, %{dimensions: others, time: time, fill: fill, rewrite_error: rewrite_error}, stop}
    else
      fail(ctx, :nom, pos)
    end
  end

  # Only the first `time()` counts; its offset may be the error the planner
  # raises for it.
  defp first_time([{every, {:invalid, body}} | _more]), do: {{every, 0}, body}
  defp first_time([time | _more]), do: {time, nil}
  defp first_time([]), do: {nil, nil}

  # ---------------------------------------------------------------------------
  # Text helpers
  # ---------------------------------------------------------------------------

  @spec error(map(), atom(), non_neg_integer()) :: binary()
  defp error(ctx, kind, pos), do: InfluxQLError.syntax_error_body(kind, ctx.at + pos, ctx.whole)

  # The error of `kind` at `pos` (text offsets), with where the parser meets it in the
  # statement: `pos` unless the token that fails starts at `start` (an unterminated quote).
  @spec fail(map(), atom(), non_neg_integer(), non_neg_integer() | nil) ::
          {:error, {:engine, binary(), non_neg_integer()}}
  defp fail(ctx, kind, pos, start \\ nil),
    do: {:error, {:engine, error(ctx, kind, pos), ctx.at + (start || pos)}}

  @doc """
  The tag columns a list of `GROUP BY` dimensions expands to against `tags`.
  """
  @spec grouped_tags([dimension()], MapSet.t(binary())) :: [binary()]
  def grouped_tags(dimensions, tags),
    do: Enum.flat_map(dimensions, &dimension_keys(&1, tags))

  @doc """
  The tag columns a `GROUP BY` dimension expands to against `tags`: a literal
  name, every tag (`*`), or the tags matching a regular expression.
  """
  @spec dimension_keys(dimension(), MapSet.t(binary())) :: [binary()]
  def dimension_keys({:tag, name}, _tags), do: [name]
  def dimension_keys(:wildcard, tags), do: MapSet.to_list(tags)

  def dimension_keys({:regex, source}, tags) do
    regex = InfluxQLRegex.compile(source, :expand)
    Enum.filter(tags, &Regex.match?(regex, &1))
  end
end
