defmodule InfluxElixir.Client.Local.SQLIdentifiers do
  @moduledoc false
  # DataFusion's identifier rules, applied to a SQL text before
  # `InfluxElixir.Client.Local.SQLParser` reads it (verified against
  # InfluxDB 3 Core):
  #
  #   * an unquoted identifier is folded to lower case — column, table, alias
  #     and CTE names alike: `SELECT Host FROM Cpu` reads column `host` of
  #     table `cpu`, and `AVG(v) AS Avg_V` answers `avg_v`. Only the ASCII
  #     letters fold: `Fé` is `fé`, and `FÉ` is `fÉ`, a column that does not
  #     exist. A name may hold letters and digits of any script
  #   * a double-quoted identifier keeps its case: `"Host"` is column `Host`
  #   * string literals (`'Abc'`) and `$name` placeholders are left as they are
  #   * a number ends where the engine's tokenizer ends it, and a word right after it is a
  #     word of its own: `1_000` is `1` and the alias `_000`, `0b1` is `0` and `b1`. The
  #     tokenizer's `L` after a number (`1L`, `1.5L`, `1e3L`) belongs to it and reads as a
  #     plain number, so `1LL` is `1L` and the alias `L`; `0x` followed by hexadecimal digits
  #     is a binary value, but `0X` is `0` and the alias `X`
  #
  # A quoted identifier that is a plain word is written back bare, so the
  # parser — which folds nothing — sees its exact name. One that needs its
  # quotes (a space, a dot, a keyword such as `"order"`) keeps them.
  #
  # It also owns what the passes that read a SQL text share: the characters of a word and
  # the reader of a quoted token.

  alias InfluxElixir.Client.Local.InfluxQLLex

  # Words the parser reads as structure: a quoted column of that name keeps
  # its quotes rather than turn into the keyword.
  @keywords ~w(select distinct on from where and or not in is null between like ilike
               group by order asc desc nulls first last limit offset as with cross join
               interval true false cast having union except intersect minus left right inner
               full natural outer using window qualify fetch all case when then else end
               escape over filter within rollup cube grouping values into similar exists
               unsigned precision varying without zone array)
  @paren_keywords ~w(select where by having and or not when then else case)

  # The one definition of a number token: a hexadecimal value (`0x` in lower case, digits
  # optional) or decimal digits with an optional fraction and exponent (`1e` is `1` and the
  # word `e`) and an optional `L`.
  @number ~r/\A(?:0x[0-9a-fA-F]*|(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?L?)/

  @doc "Folds unquoted identifiers to lower case and unwraps plain quoted ones."
  @spec normalize(binary()) :: binary()
  def normalize(sql), do: sql |> scan([]) |> IO.iodata_to_binary()

  @spec scan(binary(), iodata()) :: iodata()
  defp scan(<<>>, acc), do: Enum.reverse(acc)

  defp scan(<<?', rest::binary>>, acc) do
    {literal, rest} = quoted_or_rest(rest, ?')
    scan(rest, [after_quote_space(rest), [?', literal, ?'] | acc])
  end

  defp scan(<<?", rest::binary>>, acc) do
    {name, rest} = quoted_or_rest(rest, ?")
    scan(rest, [after_quote_space(rest), quoted_identifier(name) | acc])
  end

  defp scan(<<?$, rest::binary>>, acc) do
    {name, rest} = take_span(rest)
    scan(rest, [before_quote_space(rest), [?$, name] | acc])
  end

  defp scan(sql, acc) do
    if number_start?(sql), do: scan_number(sql, acc), else: scan_token(sql, acc)
  end

  @spec scan_token(binary(), iodata()) :: iodata()
  defp scan_token(<<?), rest::binary>>, acc),
    do: scan(rest, [after_paren_space(rest), ")" | acc])

  defp scan_token(<<c::utf8, rest::binary>> = sql, acc) do
    if word_start?(c) do
      {word, rest} = take_span(sql, true)
      down = String.downcase(word, :ascii)
      folded = if String.contains?(down, "$"), do: [?", down, ?"], else: down
      scan(rest, [before_quote_space(rest, down), folded | acc])
    else
      scan(rest, [<<c::utf8>> | acc])
    end
  end

  defp scan_token(<<byte, rest::binary>>, acc), do: scan(rest, [byte | acc])

  # A number (`1e5`, `2.5`) is copied whole, so its exponent is not a word; the word after
  # it is set apart by a space, which the passes after this one read as the tokenizer does.
  # The `L` of `1L` is dropped: it changes nothing the passes after this one read.
  @spec scan_number(binary(), iodata()) :: iodata()
  defp scan_number(sql, acc) do
    {number, rest} = take_number(sql)

    plain =
      if String.starts_with?(number, "0x"), do: number, else: String.trim_trailing(number, "L")

    case rest do
      <<c::utf8, _more::binary>> -> scan(rest, [separator(c, plain != number), plain | acc])
      _end -> scan(rest, [plain | acc])
    end
  end

  @doc "Whether `text` begins with a number token (a digit, or `.` followed by a digit)."
  @spec number_start?(binary()) :: boolean()
  def number_start?(<<c, _rest::binary>>) when c in ?0..?9, do: true
  def number_start?(<<?., d, _rest::binary>>) when d in ?0..?9, do: true
  def number_start?(_text), do: false

  @doc """
  The number token at the start of a text that begins with a digit, or with a `.` and a
  digit, and the text after it: the one definition of where a number ends (see the module
  documentation), for every pass that reads a SQL text.
  """
  @spec take_number(binary()) :: {binary(), binary()}
  def take_number(text) do
    case Regex.run(@number, text) do
      [number] -> {number, InfluxQLLex.rest_after(text, number)}
      nil -> {"", text}
    end
  end

  # What keeps the text after a number a token of its own: a space where a word or quoted
  # identifier follows, or where an `L` was dropped (`1L'a'` is `1` and the string, not `1'a'`).
  @spec separator(char(), boolean()) :: binary()
  defp separator(c, dropped?),
    do: if(dropped? or word_char?(c) or c == ?\", do: " ", else: "")

  @spec before_quote_space(binary(), binary() | nil) :: binary()
  defp before_quote_space(rest, word \\ nil)
  defp before_quote_space(<<?", _rest::binary>>, _word), do: " "
  defp before_quote_space(<<?', _rest::binary>>, word) when word in @keywords, do: " "
  defp before_quote_space(<<?(, _rest::binary>>, word) when word in @paren_keywords, do: " "
  defp before_quote_space(_rest, _word), do: ""

  @spec after_quote_space(binary()) :: binary()
  defp after_quote_space(<<c::utf8, _rest::binary>>),
    do: if(word_char?(c) or c in [?$, ?", ?'], do: " ", else: "")

  defp after_quote_space(_rest), do: ""

  @spec after_paren_space(binary()) :: binary()
  defp after_paren_space(<<c::utf8, _rest::binary>>),
    do: if(word_char?(c) or c in [?$, ?", ?'], do: " ", else: "")

  defp after_paren_space(_rest), do: ""

  @spec quoted_or_rest(binary(), char()) :: {binary(), binary()}
  defp quoted_or_rest(text, mark) do
    case take_quoted(text, mark) do
      {:ok, body, rest} -> {body, rest}
      :error -> {text, <<>>}
    end
  end

  @doc """
  The body of a quoted token whose opening `mark` was read, a doubled quote kept doubled,
  and the text after the closing quote; `:error` when the token is not closed.
  """
  @spec take_quoted(binary(), char()) :: {:ok, binary(), binary()} | :error
  def take_quoted(text, mark), do: take_quoted(text, mark, text, 0)

  @spec take_quoted(binary(), char(), binary(), non_neg_integer()) ::
          {:ok, binary(), binary()} | :error
  defp take_quoted(<<mark, mark, rest::binary>>, mark, whole, at),
    do: take_quoted(rest, mark, whole, at + 2)

  defp take_quoted(<<mark, rest::binary>>, mark, whole, at),
    do: {:ok, binary_part(whole, 0, at), rest}

  defp take_quoted(<<c::utf8, rest::binary>>, mark, whole, at),
    do: take_quoted(rest, mark, whole, at + byte_size(<<c::utf8>>))

  defp take_quoted(_text, _mark, _whole, _at), do: :error

  @doc """
  The engine's printed form of a quoted token whose raw `body` was read by
  `take_quoted/2`: wrapped in `mark`, with doubled `mark`s undoubled.
  """
  @spec printed_quoted(binary(), byte()) :: binary()
  def printed_quoted(raw_body, mark),
    do: <<mark>> <> String.replace(raw_body, <<mark, mark>>, <<mark>>) <> <<mark>>

  @doc """
  The engine's printed form of a number token returned by `take_number/1`:
  `"0x" <> digits` becomes `"X'" <> digits <> "'"`, and any other number stays as written.
  """
  @spec printed_number(binary()) :: binary()
  def printed_number("0x" <> digits), do: "X'" <> digits <> "'"
  def printed_number(token), do: token

  @doc "Whether every byte of `text` is ASCII (`< 128`)."
  @spec ascii?(binary()) :: boolean()
  def ascii?(<<byte, rest::binary>>) when byte < 128, do: ascii?(rest)
  def ascii?(<<>>), do: true
  def ascii?(_text), do: false

  @doc """
  The byte length of the prefix of `text` made of characters `word_char?/1`
  accepts (and `$` when `allow_dollar?` is `true`).
  """
  @spec span_length(binary(), boolean(), non_neg_integer()) :: non_neg_integer()
  def span_length(text, allow_dollar? \\ false, size \\ 0)

  def span_length(<<c::utf8, rest::binary>>, allow_dollar?, size) do
    if word_char?(c) or (allow_dollar? and c == ?$),
      do: span_length(rest, allow_dollar?, size + byte_size(<<c::utf8>>)),
      else: size
  end

  def span_length(_end_or_invalid, _allow_dollar?, size), do: size

  @doc """
  Splits `text` into the prefix of `word_char?/1` characters (and `$` when
  `allow_dollar?` is `true`) and the remainder.
  """
  @spec take_span(binary(), boolean()) :: {binary(), binary()}
  def take_span(text, allow_dollar? \\ false) do
    size = span_length(text, allow_dollar?, 0)
    {binary_part(text, 0, size), binary_part(text, size, byte_size(text) - size)}
  end

  @doc """
  Reads a dollar-quoted string (`$$...$$` or `$tag$...$tag$`) whose opening `$` was read:
  `{:ok, tag, body, after_body}`, `{:unterminated, tag}`, or `:placeholder`.
  """
  @spec take_dollar(binary()) ::
          {:ok, binary(), binary(), binary()} | {:unterminated, binary()} | :placeholder
  def take_dollar(after_dollar) do
    {tag, after_tag} = take_span(after_dollar)

    case after_tag do
      <<?$, body_and_rest::binary>> ->
        case :binary.split(body_and_rest, "$" <> tag <> "$") do
          [body, after_body] -> {:ok, tag, body, after_body}
          [_unterminated] -> {:unterminated, tag}
        end

      _placeholder ->
        :placeholder
    end
  end

  # The characters beyond ASCII that are letters (`\p{L}`), and letters or numbers (`\p{L}` and
  # `\p{N}`), as ranges `{first, last}` found once, when this module is compiled, by the regular
  # expression that used to classify each character as it was read (a call of it for each
  # character of a word cost 3.4 microseconds: 5,000 accented letters took 17 ms). Beyond plane
  # 3 and the tags of plane 14 no character is assigned a letter or a number.
  letter = Regex.compile!("\\A\\p{L}\\z", "u")
  letter_or_number = Regex.compile!("\\A[\\p{L}\\p{N}]\\z", "u")
  codes = Enum.concat([0x80..0xD7FF, 0xE000..0x3FFFF, 0xE0000..0xE0FFF])

  to_ranges = fn pattern ->
    codes
    |> Enum.filter(&Regex.match?(pattern, <<&1::utf8>>))
    |> Enum.chunk_while(
      nil,
      fn
        code, nil -> {:cont, {code, code}}
        code, {first, last} when code == last + 1 -> {:cont, {first, code}}
        code, range -> {:cont, range, {code, code}}
      end,
      fn
        nil -> {:cont, nil}
        range -> {:cont, range, nil}
      end
    )
    |> List.to_tuple()
  end

  @letters to_ranges.(letter)
  @words to_ranges.(letter_or_number)

  @doc "Whether a character starts an identifier: a letter of any script, or `_`."
  @spec word_start?(char()) :: boolean()
  def word_start?(c) when c in ?a..?z or c in ?A..?Z or c == ?_, do: true
  def word_start?(c) when c < 128, do: false
  def word_start?(c), do: ranged?(@letters, c)

  @doc "Whether a character goes on an identifier: a letter or digit of any script, or `_`."
  @spec word_char?(char()) :: boolean()
  def word_char?(c) when c in ?a..?z or c in ?A..?Z or c in ?0..?9 or c == ?_, do: true
  def word_char?(c) when c < 128, do: false
  def word_char?(c), do: ranged?(@words, c)

  # Whether the character is in one of the sorted, disjoint ranges of a tuple.
  @spec ranged?(tuple(), char()) :: boolean()
  defp ranged?(ranges, c), do: ranged?(ranges, c, 0, tuple_size(ranges) - 1)

  defp ranged?(_ranges, _c, low, high) when low > high, do: false

  defp ranged?(ranges, c, low, high) do
    middle = div(low + high, 2)
    {first, last} = elem(ranges, middle)

    cond do
      c < first -> ranged?(ranges, c, low, middle - 1)
      c > last -> ranged?(ranges, c, middle + 1, high)
      true -> true
    end
  end

  @doc "Whether a byte is an ASCII letter, digit or `_`, for the passes that read bytes."
  @spec word_byte?(byte()) :: boolean()
  def word_byte?(byte), do: byte in ?a..?z or byte in ?A..?Z or byte in ?0..?9 or byte == ?_

  @doc "Whether the text goes on with a byte `word_byte?/1` accepts."
  @spec word_next?(binary()) :: boolean()
  def word_next?(<<byte, _rest::binary>>), do: word_byte?(byte)
  def word_next?(<<>>), do: false

  @doc "Whether `word` (case-insensitively) is a structural SQL keyword."
  @spec keyword?(binary()) :: boolean()
  def keyword?(word), do: String.downcase(word, :ascii) in @keywords

  @spec quoted_identifier(binary()) :: iodata()
  defp quoted_identifier(name) do
    if plain_word?(name) and not keyword?(name),
      do: name,
      else: [?", name, ?"]
  end

  @doc "Whether `name` is a single identifier word (a `word_start?/1` followed by `word_char?/1` characters)."
  @spec plain_word?(binary()) :: boolean()
  def plain_word?(<<first::utf8, rest::binary>>),
    do: word_start?(first) and span_length(rest) == byte_size(rest)

  def plain_word?(_name), do: false
end
