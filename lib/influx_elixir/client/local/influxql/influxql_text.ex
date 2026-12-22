defmodule InfluxElixir.Client.Local.InfluxQLText do
  @moduledoc false
  import InfluxElixir.Client.Local.InfluxQLBlankRegex, only: [sigil_q: 2]
  # The text of an InfluxQL statement, below the parser that reads it and the
  # checks that judge it:
  #
  #   * the words InfluxQL reserves: a reserved word is no bare identifier, the
  #     engine's parser refuses it in the select list, the `WHERE` and the
  #     `GROUP BY`, and only quotes make it a name
  #   * quoted identifiers and blank text
  #   * the statement with its literals masked, so that a keyword inside one is
  #     no keyword
  #   * the clauses after `FROM`

  alias InfluxElixir.Client.Local.{InfluxQLBlankRegex, InfluxQLLex, SQLMask}
  @operator_glue ~w[( ) * , = / + - < > ! % & | ^]
  @operator_glue_escaped Regex.escape(Enum.join(@operator_glue))
  @keyword_end "(?=\\z|[ \\t\\r\\n;" <> @operator_glue_escaped <> "])"
  @reserved_start Regex.compile!(
                    InfluxQLBlankRegex.blank_pattern("^([A-Za-z_]\\w*)(?![\\w:])" <> @keyword_end)
                  )

  @reserved ~w(
    all alter analyze and any as asc begin by cardinality continuous create database
    databases default delete desc destinations diagnostics distinct drop duration end every
    exact explain field for from grant grants group groups in inf insert into key keys kill
    limit measurement measurements name offset on or order password policies policy
    privileges queries query read replication resample retention revoke select series set
    shard shards show slimit soffset stats subscription subscriptions tag to user users
    values where with write
  )

  @doc "Whether a bare word is one InfluxQL reserves (any case)."
  @spec reserved?(binary()) :: boolean()
  def reserved?(word), do: String.downcase(word) in @reserved

  # The functions the engine's parser accepts in a condition besides `now()`: the scalar math
  # functions and `date_part(<literal>, time)`.
  @math_functions ~w(abs sin cos tan asin acos atan atan2 exp log ln log2 log10 sqrt pow floor ceil round date_part)
  @wildcard_types ~w(field tag)
  @cast_types ~w(float integer unsigned string boolean field tag)

  @doc "Whether a function name (any case) is one a condition may call."
  @spec math_function?(binary()) :: boolean()
  def math_function?(name), do: String.downcase(name) in @math_functions

  @doc "The type specifiers allowed after `*::` (`field`, `tag`)."
  @spec wildcard_types() :: [binary()]
  def wildcard_types, do: @wildcard_types

  @doc "The type specifiers allowed after `<name>::` (`float`, `integer`, `unsigned`, `string`, `boolean`, `field`, `tag`)."
  @spec cast_types() :: [binary()]
  def cast_types, do: @cast_types

  @doc "Whether `word` (any case) is a valid wildcard type specifier (`field` or `tag`)."
  @spec wildcard_type?(binary()) :: boolean()
  def wildcard_type?(word), do: String.downcase(word) in @wildcard_types

  @doc "Whether `word` (any case) is a valid cast type specifier."
  @spec cast_type?(binary()) :: boolean()
  def cast_type?(word), do: String.downcase(word) in @cast_types

  @doc """
  The size of a masked quoted literal or regular expression in `rest` (the text after its opening
  delimiter), up to and including the closing `delimiter` byte (or the full length of `rest` when
  unterminated).
  """
  @spec masked_literal_size(binary(), byte()) :: non_neg_integer()
  def masked_literal_size(rest, delimiter) do
    case :binary.match(rest, <<delimiter>>) do
      {at, 1} -> at + 1
      :nomatch -> byte_size(rest)
    end
  end

  @doc """
  The reserved word a text starts with, as `{word, length}`, unless a `::`
  follows (a cast, which the engine reads) or, with `plain: true`, a `(` (a
  call).
  """
  @spec reserved_start(binary(), keyword()) :: {binary(), non_neg_integer()} | nil
  def reserved_start(text, opts \\ []) when is_binary(text) and is_list(opts) do
    with [_all, word] <- Regex.run(@reserved_start, text),
         true <- reserved?(word),
         false <- Keyword.get(opts, :plain, false) and called?(text, word) do
      {word, byte_size(word)}
    else
      _other -> nil
    end
  end

  @spec called?(binary(), binary()) :: boolean()
  defp called?(text, word),
    do:
      text
      |> binary_part(byte_size(word), byte_size(text) - byte_size(word))
      |> then(&(&1 =~ ~q/^\s*\(/))

  @doc "A quoted identifier without its quotes and escapes; any other text as it is."
  @spec unquote_ident(binary()) :: binary()
  def unquote_ident("\"" <> _rest = quoted),
    do: quoted |> binary_part(1, byte_size(quoted) - 2) |> unescape()

  def unquote_ident(ident), do: ident

  @doc """
  The text of a quoted name or string without its escapes (verified): `\\\\` is a backslash,
  `\\n` a line feed and a backslash before the quote that closes it that quote. The lexer refuses
  any other escape (see `InfluxQLCheck`), so none other is met here.
  """
  @spec unescape(binary()) :: binary()
  def unescape(content) do
    Regex.replace(~r/\\(.)/s, content, fn _escape, char ->
      if char == "n", do: "\n", else: char
    end)
  end

  @doc """
  A name as the engine writes it where a name is printed (the column of an expression that joins
  names, the retention policy of a database named in a mismatch or a 404): bare when it is
  letters, digits and underscores that do not start with a digit and are no reserved word (any
  case), else double-quoted with a backslash, a double quote and a line feed escaped (verified:
  `"x y"`, `"1a"`, `"select"`, `"Select"`, `"é"`, `"a\\"b"`, `"a\\\\b"`, `"a\\nb"`).
  """
  @spec quoted_if_needed(binary()) :: binary()
  def quoted_if_needed(name) do
    if Regex.match?(~r/\A[A-Za-z_][A-Za-z0-9_]*\z/, name) and not reserved?(name),
      do: name,
      else: quote_ident(name)
  end

  @doc """
  Formats a database and optional retention policy as the engine names it (`db` for `nil` or
  `"autogen"`, else `db/<quoted_if_needed(policy)>`).
  """
  @spec database_with_policy(binary(), binary() | nil) :: binary()
  def database_with_policy(database, rp) when rp in [nil, "autogen"], do: database
  def database_with_policy(database, rp), do: database <> "/" <> quoted_if_needed(rp)

  @doc "A name in double quotes, with a backslash, a double quote and a line feed escaped."
  @spec quote_ident(binary()) :: binary()
  def quote_ident(name), do: "\"" <> String.replace(name, ["\\", "\"", "\n"], &escaped/1) <> "\""

  defp escaped("\n"), do: "\\n"
  defp escaped(char), do: "\\" <> char

  @doc "A number written with no digit before its point (`.5`, `-.5`) with the zero Elixir reads it with."
  @spec leading_zero(binary()) :: binary()
  def leading_zero("-." <> fraction), do: "-0." <> fraction
  def leading_zero("." <> fraction), do: "0." <> fraction
  def leading_zero(text), do: text

  @doc "`nil` for blank text, the trimmed text otherwise."
  @spec blank_to_nil(binary()) :: binary() | nil
  def blank_to_nil(""), do: nil
  def blank_to_nil(text), do: InfluxQLLex.trim_both_blanks(text)

  @doc "Replaces `length` bytes at `start` in `text` with spaces."
  @spec blank_range(binary(), non_neg_integer(), non_neg_integer()) :: binary()
  def blank_range(text, start, length) do
    <<before::binary-size(start), _span::binary-size(length), rest::binary>> = text
    before <> String.duplicate(" ", length) <> rest
  end

  @doc """
  The statement with the inside of every quoted string, quoted identifier
  and `=~ /regex/` blanked to underscores, byte for byte (spaces would let
  the clause regexes backtrack for ages), so that what is looked for in it
  (`fill(`, `INTO`, `GROUP BY`) is a keyword and not a piece of a value.
  """
  @spec mask_literals(binary()) :: binary()
  def mask_literals(statement) do
    statement
    |> SQLMask.mask(
      blank: ?_,
      doubled: false,
      backslash: true,
      regex: true
    )
    |> mask_regex_literals()
  end

  @regex_context ~S/(?:\A|(?<![\w$.])(?:SELECT|FROM|GROUP\s+BY|AS)|[,(])(?:\s*(?:[A-Za-z_]\w*|"[^"]*")\s*\.\s*|\s*\.\s*)*/

  @doc "The regex pattern string for contexts where a `/.../` regular expression literal may start."
  @spec regex_context_pattern() :: binary()
  def regex_context_pattern, do: @regex_context

  defp mask_regex_literals(masked) do
    Regex.replace(
      ~q/(#{@regex_context})(\s*)\/(?!\*)((?:[^\/\\]|\\.)+)\//i,
      masked,
      fn _all, prefix, blanks, body ->
        prefix <> blanks <> "/" <> String.duplicate("_", byte_size(body)) <> "/"
      end
    )
  end

  # The character sets of a keyword directly against the character after it. Each is defined
  # here once and used by every reader of the text (verified against InfluxDB 3 Core 3.10.1,
  # each character after each keyword), so that one cannot be fixed and another forgotten:
  #
  #   * `operator_glue`: the characters of an operator or a parenthesis. A keyword that takes a
  #     word after it still reads as the keyword before these (`GROUP BY(`, `ON*`, `AS/`,
  #     `SHOW TAG KEYS(`); before any other character that is no blank it is another word
  #   * `operand_open`: the characters a `WHERE` may stand directly against, because a
  #     condition may start with them
  #   * `item_end`: the characters a select item may end with directly against `FROM` (`*`,
  #     `)`, a quote or the slash that closes a regular expression)
  @operand_open_chars "(+\\-"
  @operand_open_class "[" <> @operand_open_chars <> "]"
  @item_end_class "[*)\"'/]"

  @doc "The characters of an operator or a parenthesis, one binary each (see above)."
  @spec operator_glue() :: [binary()]
  def operator_glue, do: @operator_glue

  @doc "`operator_glue/0` escaped, for the inside of a bracket class."
  @spec operator_glue_chars() :: binary()
  def operator_glue_chars, do: @operator_glue_escaped

  @doc """
  A piece of a regular expression for the end of a keyword that takes a word or a blank after
  it (`ASC`, `DESC`): the end of the text, a blank, `;` or a character of an operator or a
  parenthesis (verified for each ASCII character: against a word character it is another word,
  against any other it is no keyword).
  """
  @spec keyword_end() :: binary()
  def keyword_end, do: @keyword_end

  @doc "The characters a condition may start with, as the inside of a bracket class."
  @spec operand_open_chars() :: binary()
  def operand_open_chars, do: @operand_open_chars

  @doc "The characters a condition may start with directly after `WHERE`, as a bracket class."
  @spec operand_open_class() :: binary()
  def operand_open_class, do: @operand_open_class

  @doc "The characters a select item may end with directly against `FROM`, as a bracket class."
  @spec item_end_class() :: binary()
  def item_end_class, do: @item_end_class

  @from_keyword Regex.compile!(
                  InfluxQLBlankRegex.blank_pattern(
                    "(?:\\s|(?<=" <> @item_end_class <> "))FROM(?![\\w])"
                  ),
                  "i"
                )
  @from_keyword_blanks Regex.compile!(
                         InfluxQLBlankRegex.blank_pattern(
                           "(?:\\s|(?<=" <> @item_end_class <> "))FROM(?![\\w])\\s*"
                         ),
                         "i"
                       )

  @doc """
  The `FROM` that ends a select list: one after a blank, or directly against the end of an
  item (`*FROM`, `)FROM`, `"a"FROM`, `'a'FROM`, `/re/FROM`). Every reader of the list uses it,
  so that they find the same keyword.
  """
  @spec from_keyword() :: Regex.t()
  def from_keyword, do: @from_keyword

  @doc "`from_keyword/0` with the blanks after the keyword."
  @spec from_keyword_blanks() :: Regex.t()
  def from_keyword_blanks, do: @from_keyword_blanks

  @clauses ~q/^\s*(?:WHERE(?:\s+|(?=#{@operand_open_class}))(?<where>.+?))?\s*(?:GROUP\s+BY\s+(?<group>.+?))?\s*(?<fillcall>fill\s*\((?<fill>[^)]*)\))?\s*(?:ORDER\s+BY\s+(?:time\s+(?=ASC|DESC)|(?=ASC\b|DESC\b)|time\b)(?<dir>(?:ASC|DESC)#{@keyword_end})?)?\s*(?:LIMIT\s+(?<limit>\d+))?\s*(?:OFFSET\s+(?<offset>\d+))?\s*(?:SLIMIT\s+(?<slimit>\d+))?\s*(?:SOFFSET\s+(?<soffset>\d+))?\s*(?<tzcall>TZ\s*\(\s*'(?<tz>[^']*)'\s*\))?\s*;?\s*$/is

  # The clauses of a statement come in one order, each once; the parser reads them in turn and
  # what follows the last it could read is left over from where the first clause that is out of
  # its place starts (verified: `SLIMIT 1 LIMIT 2` is left over from `LIMIT`). `@clauses` above
  # is written in the same order, and the readers of the clauses take their order from here.
  @clause_ranks %{
    "where" => 0,
    "group" => 1,
    "fill" => 2,
    "order" => 3,
    "limit" => 4,
    "offset" => 5,
    "slimit" => 6,
    "soffset" => 7,
    "tz" => 8
  }

  @doc "The rank of each clause keyword (lower case) in the order the parser reads them."
  @spec clause_ranks() :: %{binary() => non_neg_integer()}
  def clause_ranks, do: @clause_ranks

  @open_operand ~q/(?:[-+*=<>(,~!]|(?<![_\/])\/|(?<![\w$.])(?:AND|OR))\s*$/i
  @fill_call ~q/(?<![\w$.])fill\s*\(/i

  @doc """
  Matches a masked text that ends where an operand is wanted: after an operator, a sign, a
  comma, an opening parenthesis or a connective. A slash is an operator unless it closes a
  regular expression (masked to underscores up to it).
  """
  @spec open_operand() :: Regex.t()
  def open_operand, do: @open_operand

  @doc "Matches the start of a `fill(` call in a masked text."
  @spec fill_call() :: Regex.t()
  def fill_call, do: @fill_call

  @doc """
  The regular expression that cuts what follows `FROM <measurement>` into its

  clauses (`where`, `group`, `fillcall` with its option `fill`, `dir`, `limit`,
  `offset`), run over a masked statement.
  """
  @spec clauses() :: Regex.t()
  def clauses, do: @clauses
end
