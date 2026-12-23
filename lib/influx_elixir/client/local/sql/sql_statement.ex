defmodule InfluxElixir.Client.Local.SQLStatement do
  @moduledoc false
  # What the engine's SQL parser says of a statement that is not one it reads
  # (verified against InfluxDB 3 Core).
  #
  # A first token that starts no statement is the parser error
  #
  #     SQL error: ParserError("Expected: an SQL statement, found: FOO at Line: 1, Column: 1")
  #
  # with status 400, `found` naming the token as the engine's tokenizer prints
  # it (`0x1f` is `X'1f'`, `b'1'` is `B'1'`, `'a''b'` is `'a'b'`, `1e5` and `@@x`
  # as written) and the position the line and column of its first character: a
  # tab or a space is one column, and a comment before it counts. A first token
  # the double does not know the engine's printing of is refused by name.
  #
  # A word that starts a statement the engine reads but does not run is not
  # this error (`ALTER`, `TRUNCATE` and the rest are its 405 and its planning
  # errors); alone, or with only a `;` after it, it is the parser's
  # `Expected: <what it needs>, found: EOF` (or `found: ; at Line: 1, Column: n`),
  # the 405 or the planning error of a statement that needs nothing more
  # (`BEGIN`, `COMMIT`, `SHOW`).

  alias InfluxElixir.Client.Local.{
    InfluxQLLex,
    SQLDdl,
    SQLError,
    SQLGrant,
    SQLIdentifiers,
    SQLLexer,
    SQLTokenizer
  }

  # The words a statement of the engine's parser may start with (every one
  # of them was checked: none is `Expected: an SQL statement`).
  @statement_words ~w(
    ALTER ANALYZE ASSERT ATTACH BEGIN CACHE CALL CLOSE COMMENT COMMIT COPY CREATE DEALLOCATE
    DECLARE DELETE DENY DESC DESCRIBE DETACH DISCARD DROP END EXEC EXECUTE EXPLAIN EXPORT FETCH
    FLUSH FROM GRANT IF INSERT INSTALL KILL LOAD MERGE MSCK OPEN OPTIMIZE PRAGMA PREPARE PRINT
    RAISERROR RELEASE RENAME REPLACE RETURN REVOKE ROLLBACK SAVEPOINT SELECT SET SHOW START
    TRUNCATE UNCACHE UNLOAD UPDATE USE VACUUM VALUES WHILE WITH
  )

  # What each statement word, alone, needs next (the parser's `Expected: ...`).
  @needs %{
    "ALTER" =>
      "one of VIEW or TYPE or TABLE or INDEX or ROLE or POLICY or CONNECTOR or ICEBERG or SCHEMA",
    "ANALYZE" => "identifier",
    "ASSERT" => "an expression",
    "ATTACH" => "an expression",
    "CACHE" => "identifier",
    "CALL" => "identifier",
    "CLOSE" => "identifier",
    "COMMENT" => "ON",
    "COPY" => "identifier",
    "CREATE" => "an object type after CREATE",
    "DEALLOCATE" => "identifier",
    "DECLARE" => "identifier",
    "DELETE" => "identifier",
    "DENY" => "a privilege keyword",
    "DESC" => "identifier",
    "DESCRIBE" => "identifier",
    "DETACH" => "identifier",
    "DISCARD" => "ALL, PLANS, SEQUENCES, TEMP or TEMPORARY after DISCARD",
    "DROP" =>
      "CONNECTOR, DATABASE, EXTENSION, FUNCTION, INDEX, POLICY, PROCEDURE, ROLE, SCHEMA, SECRET, SEQUENCE, STAGE, TABLE, TRIGGER, TYPE, VIEW, MATERIALIZED VIEW or USER after DROP",
    "EXEC" => "identifier",
    "EXECUTE" => "identifier",
    "EXPLAIN" => "an SQL statement",
    "EXPORT" => "DATA",
    "FETCH" => "a value",
    "FLUSH" =>
      "BINARY LOGS, ENGINE LOGS, ERROR LOGS, GENERAL LOGS, HOSTS, LOGS, PRIVILEGES, OPTIMIZER_COSTS,RELAY LOGS [FOR CHANNEL channel], SLOW LOGS, STATUS, USER_RESOURCES",
    "FROM" => "identifier",
    "GRANT" => "a privilege keyword",
    "IF" => "an expression",
    "INSERT" => "identifier",
    "INSTALL" => "identifier",
    "KILL" => "literal int",
    "LOAD" => "identifier",
    "MERGE" => "identifier",
    "MSCK" => "TABLE",
    "OPEN" => "identifier",
    "OPTIMIZE" => "TABLE",
    "PRAGMA" => "identifier",
    "PREPARE" => "identifier",
    "PRINT" => "an expression",
    "RAISERROR" => "(",
    "RELEASE" => "identifier",
    "RENAME" => "KEYWORD `TABLE` after RENAME",
    "REPLACE" => "identifier",
    "REVOKE" => "a privilege keyword",
    "SAVEPOINT" => "identifier",
    "SELECT" => "an expression",
    "SET" => "identifier",
    "START" => "TRANSACTION",
    "TRUNCATE" => "identifier",
    "UNCACHE" => "TABLE",
    "UNLOAD" => "(",
    "UPDATE" => "identifier",
    "USE" => "identifier",
    "VALUES" => "(",
    "WHILE" => "an expression",
    "WITH" => "identifier"
  }

  # The statement words that need nothing more, and the engine's answer.
  @complete %{
    "BEGIN" => SQLError.not_implemented("Unsupported SQL statement: BEGIN"),
    "COMMIT" => SQLError.planning("Statement not supported: TransactionEnd"),
    "END" => SQLError.not_implemented("COMMIT AND END not supported"),
    "RETURN" => SQLError.not_implemented("Unsupported SQL statement: RETURN"),
    "ROLLBACK" => SQLError.planning("Statement not supported: TransactionEnd"),
    "SHOW" => SQLError.planning("'' is not a variable which can be viewed with 'SHOW'"),
    "VACUUM" => SQLError.not_implemented("Unsupported SQL statement: VACUUM")
  }

  # The tokens of the engine's tokenizer that can start a text, in the order it
  # reads them, each with the text it prints for one. A prefixed string is
  # printed with its prefix in capitals and its quotes undoubled; a hexadecimal
  # number as `X'<digits>'`.
  @prefixed ~r/\A([Uu]&|[NEXBRnexbr])'(.*)\z/su
  @at ~r/\A@@?[\p{L}\p{N}_$]*/u
  @hash ~r/\A(?:##|#[\p{L}\p{N}_$]*)/u
  @word ~r/\A[\p{L}_][\p{L}\p{N}_$]*/u
  @symbols [
    "<>",
    "<=",
    ">=",
    "!=",
    "||",
    "->",
    "=>",
    "&&",
    "::",
    "*",
    ",",
    "?",
    "%",
    "+",
    "-",
    "/",
    "=",
    "<",
    ">",
    ".",
    ")",
    "~",
    "!",
    "\\",
    "^",
    "|",
    "&",
    "{",
    "}",
    "[",
    "]",
    ":"
  ]
  @symbol_char ~r/\A[-<>=!~|&:+*\/%^@#?.\\]/

  @doc """
  The parser error for a statement that starts with a token no statement
  starts with, `nil` when it starts with a statement word or a `(`, or the
  refusal of a first token whose printing is not known.
  """
  @spec parser_error(binary(), SQLTokenizer.result() | nil, SQLTokenizer.position()) ::
          SQLError.t() | nil
  def parser_error(sql, tokenized \\ nil, at \\ {1, 1}) do
    if String.valid?(sql) do
      clean = without_leading_semicolons(sql)
      {blank, rest} = split_blank(clean)
      do_parser_error(clean, rest, blank, tokenized, at)
    end
  end

  defp do_parser_error(clean, rest, blank, tokenized, at) do
    cond do
      rest == "" or String.starts_with?(rest, "(") ->
        nil

      # The parser reads a statement that begins with `CASE` as the start of an expression, and
      # its error is wherever that expression ends (`case x` is `Expected: WHEN, found: EOF`).
      Regex.match?(~r/\Acase(?![\p{L}\p{N}_$])/iu, rest) ->
        SQLError.refusal(
          "a statement that starts with CASE: the engine's parser reads it as an expression"
        )

      statement_word?(rest) ->
        phrase_error(clean, tokenized, at)

      true ->
        case printed(rest) do
          {:ok, token} ->
            {line, column} = SQLTokenizer.advance(at, blank)

            SQLError.parser(
              "Expected: an SQL statement, found: #{token} at Line: #{line}, Column: #{column}"
            )

          :unknown ->
            SQLError.refusal(
              "a statement that starts with #{inspect(String.first(rest))}: the engine's " <>
                "parser error for it is not modelled"
            )
        end
    end
  end

  # The parser's error for a statement of one of these words whose next token is not one it
  # can go on with: a privilege (`GRANT x`), `AS` (`ATTACH x`), `USING` (`MERGE INTO t`).
  @spec phrase_error(binary(), SQLTokenizer.result() | nil, SQLTokenizer.position()) ::
          SQLError.t() | nil
  defp phrase_error(sql, tokenized, at) do
    case tokenized || SQLTokenizer.tokenize(sql, at) do
      {:ok, [{:word, _printed, word, _line, _col} | rest]} -> phrase(word, rest)
      _unread -> nil
    end
  end

  @spec phrase(binary(), SQLTokenizer.tokens()) :: SQLError.t() | nil
  defp phrase(word, [next | _more] = tokens) when word in ["GRANT", "REVOKE", "DENY"] do
    if not (match?({:eof, _p, _u, _l, _c}, next) or SQLGrant.privilege_start?(tokens)),
      do: expected("a privilege keyword", next)
  end

  defp phrase("ATTACH", [{:word, _p, "DATABASE", _l, _c} | rest]), do: phrase("ATTACH", rest)
  defp phrase("ATTACH", [name | rest]), do: attached(name, rest)

  defp phrase("MERGE", [{:word, _p, "INTO", _l, _c} | rest]), do: phrase("MERGE", rest)
  defp phrase("MERGE", [name | rest]), do: merged(name, rest)
  defp phrase(_word, _rest), do: nil

  # What follows the one-token name of `ATTACH [DATABASE] name`: `AS`, or the parser's error.
  @spec attached(SQLTokenizer.token(), SQLTokenizer.tokens()) :: SQLError.t() | nil
  defp attached({kind, _p, _u, _l, _c}, [after_name | _rest])
       when kind in [:word, :string, :quoted, :number] do
    case after_name do
      {:word, _printed, "AS", _line, _col} -> nil
      {:symbol, printed, _upper, _line, _col} when printed != ";" -> nil
      token -> expected("AS", token)
    end
  end

  defp attached(_name, _rest), do: nil

  # What follows the one-token name of `MERGE [INTO] name`: nothing, where the parser wants
  # `USING`.
  @spec merged(SQLTokenizer.token(), SQLTokenizer.tokens()) :: SQLError.t() | nil
  defp merged({kind, _p, _u, _l, _c}, [token | _rest]) when kind in [:word, :quoted] do
    if SQLDdl.end_of?(token), do: expected("USING", token)
  end

  defp merged(_name, _rest), do: nil

  @spec expected(binary(), SQLTokenizer.token()) :: SQLError.t()
  defp expected(what, token), do: SQLDdl.expected(what, token)

  # The words the engine prints in capitals when it names a statement it does not run
  # (the keywords of the statements above, and the words that follow them).
  @display_words @statement_words ++
                   ~w(TABLE TRANSACTION COLUMN ADD INT ALL ON TO LOGS SAVEPOINT CURSOR FOR IS AS
                      MATERIALIZED VIEW DATA DATABASE SCHEMA USING FOREIGN WRAPPER)

  @doc """
  A statement the engine does not run as it names it in its error: the keywords in capitals
  and one space between the words. A statement of words only is written so; one with
  punctuation or a literal is written as it stands when its keywords already are in capitals,
  else `:unknown`.
  """
  @spec display(binary()) :: {:ok, binary()} | :unknown
  def display(statement) do
    if String.valid?(statement), do: do_display(statement), else: :unknown
  end

  defp do_display(statement) do
    text = statement |> String.trim() |> String.replace_suffix(";", "") |> String.trim()

    cond do
      Regex.match?(~r/\A(?:GRANT|REVOKE|DENY)(?![\p{L}\p{N}_$])/iu, text) ->
        SQLGrant.display(text)

      Regex.match?(~r/\AMERGE(?![\p{L}\p{N}_$])/iu, text) ->
        merge_display(text)

      Regex.match?(~r/\A[A-Za-z_][\w$]*(?:\s+[A-Za-z_][\w$]*)*\z/, text) ->
        {:ok, text |> String.split() |> display_words() |> Enum.join(" ") |> release()}

      Enum.all?(Regex.scan(~r/[A-Za-z_][\w$]*/, text), fn [word] ->
        word == String.upcase(word) or String.upcase(word) not in @display_words
      end) ->
        {:ok, text}

      true ->
        :unknown
    end
  end

  # `MERGE [INTO] a USING b ON true|false [WHEN MATCHED THEN DELETE]` is named as the engine
  # prints it: the condition in lower case, a space after it when no clause follows (verified).
  # Its other forms print aliases, lists and clauses the double does not model.
  @spec merge_display(binary()) :: {:ok, binary()} | :unknown
  defp merge_display(text) do
    name = "([A-Za-z_][\\w$]*)"

    merge =
      Regex.compile!(
        "\\AMERGE(\\s+INTO)?\\s+#{name}\\s+USING\\s+#{name}\\s+ON\\s+(TRUE|FALSE)" <>
          "(\\s+WHEN\\s+MATCHED\\s+THEN\\s+DELETE)?\\z",
        "i"
      )

    case Regex.run(merge, text) do
      [_all, into, target, source, condition | clause] ->
        into = if into == "", do: "", else: " INTO"
        clause = if clause in [[], [""]], do: " ", else: " WHEN MATCHED THEN DELETE"

        {:ok, "MERGE#{into} #{target} USING #{source} ON #{String.downcase(condition)}#{clause}"}

      nil ->
        :unknown
    end
  end

  # The words after the verb that are keywords where they stand (the kind of object a
  # `CREATE`, `DROP` or `FLUSH` names), which as identifiers further on stay as written.
  @kind_words ~w(SEQUENCE ROLE USER EXTENSION POLICY CONNECTOR VIRTUAL SERVER REPAIR TABLES
                 PRIVILEGES TRIGGER PROCEDURE DOMAIN SECRET INDEX TYPE STAGE DATABASE)

  @spec display_words([binary()]) :: [binary()]
  defp display_words(words) do
    words
    |> Enum.with_index()
    |> Enum.map(fn {word, index} ->
      upper = String.upcase(word)

      cond do
        upper in @display_words -> upper
        index == 1 and upper in @kind_words -> upper
        true -> word
      end
    end)
    |> condition_words()
  end

  # `IF [NOT] EXISTS` after the kind of object.
  @spec condition_words([binary()]) :: [binary()]
  defp condition_words([verb, kind | rest]) do
    [verb, kind | condition(rest)]
  end

  defp condition_words(words), do: words

  @spec condition([binary()]) :: [binary()]
  defp condition(words) do
    case Enum.map(words, &String.upcase/1) do
      ["IF", "NOT", "EXISTS" | _rest] -> ["IF", "NOT", "EXISTS" | Enum.drop(words, 3)]
      ["IF", "EXISTS" | _rest] -> ["IF", "EXISTS" | Enum.drop(words, 2)]
      _no_condition -> words
    end
  end

  # `RELEASE s` is named `RELEASE SAVEPOINT s`.
  @spec release(binary()) :: binary()
  defp release("RELEASE SAVEPOINT" <> _name = text), do: text
  defp release("RELEASE " <> name), do: "RELEASE SAVEPOINT " <> name
  defp release(text), do: text

  @doc """
  The engine's error for a statement that is a word alone (`bare_error/1`) or one of the
  `CREATE`, `DROP`, `DESC` and `ATTACH` statements whose parser error was verified, a
  refusal for the other shapes of those statements, `nil` for any other text.
  """
  @spec error(binary()) :: SQLError.t() | nil
  def error(sql), do: bare_error(sql) || SQLDdl.error(sql) || SQLGrant.error(sql)

  @doc """
  The engine's answer to a statement word with nothing after it but a `;`
  (`UPDATE`, `GRANT;`): the parser's error for the end of the text, or the
  answer of a statement that needs nothing more. `nil` for any other text.
  """
  @spec bare_error(binary(), SQLTokenizer.position()) :: SQLError.t() | nil
  def bare_error(sql, at \\ {1, 1}) do
    if String.valid?(sql) do
      clean = without_leading_semicolons(sql)
      {blank, rest} = split_blank(clean)

      with [word, tail] <-
             Regex.run(~r/\A([A-Za-z]+)(?![\p{L}\p{N}_$])(.*)\z/su, rest, capture: :all_but_first),
           upper = String.upcase(word),
           true <- upper in @statement_words,
           {:ok, found_text} <- bare_tail(tail, {at, blank}, String.length(word)) do
        bare(upper, found_text)
      else
        _not_bare -> nil
      end
    end
  end

  @spec bare(binary(), binary()) :: SQLError.t()
  defp bare(word, _found_text) when is_map_key(@complete, word),
    do: Map.fetch!(@complete, word)

  defp bare(word, found_text),
    do: SQLError.parser("Expected: #{Map.fetch!(@needs, word)}, found: #{found_text}")

  # `EOF`, or the `;` that ends the text, at its line and column: the blank before the word
  # starts at `at`, and keeps its newlines.
  @spec bare_tail(binary(), {SQLTokenizer.position(), binary()}, non_neg_integer()) ::
          {:ok, binary()} | :error
  defp bare_tail(tail, {at, blank}, length) do
    {before_semi, after_blank} = split_blank_strict(tail)

    case after_blank do
      "" ->
        {:ok, "EOF"}

      ";" <> after_semi ->
        {_after_semi_blank, trailing} = split_blank_strict(after_semi)

        if trailing == "" do
          {line, column} =
            SQLTokenizer.advance(at, blank <> String.duplicate(" ", length) <> before_semi)

          {:ok, "; at Line: #{line}, Column: #{column}"}
        else
          :error
        end

      _other ->
        :error
    end
  end

  @doc """
  Replaces any leading `;` tokens (empty statements before the statement, separated by
  whitespace or comments) with spaces so that the line and column of every token after
  them remain unchanged.
  """
  @spec without_leading_semicolons(binary()) :: binary()
  def without_leading_semicolons(sql), do: blank_leading_semicolons(sql, [])

  @spec blank_leading_semicolons(binary(), iodata()) :: binary()
  defp blank_leading_semicolons(<<?;, rest::binary>>, acc),
    do: blank_leading_semicolons(rest, [?\s | acc])

  defp blank_leading_semicolons(<<c, rest::binary>>, acc) when c in [?\s, ?\t, ?\r, ?\n],
    do: blank_leading_semicolons(rest, [c | acc])

  defp blank_leading_semicolons(<<"--", rest::binary>> = text, acc) do
    after_line = SQLLexer.skip_line(rest)
    line = binary_part(text, 0, byte_size(text) - byte_size(after_line))
    blank_leading_semicolons(after_line, [line | acc])
  end

  defp blank_leading_semicolons(<<"/*", rest::binary>> = text, acc) do
    case SQLLexer.skip_block(rest) do
      {:ok, after_comment} ->
        comment = binary_part(text, 0, byte_size(text) - byte_size(after_comment))
        blank_leading_semicolons(after_comment, [comment | acc])

      :error ->
        finish_leading(text, acc)
    end
  end

  defp blank_leading_semicolons(rest, acc), do: finish_leading(rest, acc)

  @spec finish_leading(binary(), iodata()) :: binary()
  defp finish_leading(rest, []), do: rest
  defp finish_leading(rest, acc), do: IO.iodata_to_binary([Enum.reverse(acc), rest])

  @spec split_blank_strict(binary()) :: {binary(), binary()}
  defp split_blank_strict(sql) do
    rest = skip_blank_strict(sql)
    {binary_part(sql, 0, byte_size(sql) - byte_size(rest)), rest}
  end

  @spec skip_blank_strict(binary()) :: binary()
  defp skip_blank_strict(<<c, rest::binary>>) when c in [?\s, ?\t, ?\r, ?\n],
    do: skip_blank_strict(rest)

  defp skip_blank_strict(<<"--", rest::binary>>),
    do: skip_blank_strict(SQLLexer.skip_line(rest))

  defp skip_blank_strict(<<"/*", rest::binary>> = text) do
    case SQLLexer.skip_block(rest) do
      {:ok, after_comment} -> skip_blank_strict(after_comment)
      :error -> text
    end
  end

  defp skip_blank_strict(rest), do: rest

  # The leading whitespace and comments, and what follows them.
  @spec split_blank(binary()) :: {binary(), binary()}
  defp split_blank(sql) do
    rest = skip_blank(sql)
    {binary_part(sql, 0, byte_size(sql) - byte_size(rest)), rest}
  end

  @spec skip_blank(binary()) :: binary()
  defp skip_blank(<<c, rest::binary>>) when c in [?\s, ?\t, ?\r, ?\n], do: skip_blank(rest)

  defp skip_blank(<<"--", rest::binary>>), do: skip_blank(SQLLexer.skip_line(rest))

  defp skip_blank(<<"/*", rest::binary>>) do
    case SQLLexer.skip_block(rest) do
      {:ok, after_comment} -> skip_blank(after_comment)
      :error -> <<>>
    end
  end

  defp skip_blank(rest), do: rest

  @spec statement_word?(binary()) :: boolean()
  defp statement_word?(rest) do
    case Regex.run(@word, rest) do
      [word] -> String.upcase(word) in @statement_words
      nil -> false
    end
  end

  # The first token of `rest` as the engine prints it, or `:unknown`.
  @spec printed(binary()) :: {:ok, binary()} | :unknown
  defp printed(rest) do
    Enum.find_value(
      [
        &prefixed/1,
        &number/1,
        &quoted/1,
        &dollar/1,
        &simple(&1, @at),
        &simple(&1, @hash),
        &simple(&1, @word),
        &symbol/1
      ],
      :unknown,
      & &1.(rest)
    )
  end

  @spec prefixed(binary()) :: {:ok, binary()} | :unknown | nil
  defp prefixed(rest) do
    case Regex.run(@prefixed, rest) do
      [_all, prefix, after_quote] ->
        prefixed_string(String.upcase(prefix), after_quote)

      nil ->
        nil
    end
  end

  defp prefixed_string("E", after_quote) do
    case SQLLexer.escaped(after_quote) do
      {:ok, decoded, _rest} -> {:ok, "E'" <> decoded <> "'"}
      :error -> :unknown
    end
  end

  defp prefixed_string(prefix, after_quote) do
    case SQLIdentifiers.take_quoted(after_quote, ?') do
      {:ok, raw_body, _after} -> {:ok, prefix <> SQLIdentifiers.printed_quoted(raw_body, ?')}
      :error -> :unknown
    end
  end

  @spec dollar(binary()) :: {:ok, binary()} | :unknown | nil
  defp dollar(<<?$, rest::binary>>) do
    case SQLIdentifiers.take_dollar(rest) do
      {:ok, tag, body, _after_body} ->
        delim = "$" <> tag <> "$"
        {:ok, delim <> body <> delim}

      {:unterminated, _tag} ->
        :unknown

      :placeholder ->
        {:ok, "$" <> binary_part(rest, 0, SQLIdentifiers.span_length(rest))}
    end
  end

  defp dollar(_rest), do: nil

  # A number as the tokenizer prints it (see `SQLIdentifiers.take_number/1`): as written, and
  # a hexadecimal one as `X'<digits>'`.
  @spec number(binary()) :: {:ok, binary()} | nil
  defp number(text) do
    if SQLIdentifiers.number_start?(text) do
      {token, _rest} = SQLIdentifiers.take_number(text)
      {:ok, SQLIdentifiers.printed_number(token)}
    end
  end

  @spec quoted(binary()) :: {:ok, binary()} | nil
  defp quoted(<<mark, rest::binary>>) when mark in [?', ?", ?`] do
    case SQLIdentifiers.take_quoted(rest, mark) do
      {:ok, raw_body, _after} -> {:ok, SQLIdentifiers.printed_quoted(raw_body, mark)}
      :error -> nil
    end
  end

  defp quoted(_rest), do: nil

  @spec simple(binary(), Regex.t()) :: {:ok, binary()} | nil
  defp simple(rest, pattern) do
    case Regex.run(pattern, rest) do
      [token | _groups] -> {:ok, token}
      nil -> nil
    end
  end

  # An operator or a punctuation mark the tokenizer prints as written (`!=` as
  # `<>`), when no character follows that could make it a longer operator the
  # double does not know.
  @spec symbol(binary()) :: {:ok, binary()} | nil
  defp symbol(rest) do
    case Enum.find(@symbols, &String.starts_with?(rest, &1)) do
      nil ->
        nil

      symbol ->
        tail = InfluxQLLex.rest_after(rest, symbol)

        cond do
          Regex.match?(@symbol_char, tail) -> nil
          symbol == "!=" -> {:ok, "<>"}
          true -> {:ok, symbol}
        end
    end
  end
end
