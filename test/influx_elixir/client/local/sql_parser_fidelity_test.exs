defmodule InfluxElixir.Client.Local.SQLParserFidelityTest do
  @moduledoc """
  What a SQL answer cannot show, and no engine can be asked. What a query
  means, and every body the engine answers with, is pinned in
  `InfluxElixir.Contract.SQLParser` and `InfluxElixir.Contract.SQLExecutor`
  against both clients; this is the one edge only the double has: a text that
  is not UTF-8 cannot be sent to the engine (JSON has no form for it), so the
  double's refusal has no engine answer to match.
  """

  use ExUnit.Case, async: true

  alias InfluxElixir.Client.Local

  alias InfluxElixir.Client.Local.{
    InfluxQLRegex,
    InfluxQLSql,
    InfluxQLText,
    InfluxQLTimeExpr,
    InfluxQLTransform,
    SQLBind,
    SQLCompare,
    SQLCondition,
    SQLDdl,
    SQLIdentifiers,
    SQLMask,
    SQLNumber,
    SQLParser,
    SQLPredicate,
    SQLPredicates,
    SQLRegexRewrite,
    SQLRewrite,
    SQLStatement,
    SQLWhere
  }

  test "a query text that is not UTF-8 is refused by name" do
    {:ok, conn} = Local.start(databases: ["utf8_db"], profile: :v3_core)

    assert Local.query_sql(conn, <<"select ", 0xFF>>, database: "utf8_db") ===
             {:error, %{status: 400, body: "Client.Local: the SQL text is not valid UTF-8"}}
  end

  describe "InfluxQLRegex refusal and flag group edge cases" do
    test "refuses uncompilable regex patterns, backreferences, and unsupported groups" do
      assert catch_throw(InfluxQLRegex.pattern("[unclosed")) ==
               {:refused, "unsupported InfluxQL (the regular expression /[unclosed/)"}

      assert catch_throw(InfluxQLRegex.pattern("\\1")) ==
               {:refused, "unsupported InfluxQL (the regular expression escape \\1)"}

      assert catch_throw(InfluxQLRegex.pattern("(?#comment)")) ==
               {:refused, "unsupported InfluxQL (the regular expression group (?#)"}

      assert catch_throw(InfluxQLRegex.pattern("(?P=name)")) ==
               {:refused, "unsupported InfluxQL (the regular expression group (?P=)"}
    end

    test "refuses unworded flag groups and non-UTF8 bytes" do
      unworded =
        {:refused,
         "unsupported InfluxQL (a regular expression flag group the double does not word)"}

      assert catch_throw(InfluxQLRegex.pattern("(?i")) == unworded
      assert catch_throw(InfluxQLRegex.pattern("(?--i)a")) == unworded
      assert catch_throw(InfluxQLRegex.pattern("(?R)a")) == unworded
      assert catch_throw(InfluxQLRegex.pattern("(?ii)a")) == unworded

      assert catch_throw(InfluxQLRegex.pattern(<<0xFF>>)) ==
               {:refused, <<"unsupported InfluxQL (the regular expression /", 0xFF, "/)">>}
    end
  end

  describe "SQLPredicates, SQLCompare, and SQLDdl internal edge cases" do
    test "SQLPredicates.flatten handles empty negated conjunction and empty negated disjunction" do
      leaves = %{
        never: :never,
        opaque: &{:opaque, &1},
        clause: fn c, n -> [{c, n}] end
      }

      assert SQLPredicates.flatten([], true, leaves) == [:never]
      assert SQLPredicates.flatten([{:or, []}], true, leaves) == []
    end

    test "SQLCompare handles null comparisons, non-boolean negation, and text rendering" do
      assert {:query_error, %{status: 400}} = catch_throw(SQLCompare.negate(:not_a_bool))
      assert SQLCompare.compare(nil, :eq, 1) == false
      assert SQLCompare.compare(1, :eq, nil) == false
      assert SQLCompare.wide_decimal_float(1.0, {:dec, 10, 1}) == :ok
      assert SQLCompare.text({:int, 32, 42}) == "42"
      assert SQLCompare.text({:dec, 123, 2}) == "1.23"
      assert SQLCompare.text(:inf) == "inf"
      assert SQLCompare.text(:neg_inf) == "-inf"
      assert SQLCompare.text(:nan) == "NaN"
      assert SQLCompare.compare3(nil, :eq, 1) == nil
      assert SQLCompare.compare3(1, :eq, nil) == nil
      assert SQLCompare.compare3(2, :gt, 1, false) == true
      assert SQLNumber.to_unsigned(7) == {:u, 7}
      assert SQLNumber.to_unsigned(-1) == -1
      assert SQLNumber.to_unsigned("x") == "x"
      assert SQLIdentifiers.printed_number("0x1f") == "X'1f'"
      assert SQLIdentifiers.printed_number("42") == "42"
    end

    test "SQLDdl.error returns nil for non-matching statement shapes" do
      assert SQLDdl.error("DROP TABLE a; DROP TABLE b") == nil
      assert SQLDdl.error("MSCK OTHER") == nil
      assert SQLDdl.error("CREATE OR REPLACE TABLE t (x INT)") == nil
      assert SQLDdl.error("CREATE 1") == nil
      assert SQLDdl.error("CREATE VIRTUAL VIEW v") == nil
      assert SQLDdl.error("DROP MATERIALIZED TABLE t") == nil
      assert SQLDdl.error("DROP UNKNOWN_KIND x") == nil
      assert SQLDdl.error("DROP 1") == nil
      assert SQLDdl.error("DROP INDEX idx ON 1") == nil
      assert SQLDdl.error("DROP INDEX idx EXTRA") == nil
      assert SQLDdl.error("DROP INDEX a, b EXTRA") == nil
      assert SQLDdl.error("ATTACH DATABASE 1") == nil
      assert SQLDdl.error("DROP TABLE a, 1") == nil
    end

    test "refuses multi-statement INSERT when first statement cuts off inside an unmodelled cell" do
      {:ok, conn} = Local.start(databases: ["utf8_db"], profile: :v3_core)

      assert {:error, %{status: 400, body: body}} =
               Local.query_sql(
                 conn,
                 "INSERT INTO m VALUES (INTERVAL 1; SELECT 1",
                 database: "utf8_db"
               )

      assert body =~ "a statement that ends inside a value the double cannot read"
    end

    test "SQLCondition.node_value handles non-boolean predicates, null timestamps, and pattern errors" do
      point = %{
        measurement: "cpu",
        tags: %{"host" => "s1"},
        fields: %{"v" => 42},
        timestamp: 1_000
      }

      assert {:query_error, %{status: 400}} =
               catch_throw(SQLCondition.node_value(point, {:non_boolean, "v", {"v", "Int64"}}))

      assert {:query_error, %{status: 400}} =
               catch_throw(
                 SQLCondition.node_value(point, {:truthy_expr, {:expr, {:field, "v"}}, nil})
               )

      assert {:query_error, %{status: 400}} =
               catch_throw(
                 SQLCondition.node_value(
                   point,
                   {:truthy_expr, {:expr, {:cast, {:field, "v"}, :int64}}, nil}
                 )
               )

      assert {:query_error, %{status: 400}} =
               catch_throw(SQLCondition.node_value(point, {:truthy, "v", nil}))

      assert {:query_error, %{status: 400}} =
               catch_throw(SQLCondition.node_value(point, {:truthy, "host", nil}))

      assert SQLCondition.node_value(%{point | timestamp: nil}, {:eq, "time", 100}) == nil
      assert SQLCondition.node_value(%{point | timestamp: nil}, {:in, "time", [100]}) == nil

      assert {:query_error, %{status: 400}} =
               catch_throw(SQLCondition.node_value(point, {:like, "v", ~r/a/}))

      assert {:query_error, %{status: 400}} =
               catch_throw(
                 SQLCondition.node_value(point, {:regex, "v", {~r/a/, "~", %{}, :other}})
               )
    end

    test "SQLWhere, SQLPredicate, SQLBind, and SQLStatement handle malformed clauses and parameter bindings" do
      for clause <- [
            "WHERE a = 1 )",
            "WHERE a = 1 (",
            "WHERE a = 1 AND",
            "WHERE AND a = 1",
            "WHERE OR a = 1",
            "WHERE NOT",
            "WHERE )",
            "WHERE (a = 1",
            "WHERE a = 'unterminated",
            "WHERE (a = 'unterminated"
          ] do
        assert {:error, %{status: 400}} = SQLWhere.parsed(clause)
      end

      assert SQLPredicate.parse("false IS NULL") == {:ok, {:is_null, {:expr, {:lit, false}}, nil}}

      assert SQLPredicate.parse("true IS NOT NULL") ==
               {:ok, {:is_not_null, {:expr, {:lit, true}}, nil}}

      assert {:ok, query} = SQLParser.parse_select("SELECT * FROM m WHERE $1 = a")

      assert {:error, %{status: 400, body: "Client.Local: " <> _reason}} =
               SQLBind.bind(query, %{"1" => true})

      assert {:ok, bound_val} = SQLBind.bind(query, %{"1" => 42})
      assert [{:eq, "a", {:uint, 42}}] = bound_val.where

      assert {:ok, partial} = SQLBind.bind_partial(query, %{})
      assert partial.where == query.where

      assert {:ok, partial_val} = SQLBind.bind_partial(query, %{"1" => 42})
      assert [{:eq, "a", {:uint, 42}}] = partial_val.where

      assert {:error, %{status: 400, body: "Client.Local: " <> _reason}} =
               SQLBind.bind_partial(query, %{"1" => false})

      assert SQLStatement.display("RELEASE s") == {:ok, "RELEASE SAVEPOINT s"}
      assert SQLStatement.display("RELEASE SAVEPOINT s") == {:ok, "RELEASE SAVEPOINT s"}
      assert SQLStatement.display("DROP VIEW IF EXISTS v") == {:ok, "DROP VIEW IF EXISTS v"}
      assert %{status: 400} = SQLStatement.bare_error("ATTACH ;")
    end

    test "CTE columns named time with IS DISTINCT FROM, unsigned CTE outputs, and power/sqrt edge cases" do
      {:ok, conn} = Local.start(databases: ["cte_db"], profile: :v3_core)

      assert {:ok, :written} =
               Local.write(
                 conn,
                 "m,host=a u=10u,v=1.5 1704067200000000000",
                 database: "cte_db"
               )

      assert {:ok, [%{"same" => false, "diff" => true}]} =
               Local.query_sql(
                 conn,
                 "WITH t AS (SELECT '2024-01-01T00:00:00Z' AS time) " <>
                   "SELECT time IS DISTINCT FROM '2024-01-01T00:00:00Z' AS same, " <>
                   "'abc' IS DISTINCT FROM time AS diff FROM t",
                 database: "cte_db"
               )

      for cte_sql <- [
            "WITH t AS (SELECT DISTINCT u FROM m) SELECT * FROM t WHERE u < 0",
            "WITH t AS (SELECT first_value(u ORDER BY time) AS u FROM m) " <>
              "SELECT * FROM t WHERE u < 0",
            "WITH t AS (SELECT selector_first(u, time)['value'] AS u FROM m) " <>
              "SELECT * FROM t WHERE u < 0"
          ] do
        assert {:error, %{status: 400, body: body}} =
                 Local.query_sql(conn, cte_sql, database: "cte_db")

        assert body =~ "leaves a numeric column no value"
      end

      assert {:error, {:connection_error, %{reason: :closed}}} =
               Local.query_sql(conn, "SELECT power(2, 65) FROM m", database: "cte_db")

      assert {:ok, [%{"s" => nil}]} =
               Local.query_sql(conn, "SELECT sqrt(-1.0 / 0.0) AS s FROM m", database: "cte_db")

      for sql <- [
            ~s|SELECT * FROM m WHERE time BETWEEN "u" AND 1|,
            ~s|SELECT * FROM m WHERE time IN ("u", 1)|
          ] do
        assert {:error, %{status: 400, body: "Client.Local: " <> _reason}} =
                 Local.query_sql(conn, sql, database: "cte_db")
      end

      assert {:error, %{status: 400, body: in_null_body}} =
               Local.query_sql(conn, "SELECT * FROM m WHERE time IN (NULL, 1)",
                 database: "cte_db"
               )

      assert in_null_body =~
               "Can not find compatible types to compare Timestamp(ns) with [Null, Int64]"

      {:ok, ent} = Local.start(databases: ["ent_db"], profile: :v3_enterprise)

      assert {:error, %{status: 400, body: del_body}} =
               Local.execute_sql(ent, "DELETE FROM m WHERE time > 1", database: "ent_db")

      assert del_body =~
               "Cannot infer common argument type for comparison operation Timestamp(ns) > Int64"

      {:ok, v2} = Local.start(databases: ["b"], profile: :v2)

      assert {:ok, :written} =
               Local.write(v2, "m,host=a flag=true,v=10i 1704067200000000000", bucket: "b")

      assert {:ok, [%{"_value" => true}]} =
               Local.query_flux(
                 v2,
                 ~S[from(bucket: "b") |> range(start: 0) |> filter(fn: (r) => r._field == "flag" and r._value == true)],
                 org: "my-org"
               )

      assert {:ok, [%{"_value" => 10}]} =
               Local.query_flux(
                 v2,
                 ~S[from(bucket: "b") |> range(start: 0) |> filter(fn: (r) => r._field == "v" and r._value >= 10 and r._value <= 10)],
                 org: "my-org"
               )

      assert {:ok, []} =
               Local.query_flux(
                 v2,
                 ~S[from(bucket: "b") |> range(start: 0) |> filter(fn: (r) => not (r._field == "v") and r._field == "v") |> first()],
                 org: "my-org"
               )

      assert {:error, %{status: 400, body: flux_err}} =
               Local.query_flux(
                 v2,
                 ~S[from(bucket: "b") |> range(start: 0) |> filter(bad: 1)],
                 org: "my-org"
               )

      assert flux_err =~ "Client.Local: unsupported filter(): bad: 1"

      assert {:ok, :written} =
               Local.write(
                 conn,
                 ~s|m,host=a éjoin=1i,joiné=2i,fromé=3i,whereé=4i,ésum=5i,ébetween=6i,éis=7i,éinto=8i 1704067200000000000|,
                 database: "cte_db"
               )

      assert {:ok,
              [
                %{
                  "éjoin" => 1,
                  "joiné" => 2,
                  "fromé" => 3,
                  "whereé" => 4,
                  "ésum" => 5,
                  "éinto" => 8
                }
              ]} =
               Local.query_sql(
                 conn,
                 "SELECT éjoin, joiné, fromé, whereé, ésum, éinto FROM m " <>
                   "WHERE ébetween = 6 AND éis = 7",
                 database: "cte_db"
               )

      refute SQLRewrite.into?("SELECT éinto, intoé FROM m")

      assert {:error, %{status: 500, body: no_from_err}} =
               Local.query_sql(conn, "SELECT 1, fromé, whereé", database: "cte_db")

      assert no_from_err =~ ~s|No field named "fromé"|

      assert {:ok, [%{"éjoin" => 1}]} =
               Local.query_sql(conn, "SELECT É.éjoin FROM m É", database: "cte_db")

      assert {:error, %{status: 400, body: "Client.Local: unsupported SQL: " <> _rest}} =
               SQLParser.parse_select("SELECT * FROM m AS t É", identifiers: :exact)

      assert {:error, %{status: 400, body: ins_with_as_err}} =
               Local.execute_sql(conn, ~s|INSERT INTO m WITH "cte" X|, database: "cte_db")

      assert ins_with_as_err =~ "Expected: AS, found: X"

      assert {:error, %{status: 400, body: ins_with_id_err}} =
               Local.execute_sql(conn, "INSERT INTO m WITH 1", database: "cte_db")

      assert ins_with_id_err =~ "Expected: identifier, found: 1"

      assert {:error, %{status: 400, body: ins_with_table_err}} =
               Local.execute_sql(
                 conn,
                 ~s|INSERT INTO nosuch WITH "cte" AS (SELECT 1) SELECT 1|,
                 database: "cte_db"
               )

      assert ins_with_table_err =~ "table 'public.iox.nosuch' not found"

      assert {:error, %{status: 400, body: ins_with_cols_err}} =
               Local.execute_sql(
                 conn,
                 ~s|INSERT INTO m WITH "cte" (a) AS (SELECT 1) SELECT 1|,
                 database: "cte_db"
               )

      assert ins_with_cols_err =~ "Client.Local: INSERT with a WITH with a column list"

      assert {:ok, :written} =
               Local.write(conn, "m,host=a distincté=9i 1704067200000000000", database: "cte_db")

      assert {:ok, [%{"m" => 9}]} =
               Local.query_sql(conn, "SELECT min(distincté) AS m FROM m", database: "cte_db")

      for {bad_stmt, token} <- [
            {"DELETE$1", "DELETE$1"},
            {"DELETEé", "DELETEé"},
            {"INSERT$1", "INSERT$1"},
            {"UPDATE$1", "UPDATE$1"},
            {"VALUES$1", "VALUES$1"},
            {"FROM$1", "FROM$1"},
            {"case$1", "case$1"},
            {"caseé", "caseé"}
          ] do
        assert {:error, %{status: 400, body: stmt_err}} =
                 Local.execute_sql(conn, bad_stmt, database: "cte_db")

        assert stmt_err =~ "Expected: an SQL statement, found: #{token} at Line: 1, Column: 1"
      end

      for bare_create <- [
            "CREATE SEQUENCE IF NOT EXISTS",
            "CREATE EXTENSION IF NOT EXISTS"
          ] do
        assert {:error, %{status: 400, body: bare_err}} =
                 Local.execute_sql(conn, bare_create, database: "cte_db")

        assert bare_err =~ "Expected: identifier, found: EOF"
      end

      assert {:error, %{status: 400, body: create_db_err}} =
               Local.execute_sql(conn, "CREATE DATABASE dbé", database: "cte_db")

      assert create_db_err == "Error during planning: DDL not supported: CreateCatalog"

      assert {:error, %{status: 400, body: prep_err}} =
               Local.execute_sql(conn, "PREPARE p$1 AS SELECT 1", database: "cte_db")

      assert prep_err == "Error during planning: Statement not supported: Prepare"

      assert {:error, %{status: 400, body: iq_neg_not_err}} =
               Local.query_influxql(conn, "SELECT u FROM m WHERE - -not = 1", database: "cte_db")

      assert iq_neg_not_err =~ "unexpected unary expression"
    end

    test "InfluxQL lone selector expressions, time expressions, transforms, and SQL WHERE/LIKE/bounds edges" do
      {:ok, conn} = Local.start(databases: ["iq_db"], profile: :v3_core)

      assert {:ok, :written} =
               Local.write(
                 conn,
                 "m,host=a v=4.0,i=10i,u=5u 1704067200000000000\n" <>
                   "m,host=a v=8.0,i=10i,u=5u 1704067201000000000",
                 database: "iq_db"
               )

      assert {:ok, [%{"expr" => -4.0, "percentile" => 4.0}]} =
               Local.query_influxql(
                 conn,
                 "SELECT -v AS expr, percentile(v, 50) FROM m",
                 database: "iq_db"
               )

      assert {:error, %{status: 400, body: pct_err}} =
               Local.query_influxql(
                 conn,
                 "SELECT -percentile(v, 50) FROM m",
                 database: "iq_db"
               )

      assert pct_err =~ "arithmetic on percentile()"

      assert {:error, %{status: 500, body: sel_err}} =
               Local.query_influxql(
                 conn,
                 "SELECT -abs(max(v)) FROM m",
                 database: "iq_db"
               )

      assert sel_err =~ "unexpected selector function: abs"

      assert {:error, %{status: 400, body: shape_err}} =
               Local.query_influxql(
                 conn,
                 "SELECT abs(max(v) + 1) FROM m",
                 database: "iq_db"
               )

      assert shape_err =~ "a function over a selector in that shape"

      for iql <- [
            "SELECT * FROM m GROUP BY v",
            "SELECT count(*) FROM m GROUP BY v"
          ] do
        assert {:error, %{status: 400, body: grp_err}} =
                 Local.query_influxql(conn, iql, database: "iq_db")

        assert grp_err =~ "GROUP BY a field that the select list reads"
      end

      assert {:error, %{status: 400, body: drv_err}} =
               Local.query_influxql(conn, "SELECT derivative(mean(v)) FROM m", database: "iq_db")

      assert drv_err =~ "derivative aggregate requires a GROUP BY interval"

      assert InfluxQLTimeExpr.eval([{:raw, "+"}, {:duration, 10_000_000_000, "10s"}], 0) ==
               10_000_000_000

      for tokens <- [
            [{:raw, "-"}, {:str, "2024-01-01T00:00:00Z"}],
            [{:raw, "("}, {:duration, 10_000_000_000, "10s"}],
            [{:raw, "*"}, {:duration, 10_000_000_000, "10s"}],
            [
              {:duration, 9_223_372_036_854_775_807, "max"},
              {:raw, "+"},
              {:duration, 1, "1ns"}
            ]
          ] do
        assert {:refused, _msg} = catch_throw(InfluxQLTimeExpr.eval(tokens, 0))
      end

      assert InfluxQLTransform.run("elapsed", 1, [{10, nil}, {20, 1.0}, {35, 2.0}]) == [
               nil,
               0,
               15
             ]

      assert InfluxQLTransform.run("derivative", 1, [{10, 1.0}, {10, 2.0}]) == [nil, nil]

      assert catch_throw(InfluxQLTransform.run("moving_average", 1, [])) ==
               {:refused, "unsupported InfluxQL (moving_average() with the parameter 1)"}

      for bad_where <- [
            "WHERE AND NOT x = 1",
            "WHERE AND (x = 1)",
            "WHERE x = 1 y = 2"
          ] do
        assert {:error, %{status: 400}} = SQLWhere.only(bad_where)
      end

      assert {:error, %{status: 400, body: ilike_err}} =
               Local.query_sql(conn, "SELECT * FROM m WHERE i ILIKE '1%'", database: "iq_db")

      assert ilike_err =~
               "There isn't a common type to coerce Int64 and Utf8 in ILIKE expression"

      big_pat = String.duplicate("a%", 20_000)

      assert {:error, %{status: 400, body: pat_err}} =
               Local.query_sql(
                 conn,
                 "SELECT host LIKE ('#{big_pat}' || 'b') FROM m",
                 database: "iq_db"
               )

      assert pat_err =~ "a LIKE pattern of more than tens of thousands of characters"

      for exact_sql <- [
            "SELECT * FROM m WHERE -(-i) > 5 AND i < 5",
            "SELECT * FROM m WHERE 10 - i > 5 AND i > 5"
          ] do
        assert {:error, %{status: 500, body: exact_err}} =
                 Local.query_sql(conn, exact_sql, database: "iq_db")

        assert exact_err =~
                 "Internal error: Only intervals with the same data type are comparable"
      end

      assert {:error, %{status: 400, body: b_err}} =
               Local.query_sql(
                 conn,
                 "SELECT * FROM m WHERE i * -2 > 4 AND i > -2",
                 database: "iq_db"
               )

      assert b_err =~ "leaves it no value"

      assert InfluxQLText.quote_ident("a\nb") == "\"a\\nb\""

      assert {:ok, :written} =
               Local.write(conn, "notags x=1i 1704067200000000000", database: "iq_db")

      assert {:error, %{status: 400, body: split_err}} =
               Local.query_influxql(
                 conn,
                 "SHOW TAG KEYS FROM notags WHERE time != 0",
                 database: "iq_db"
               )

      assert split_err =~ "invalid time comparison operator: !="

      assert {:error, %{status: 400, body: meas_err}} =
               Local.query_influxql(
                 conn,
                 "SHOW MEASUREMENTS WHERE time != 0",
                 database: "iq_db"
               )

      assert meas_err =~ "invalid time comparison operator: !="

      assert {:error, %{status: 400, body: pos_err}} =
               Local.query_sql(
                 conn,
                 "SELECT i FROM m ORDER BY i + 1, 0",
                 database: "iq_db"
               )

      assert pos_err =~ "Order by index starts at 1"

      assert {:ok, _rows} =
               Local.query_sql(
                 conn,
                 "SELECT (i) + 1 FROM m GROUP BY (i) + 1",
                 database: "iq_db"
               )

      for sql <- ["SELECT AVG(\"time\") FROM m", "SELECT AVG((time)) FROM m"] do
        assert {:error, %{status: 400, body: avg_time_err}} =
                 Local.query_sql(conn, sql, database: "iq_db")

        assert avg_time_err =~ "Avg does not support inputs of type Timestamp(ns)."
      end

      assert {:ok, [%{"a" => 10.0}]} =
               Local.query_sql(
                 conn,
                 "WITH t AS (SELECT 10 AS time FROM m) SELECT AVG(time) AS a FROM t",
                 database: "iq_db"
               )

      assert {:ok, [%{"a\"b" => 1}]} =
               Local.query_sql(
                 conn,
                 ~s|WITH t AS (SELECT 1 AS "a""b" FROM m) SELECT DISTINCT ON ("a""b") * FROM t|,
                 database: "iq_db"
               )

      assert {:ok, [%{"a b" => 1, "order" => 2, "a\"b" => 3}]} =
               Local.query_sql(
                 conn,
                 ~s|WITH t AS (SELECT 1 AS "a b", 2 AS "order", 3 AS "a""b" FROM m) | <>
                   ~s|SELECT DISTINCT "a b", "order", "a""b" FROM t ORDER BY "a b"|,
                 database: "iq_db"
               )

      for note <- ["'limit -1 '", "'limit foo '", "'limit 1.5 '", "'offset -1 '"] do
        assert {:ok, []} =
                 Local.query_sql(
                   conn,
                   "SELECT * FROM m WHERE host = #{note}",
                   database: "iq_db"
                 )
      end

      for fold_sql <- [
            "SELECT sum(i) + CAST('abc' AS INT) FROM m WHERE false",
            "SELECT sum(CAST('abc' AS INT)) + 1 FROM m WHERE false",
            "SELECT count(*) FROM m WHERE false GROUP BY host HAVING count(*) > CAST('abc' AS INT)",
            "SELECT count(*) FROM m WHERE false GROUP BY i + CAST('abc' AS INT)"
          ] do
        assert {:error, %{status: 500, body: fold_err}} =
                 Local.query_sql(conn, fold_sql, database: "iq_db")

        assert fold_err =~ "Optimizer rule 'simplify_expressions' failed"
        assert fold_err =~ "Cannot cast string 'abc' to value of Int32 type"
      end

      assert {:ok, [%{"s" => 3.0}]} =
               Local.query_sql(
                 conn,
                 "SELECT sum(CASE WHEN i > 0 THEN 1 ELSE 2.5 END) + 1.0 AS s FROM m",
                 database: "iq_db"
               )

      assert {:error, %{status: 400, body: cte_cast_err}} =
               Local.query_sql(
                 conn,
                 "WITH t AS (SELECT CAST(sum(i) AS INT) AS x FROM m) SELECT x FROM t",
                 database: "iq_db"
               )

      assert cte_cast_err =~ "a CTE that casts to INT, SMALLINT or TINYINT"

      for dead_cte_sql <- [
            "WITH t AS (SELECT sum(-u) AS s FROM m) SELECT 1 FROM t WHERE false",
            "WITH t AS (SELECT count(*) AS c FROM m GROUP BY -u) SELECT 1 FROM t LIMIT 0"
          ] do
        assert {:ok, []} = Local.query_sql(conn, dead_cte_sql, database: "iq_db")
      end

      assert {:ok, [%{"c" => 2}]} =
               Local.query_sql(
                 conn,
                 "SELECT count(*) AS c FROM m GROUP BY i + $p",
                 database: "iq_db",
                 params: %{"p" => 1}
               )

      assert {:error, %{status: 400, body: group_param_err}} =
               Local.query_sql(
                 conn,
                 "SELECT count(*) AS c FROM m GROUP BY i + $p",
                 database: "iq_db"
               )

      assert group_param_err =~ "No value found for placeholder with name $p"

      assert {:error, %{status: 400, body: group_zero_err}} =
               Local.query_sql(
                 conn,
                 "SELECT count(*) AS c FROM m GROUP BY i + $0",
                 database: "iq_db"
               )

      assert group_zero_err =~ "Invalid placeholder, zero is not a valid index: $0"

      assert {:error, %{status: 400, body: group_abs_err}} =
               Local.query_sql(
                 conn,
                 "SELECT count(*) AS c FROM m WHERE false GROUP BY abs(host)",
                 database: "iq_db"
               )

      assert group_abs_err =~ "Function 'abs' expects NativeType::Numeric"

      assert {:error, %{status: 400, body: group_neg_err}} =
               Local.query_sql(
                 conn,
                 "SELECT count(*) AS c FROM m GROUP BY -u",
                 database: "iq_db"
               )

      assert group_neg_err =~
               "Error during planning: Negation only supports numeric, interval and timestamp types"

      assert {:ok, [%{"c" => 2}]} =
               Local.query_sql(
                 conn,
                 "SELECT count(*) AS c FROM m GROUP BY CASE WHEN v > 5.0 THEN 1 ELSE 1.0 END",
                 database: "iq_db"
               )

      assert SQLRegexRewrite.unverified("^a[\\x{62}]c$", "~*") =~
               "anchored literal beside a case-insensitive operator"

      assert {:ok, [%{"c" => 2}]} =
               Local.query_sql(
                 conn,
                 "SELECT count(*) AS c FROM m WHERE host ~ '[\\x{61}]'",
                 database: "iq_db"
               )

      assert {:error, %{status: 400, body: bad_class_hex_err}} =
               Local.query_sql(
                 conn,
                 "SELECT count(*) AS c FROM m WHERE host ~ '[\\x{D800}]'",
                 database: "iq_db"
               )

      assert bad_class_hex_err =~ "escape in a character class the double does not read"

      assert {:error, %{status: 400, body: cr_limit_err}} =
               Local.query_influxql(
                 conn,
                 "SELECT i FROM m LIMIT\r99999999999999999999",
                 database: "iq_db"
               )

      assert cr_limit_err =~ "invalid InfluxQL statement at pos 16. Parsing Error: Nom"

      for bad_alias_iq <- [
            "SELECT (i)AS 1 FROM m",
            "SELECT (i)AS select FROM m",
            "SELECT (i)AS FROM m"
          ] do
        assert {:error, %{status: 400, body: bad_alias_err}} =
                 Local.query_influxql(conn, bad_alias_iq, database: "iq_db")

        assert bad_alias_err =~ "invalid field alias, expected identifier at pos 12"
      end

      assert {:error, %{status: 405, body: insert_quoted_table_err}} =
               Local.query_sql(
                 conn,
                 ~S(INSERT INTO m TABLE "a""b"),
                 database: "iq_db"
               )

      assert insert_quoted_table_err ==
               ~S(This feature is not implemented: Query TABLE a"b not implemented yet)

      assert {:error, %{status: 400, body: insert_bad_table_err}} =
               Local.query_sql(
                 conn,
                 "INSERT INTO m TABLE 1",
                 database: "iq_db"
               )

      assert insert_bad_table_err ==
               ~S[SQL error: ParserError("Expected: Table name, found: 1 at Line: 1, Column: 21")]

      assert {:error, %{status: 405, body: insert_paren_table_err}} =
               Local.query_sql(
                 conn,
                 "INSERT INTO m (TABLE main)",
                 database: "iq_db"
               )

      assert insert_paren_table_err ==
               "This feature is not implemented: Query TABLE main not implemented yet"

      assert {:error, %{status: 400, body: time_with_err}} =
               Local.query_sql(
                 conn,
                 "UPDATE m SET host = CAST(1 AS time with)",
                 database: "iq_db"
               )

      assert time_with_err ==
               ~S[SQL error: ParserError("Expected: TIME, found: ) at Line: 1, Column: 40")]

      assert {:error, %{status: 400, body: time_with_time_err}} =
               Local.query_sql(
                 conn,
                 "UPDATE m SET host = CAST(1 AS time with time x)",
                 database: "iq_db"
               )

      assert time_with_time_err ==
               ~S[SQL error: ParserError("Expected: ZONE, found: x at Line: 1, Column: 46")]

      assert SQLRewrite.into?("SELECT coalesce(1, into) INTO t2 FROM m")

      assert SQLRewrite.apply("SELECT coalesce(1, into) INTO t2 FROM m") ==
               "SELECT coalesce(1, into)   FROM m"

      assert {:error, %{status: 400, body: into_ddl_err}} =
               Local.query_sql(
                 conn,
                 "SELECT coalesce(1, i) INTO t2 FROM m",
                 database: "iq_db"
               )

      assert into_ddl_err == "Error during planning: DDL not supported: CreateMemoryTable"

      assert SQLRewrite.apply("SELECT CAST(1 AS order) FROM m") ==
               "SELECT CAST(1 AS order) FROM m"

      assert SQLRewrite.apply("SELECT TRY_CAST(1 AS having) FROM m") ==
               "SELECT TRY_CAST(1 AS having) FROM m"

      assert SQLRewrite.apply("SELECT CAST(1 AS int) AS order FROM m") ==
               ~S[SELECT CAST(1 AS int) AS "order" FROM m]

      assert {:error, %{status: 400, body: cast_kw_err}} =
               SQLParser.parse_select(SQLRewrite.apply("SELECT CAST(1 AS order) FROM m"))

      assert cast_kw_err == "Client.Local: a cast to the type order"
    end

    test "preserves quoted structural keywords, quoted CTE names, quoted table aliases, and synced filter trees" do
      {:ok, conn} = Local.start(databases: ["iq_db"])
      on_exit(fn -> Local.stop(conn) end)

      assert {:ok, :written} =
               Local.write(
                 conn,
                 ~S(m,host=a case=1i,when=2i,then=3i,else=4i,end=5i,over=6i,order=7i,u=10u,b=true,a\ b=8i 1000),
                 database: "iq_db",
                 precision: :nanosecond
               )

      assert {:ok,
              [
                %{
                  "end" => 2,
                  "when" => 3,
                  "over" => 4,
                  "res" => 3,
                  "ab" => 8,
                  "ord" => 7
                }
              ]} =
               Local.query_sql(
                 conn,
                 ~S[SELECT "case" + 1 "end", CASE "when" WHEN 2 THEN "then" ELSE "end" END "when", "over" - 2 AS "over", "else" - "case" AS res, t."a b" AS ab, "t"."order" AS ord FROM m AS "t" WHERE "t"."case" = 1],
                 database: "iq_db"
               )

      assert {:ok, [%{"v" => 8, "w" => 7}]} =
               Local.query_sql(
                 conn,
                 ~S[WITH "my cte" AS (SELECT "a b" AS v FROM m), "select" AS (SELECT "order" AS w FROM m) SELECT "L".v, "R Id".w FROM "my cte" AS "L" CROSS JOIN "select" AS "R Id"],
                 database: "iq_db"
               )

      assert {:error, %{status: 400, body: bound_pred_err}} =
               Local.query_sql(
                 conn,
                 "SELECT * FROM m WHERE coalesce($p, NULL)",
                 database: "iq_db",
                 params: %{"p" => "hello"}
               )

      assert bound_pred_err ==
               ~S[Error during planning: Cannot create filter with non-boolean predicate 'coalesce(Utf8("hello"), NULL)' returning Utf8]

      assert {:error, %{status: 400, body: bound_and_err}} =
               Local.query_sql(
                 conn,
                 "SELECT * FROM m WHERE coalesce($p, NULL) AND b",
                 database: "iq_db",
                 params: %{"p" => "hello"}
               )

      assert bound_and_err ==
               "type_coercion\ncaused by\nError during planning: Cannot infer common argument type for logical boolean operation Utf8 AND Boolean"

      assert {:error, %{status: 400, body: double_neg_pred_err}} =
               Local.query_sql(
                 conn,
                 "SELECT * FROM m WHERE -(-u)",
                 database: "iq_db"
               )

      assert double_neg_pred_err ==
               "Error during planning: Cannot create filter with non-boolean predicate 'm.u' returning UInt64"

      assert {:error, %{status: 400, body: having_uint_err}} =
               Local.query_sql(
                 conn,
                 "SELECT count(*) FROM m GROUP BY u HAVING u + u",
                 database: "iq_db"
               )

      assert having_uint_err ==
               "Error during planning: Cannot create filter with non-boolean predicate 'm.u + m.u' returning UInt64"

      assert {:error, %{status: 400, body: having_param_err}} =
               Local.query_sql(
                 conn,
                 "SELECT count(*) FROM m GROUP BY u HAVING coalesce($p, NULL)",
                 database: "iq_db",
                 params: %{"p" => "hello"}
               )

      assert having_param_err ==
               ~S[Error during planning: Cannot create filter with non-boolean predicate 'coalesce(Utf8("hello"), NULL)' returning Utf8]

      assert {:ok,
              [
                %{
                  "a" => "",
                  "b" => "!",
                  "c" => "hello and",
                  "d" => "x is",
                  "e" => "y in"
                }
              ]} =
               Local.query_sql(
                 conn,
                 "SELECT '' a, '!' b, 'hello and' c, 'x is' d, 'y in' e FROM m",
                 database: "iq_db"
               )
    end

    test "supports double-quoted table names in SHOW COLUMNS and DESCRIBE" do
      {:ok, conn} = Local.start(databases: ["iq_db"])
      on_exit(fn -> Local.stop(conn) end)

      assert {:ok, :written} =
               Local.write(
                 conn,
                 ~S(Cpu,host=a v=1i 1000) <>
                   "\n" <>
                   ~S(extended v=2i 1000) <>
                   "\n" <>
                   ~S(a'b v=3i 1000),
                 database: "iq_db",
                 precision: :nanosecond
               )

      assert {:ok, cols} =
               Local.query_sql(conn, ~S[SHOW COLUMNS FROM "Cpu"], database: "iq_db")

      assert Enum.map(cols, & &1["column_name"]) == ["host", "time", "v"]

      assert {:ok, ^cols} =
               Local.query_sql(conn, ~S[SHOW COLUMNS FROM iox."Cpu"], database: "iq_db")

      assert {:ok, ^cols} =
               Local.query_sql(
                 conn,
                 ~S[SHOW COLUMNS FROM "public"."iox"."Cpu"],
                 database: "iq_db"
               )

      assert {:ok, desc_cols} =
               Local.query_sql(conn, ~S[DESCRIBE "Cpu"], database: "iq_db")

      assert Enum.map(desc_cols, & &1["column_name"]) == ["host", "time", "v"]

      assert {:ok, ext_cols} =
               Local.query_sql(conn, ~S[DESC "extended"], database: "iq_db")

      assert Enum.map(ext_cols, & &1["column_name"]) == ["time", "v"]

      assert {:ok, quote_cols} =
               Local.query_sql(conn, ~S[SHOW COLUMNS FROM "a'b"], database: "iq_db")

      assert Enum.map(quote_cols, & &1["column_name"]) == ["time", "v"]

      assert {:error,
              %{status: 400, body: "Error during planning: table 'public.iox.cpu' not found"}} =
               Local.query_sql(conn, "SHOW COLUMNS FROM Cpu", database: "iq_db")

      assert {:error,
              %{
                status: 400,
                body:
                  ~S[SQL error: ParserError("Expected: identifier, found: . at Line: 1, Column: 14")]
              }} =
               Local.query_sql(conn, "DESC extended.Cpu", database: "iq_db")
    end

    test "handles between-prefixed columns and keyword aliases in ORDER BY and InfluxQL WHERE/SHOW" do
      {:ok, conn} = Local.start(databases: ["iq_db"])
      on_exit(fn -> Local.stop(conn) end)

      assert {:ok, :written} =
               Local.write(
                 conn,
                 ~S(m,host=a,true=yes,null=none between_a=1i,between=2i,v=10i,and=5i,b=true 1000) <>
                   "\n" <>
                   ~S(m,host=b,true=no,null=some between_a=1i,between=3i,v=20i,and=6i,b=true 2000),
                 database: "iq_db",
                 precision: :nanosecond
               )

      assert {:ok, [%{"v" => 10}, %{"v" => 20}]} =
               Local.query_sql(
                 conn,
                 ~S[SELECT v FROM m AS t WHERE between_a = 1 AND t."between" >= 2 AND (host = 'a' OR "b") AND time < now()AND v >= 10 ORDER BY v],
                 database: "iq_db"
               )

      assert {:ok, [%{"v" => 10}]} =
               Local.query_sql(
                 conn,
                 "SELECT v FROM m WHERE between_a = 1\rAND v = 10",
                 database: "iq_db"
               )

      assert {:ok, [%{"where" => 20}, %{"where" => 10}]} =
               Local.query_sql(
                 conn,
                 ~S[SELECT v AS "where" FROM m ORDER BY 1 DESC],
                 database: "iq_db"
               )

      assert {:ok, [%{"having" => 1, "host" => "b"}, %{"having" => 1, "host" => "a"}]} =
               Local.query_sql(
                 conn,
                 ~S[SELECT host, count(*) AS "having" FROM m GROUP BY host ORDER BY 2 DESC, 1 DESC],
                 database: "iq_db"
               )

      assert {:ok, [%{"v" => 10}]} =
               Local.query_influxql(
                 conn,
                 ~S[SELECT v FROM m WHERE "and" = 5 AND "true" = 'yes' AND "null" = 'none'],
                 database: "iq_db"
               )

      assert {:error,
              %{
                status: 400,
                body: "Error during planning: expected string but got regex"
              }} =
               Local.query_influxql(
                 conn,
                 ~S[SHOW MEASUREMENTS WITH MEASUREMENT = /a\/b--c;d/],
                 database: "iq_db"
               )

      assert {:ok, [%{"v" => 10}, %{"v" => 20}]} =
               Local.query_influxql(
                 conn,
                 "SELECT v FROM /m|a--b;into/ GROUP BY /host|x--y;limit 1/",
                 database: "iq_db"
               )

      {:ok, ent} = Local.start(databases: ["ent_db"], profile: :v3_enterprise)
      on_exit(fn -> Local.stop(ent) end)

      assert {:ok, :written} =
               Local.write(
                 ent,
                 ~S(m,host=a v=1i 1000) <>
                   "\n" <>
                   ~S(m,host=b v=2i 2000) <>
                   "\n" <>
                   ~S(m,host=c v=3i 3000) <>
                   "\n" <>
                   ~S(r,rk=x rv=9i 1000) <>
                   "\n" <>
                   ~S(a\ b,host=a v=5i 1000),
                 database: "ent_db",
                 precision: :nanosecond
               )

      assert {:ok, [%{"v" => 5}]} =
               Local.query_sql(
                 ent,
                 ~S[SELECT t.v FROM iox."a b" AS t],
                 database: "ent_db"
               )

      assert {:ok, rows} =
               Local.query_sql(
                 ent,
                 "SELECT m.v, r.rv, iox.r.rk FROM m CROSS JOIN iox.r WHERE m.host = 'a'",
                 database: "ent_db"
               )

      assert rows == [%{"rk" => "x", "rv" => 9, "v" => 1}]

      assert {:ok, %{"rows_affected" => 1}} =
               Local.execute_sql(
                 ent,
                 "DELETE FROM iox.m AS t WHERE t.host = 'a'",
                 database: "ent_db"
               )

      assert {:ok, %{"rows_affected" => 1}} =
               Local.execute_sql(
                 ent,
                 "DELETE FROM public.iox.m WHERE m.host = 'b'",
                 database: "ent_db"
               )

      assert {:ok, %{"rows_affected" => 1}} =
               Local.execute_sql(
                 ent,
                 "DELETE FROM m WHERE m.host = 'c'",
                 database: "ent_db"
               )

      assert {:ok, []} = Local.query_sql(ent, "SELECT * FROM m", database: "ent_db")

      {:ok, v2} = Local.start(databases: ["bkt"], profile: :v2)
      on_exit(fn -> Local.stop(v2) end)

      assert {:error, %{status: 400, body: body}} =
               Local.query_flux(
                 v2,
                 ~S[from(bucket: "bkt") |> range(start: -1h) |> yield("a:b")]
               )

      assert body =~ ~S[unexpected argument \"a:b\"]
    end

    test "parenthesized CTE bodies, trailing-dot float implicit aliases, GROUP BY expression vs quoted alias, and InfluxQL regex column aliases" do
      {:ok, conn} = Local.start(databases: ["test_db"])
      on_exit(fn -> Local.stop(conn) end)

      assert {:ok, :written} =
               Local.write(
                 conn,
                 "m,host=a a=1i,b=2i,v=10i 1000000000\n" <>
                   "m,host=b a=1i,b=2i,v=20i 2000000000",
                 database: "test_db",
                 precision: :nanosecond
               )

      assert {:ok, [%{"a" => 1}]} =
               Local.query_sql(
                 conn,
                 "WITH t AS ((SELECT 1 AS a)) (SELECT a FROM t)",
                 database: "test_db"
               )

      assert {:ok, [%{"a" => 1.0}]} =
               Local.query_sql(
                 conn,
                 "SELECT 1. a FROM m LIMIT 1",
                 database: "test_db"
               )

      assert {:ok, rows} =
               Local.query_sql(
                 conn,
                 ~S[SELECT a + b AS "v + 1", v + 1 AS v1 FROM m GROUP BY a, b, v + 1 ORDER BY v1],
                 database: "test_db"
               )

      assert rows == [
               %{"v + 1" => 3, "v1" => 11},
               %{"v + 1" => 3, "v1" => 21}
             ]

      assert {:error, %{status: 400, body: body}} =
               Local.query_influxql(
                 conn,
                 "SELECT /v/ AS select FROM m",
                 database: "test_db"
               )

      assert body =~ "invalid field alias, expected identifier"

      assert {:error, %{status: 400, body: body}} =
               Local.query_influxql(
                 conn,
                 "SELECT /v/ AS 1 FROM m",
                 database: "test_db"
               )

      assert body =~ "invalid field alias, expected identifier"

      assert {:error, %{status: 400, body: body}} =
               Local.query_influxql(
                 conn,
                 "SELECT /v/ as x, v( FROM m",
                 database: "test_db"
               )

      assert body =~ ~S[Parsing Failure: Nom("FROM m", Char)]
    end

    test "supports InfluxQL measurements containing double quotes and SQL compound column qualifiers on quoted tables" do
      {:ok, conn} = Local.start(databases: ["test_db"])
      on_exit(fn -> Local.stop(conn) end)

      now_ns = System.os_time(:nanosecond)

      assert {:ok, :written} =
               Local.write(
                 conn,
                 ~s(a"b,host=s1 v=7i #{now_ns}\na\\ b,host=s1 v=9i #{now_ns}),
                 database: "test_db",
                 precision: :nanosecond
               )

      assert {:ok, [%{"iox::measurement" => ~s(a"b), "v" => 7}]} =
               Local.query_influxql(
                 conn,
                 ~S(SELECT v FROM "a\"b" WHERE v = 7),
                 database: "test_db"
               )

      assert {:ok, [%{"iox::measurement" => ~s(a"b), "tagKey" => "host"}]} =
               Local.query_influxql(
                 conn,
                 ~S(SHOW TAG KEYS FROM "a\"b" WHERE v = 7),
                 database: "test_db"
               )

      assert {:ok, [%{"a" => 9, "b" => 9, "c" => 9}]} =
               Local.query_sql(
                 conn,
                 ~S(SELECT "a b".v AS a, iox."a b".v AS b, public.iox."a b".v AS c FROM iox."a b"),
                 database: "test_db"
               )

      assert {:ok, [%{"a" => 9, "b" => 9, "c" => 9}]} =
               Local.query_sql(
                 conn,
                 ~S(SELECT "a b".v AS a, iox."a b".v AS b, public.iox."a b".v AS c FROM "a b"),
                 database: "test_db"
               )

      assert {:ok, :written} =
               Local.write(
                 conn,
                 [
                   "a.b,host=s1 v=11i #{now_ns}",
                   "iox,host=s1 v=13i #{now_ns}",
                   "public,host=s1 v=17i #{now_ns}",
                   "date_bin_metrics,host=s1 v=19i,date_bin=23i #{now_ns}"
                 ]
                 |> Enum.join("\n"),
                 database: "test_db",
                 precision: :nanosecond
               )

      assert {:ok, [%{"a" => 11, "b" => 11, "c" => 11}]} =
               Local.query_sql(
                 conn,
                 ~S(SELECT "a.b".v AS a, iox."a.b".v AS b, public.iox."a.b".v AS c FROM "a.b"),
                 database: "test_db"
               )

      assert {:ok, [%{"a" => 11}]} =
               Local.query_sql(
                 conn,
                 ~S(SELECT "a.b".v AS a FROM "a.b" AS "a.b"),
                 database: "test_db"
               )

      assert {:error, %{status: 400, body: unquoted_dot_err}} =
               Local.query_sql(
                 conn,
                 ~S(SELECT a.b.v FROM "a.b"),
                 database: "test_db"
               )

      assert unquoted_dot_err =~ "unsupported column: a.b.v"

      assert {:ok, [%{"a" => 13, "b" => 13, "c" => 13}]} =
               Local.query_sql(
                 conn,
                 "SELECT iox.v AS a, iox.iox.v AS b, public.iox.iox.v AS c FROM iox",
                 database: "test_db"
               )

      assert {:ok, [%{"a" => 17, "b" => 17, "c" => 17}]} =
               Local.query_sql(
                 conn,
                 "SELECT public.v AS a, iox.public.v AS b, public.iox.public.v AS c FROM public",
                 database: "test_db"
               )

      assert {:ok, [%{"v" => 19, "date_bin" => 23, "date_bin_alias" => 19}]} =
               Local.query_sql(
                 conn,
                 "SELECT v, date_bin, v AS date_bin_alias FROM date_bin_metrics",
                 database: "test_db"
               )
    end

    test "distinguishes double-quoted numeric/dot-prefixed ORDER BY columns from ordinals and unescapes InfluxQL select quotes" do
      {:ok, conn} = Local.start(databases: ["test_db"])
      on_exit(fn -> Local.stop(conn) end)

      assert {:ok, :written} =
               Local.write(
                 conn,
                 ~S(m,host=a v=20i,99=2i,.a=5i,a"b=10i 1704067200000000000) <>
                   "\n" <>
                   ~S(m,host=b v=10i,99=1i,.a=3i,a"b=20i 1704067201000000000),
                 database: "test_db",
                 precision: :nanosecond
               )

      assert {:ok, [%{"99" => 10}, %{"99" => 20}]} =
               Local.query_sql(
                 conn,
                 ~S(SELECT v AS "99" FROM m ORDER BY 1 ASC),
                 database: "test_db"
               )

      assert {:ok, [%{"99" => 10}, %{"99" => 20}]} =
               Local.query_sql(
                 conn,
                 ~S(SELECT v AS "99" FROM m ORDER BY "99" ASC),
                 database: "test_db"
               )

      assert {:ok, [%{"99" => 1, ".a" => 3}, %{"99" => 2, ".a" => 5}]} =
               Local.query_sql(
                 conn,
                 ~S(SELECT "99", ".a" FROM m ORDER BY "99" ASC, ".a" ASC),
                 database: "test_db"
               )

      assert {:error, %{status: 500, body: missing_err}} =
               Local.query_sql(
                 conn,
                 ~S(SELECT * FROM m ORDER BY "2"),
                 database: "test_db"
               )

      assert missing_err =~ ~S(No field named "2")

      assert {:error, %{status: 400, body: distinct_err}} =
               Local.query_sql(
                 conn,
                 ~S(SELECT DISTINCT v FROM m ORDER BY "99"),
                 database: "test_db"
               )

      assert distinct_err =~
               ~S(For SELECT DISTINCT, ORDER BY expressions m."99" must appear in select list)

      assert {:ok,
              [
                %{
                  "a\"b" => 10,
                  "c\"d" => 20,
                  "i\"j" => 21,
                  "v" => 20
                },
                %{
                  "a\"b" => 20,
                  "c\"d" => 10,
                  "i\"j" => 11,
                  "v" => 10
                }
              ]} =
               Local.query_influxql(
                 conn,
                 ~S[SELECT "a\"b", v AS "c\"d", v + 1 AS "i\"j", /v/ AS "k\"l" FROM m],
                 database: "test_db"
               )

      assert {:ok, [%{"e\"f" => 15.0, "g\"h" => 2}]} =
               Local.query_influxql(
                 conn,
                 ~S[SELECT mean("a\"b") AS "e\"f", count(distinct("a\"b")) AS "g\"h" FROM m],
                 database: "test_db"
               )

      assert {:error, %{status: 400, body: top_err}} =
               Local.query_influxql(
                 conn,
                 ~S[SELECT top(v, 'a\'b') FROM m],
                 database: "test_db"
               )

      assert top_err =~ ~S|got Literal(String("a'b"))|

      assert {:error, %{status: 400, body: pct_err}} =
               Local.query_influxql(
                 conn,
                 ~S[SELECT percentile(*, 'a\'b') FROM m],
                 database: "test_db"
               )

      assert pct_err =~ ~S|got Literal(String("a'b"))|

      assert {:error, %{status: 400, body: unterm_rp}} =
               Local.query_influxql(
                 conn,
                 ~S[SHOW MEASUREMENTS ON test_db."rp],
                 database: "test_db"
               )

      assert unterm_rp =~ "unterminated string literal"

      assert {:error, %{status: 400, body: esc_rp}} =
               Local.query_influxql(
                 conn,
                 ~S[SHOW MEASUREMENTS ON test_db."r\xp"],
                 database: "test_db"
               )

      assert esc_rp =~ "invalid escape sequence"

      assert {:error, %{status: 400, body: mismatch_rp}} =
               Local.query_influxql(
                 conn,
                 ~S[SHOW MEASUREMENTS ON test_db."x y"],
                 database: "test_db"
               )

      assert mismatch_rp =~ ~S[query string (test_db/"x y")]

      assert {:error, %{status: 400, body: join_compound_err}} =
               Local.query_sql(
                 conn,
                 "SELECT * FROM m CROSS JOIN a.b.c.d",
                 database: "test_db"
               )

      assert join_compound_err =~
               "Unsupported compound identifier 'a.b.c.d'. Expected 1, 2 or 3 parts, got 4"

      assert {:error, %{status: 400, body: join_schema_err}} =
               Local.query_sql(
                 conn,
                 "SELECT * FROM m CROSS JOIN wrong.b",
                 database: "test_db"
               )

      assert join_schema_err =~ "table 'public.wrong.b' not found"

      {:ok, ent} = Local.start(databases: ["ent_db"], profile: :v3_enterprise)
      on_exit(fn -> Local.stop(ent) end)

      assert {:ok, :written} =
               Local.write(
                 ent,
                 ~S(a\ b,host=a v=5i 1000) <> "\n" <> ~S(a\ b,host=b v=6i 2000),
                 database: "ent_db",
                 precision: :nanosecond
               )

      assert {:ok, %{"rows_affected" => 1}} =
               Local.execute_sql(
                 ent,
                 ~S[DELETE FROM iox."a b" WHERE iox."a b".host = 'a'],
                 database: "ent_db"
               )

      assert {:ok, [%{"v" => 6}]} =
               Local.query_sql(
                 ent,
                 ~S[SELECT v FROM iox."a b"],
                 database: "ent_db"
               )

      assert {:error, %{status: 400, body: del_compound_err}} =
               Local.execute_sql(
                 ent,
                 "DELETE FROM a.b.c.d",
                 database: "ent_db"
               )

      assert del_compound_err =~
               "Unsupported compound identifier 'a.b.c.d'. Expected 1, 2 or 3 parts, got 4"

      assert {:error, %{status: 400, body: del_schema_err}} =
               Local.execute_sql(
                 ent,
                 "DELETE FROM wrong.iox.m",
                 database: "ent_db"
               )

      assert del_schema_err =~ "table 'wrong.iox.m' not found"

      assert {:error, %{status: 400, body: alias_schema_err}} =
               Local.query_sql(
                 conn,
                 "SELECT bad.v FROM bad.m AS bad",
                 database: "test_db"
               )

      assert alias_schema_err =~ "table 'public.bad.m' not found"

      assert {:error, %{status: 400, body: join_left_schema_err}} =
               Local.query_sql(
                 conn,
                 "SELECT v FROM bad.m CROSS JOIN bad",
                 database: "test_db"
               )

      assert join_left_schema_err =~ "table 'public.bad.m' not found"

      assert {:ok, [%{"v" => 10}, %{"v" => 20}]} =
               Local.query_sql(
                 conn,
                 "WITH m AS (SELECT 99 AS v FROM m) SELECT t.v FROM iox.m AS t ORDER BY t.v",
                 database: "test_db"
               )

      assert {:ok, [%{"v" => 99}, %{"v" => 99}]} =
               Local.query_sql(
                 conn,
                 ~S[WITH m AS (SELECT 99 AS v FROM m) SELECT "a.b".v FROM m AS "a.b"],
                 database: "test_db"
               )

      assert {:ok, :written} =
               Local.write(conn, "b w=7i 1000", database: "test_db", precision: :nanosecond)

      assert {:ok, [%{"v" => 10, "w" => 7}, %{"v" => 20, "w" => 7}]} =
               Local.query_sql(
                 conn,
                 "WITH b AS (SELECT 99 AS w FROM m) SELECT m.v, b.w FROM m CROSS JOIN iox.b ORDER BY m.v",
                 database: "test_db"
               )

      assert {:error, %{status: 400, body: where_fn_err}} =
               Local.query_sql(
                 conn,
                 "SELECT v FROM m WHERE my_sum(v) > 0",
                 database: "test_db"
               )

      assert where_fn_err =~ "the function my_sum is not one the double has"

      assert {:error, %{status: 400, body: order_fn_err}} =
               Local.query_sql(
                 conn,
                 "SELECT v FROM m ORDER BY my_sum(v)",
                 database: "test_db"
               )

      assert order_fn_err =~ "the function my_sum is not one the double has"

      for unnamed_sql <- [
            "SELECT m.v + 1 FROM m CROSS JOIN b ORDER BY 1",
            "SELECT m.v + 1 FROM m CROSS JOIN b ORDER BY bad_col",
            "SELECT m.v + 1, count(*) FROM m CROSS JOIN b GROUP BY m.v ORDER BY bad_col"
          ] do
        assert {:error, %{status: 400, body: unnamed_err}} =
                 Local.query_sql(conn, unnamed_sql, database: "test_db")

        assert unnamed_err =~
                 "the name the engine gives this select item cannot be written here"
      end

      assert {:ok, [%{"v" => 10}]} =
               Local.query_sql(
                 conn,
                 "SELECT v FROM m WHERE (v BETWEEN 5 AND 15) IS TRUE AND v = 10",
                 database: "test_db"
               )

      assert {:ok, [%{"v" => 10}]} =
               Local.query_sql(
                 conn,
                 "SELECT v FROM m WHERE coalesce(v BETWEEN 5 AND 15, false) AND v = 10",
                 database: "test_db"
               )

      assert {:ok, [%{"v" => 10}]} =
               Local.query_sql(
                 conn,
                 "SELECT v FROM m WHERE (v IS DISTINCT FROM 20) IS TRUE AND v = 10",
                 database: "test_db"
               )

      assert {:ok, [%{"v" => 10}]} =
               Local.query_sql(
                 conn,
                 "SELECT v FROM m WHERE coalesce(v IS DISTINCT FROM 20, false) AND v = 10",
                 database: "test_db"
               )

      assert {:ok, [%{"v" => 10}]} =
               Local.query_sql(
                 conn,
                 "SELECT v FROM m WHERE CASE WHEN v BETWEEN 5 AND 15 THEN true ELSE false END AND v = 10",
                 database: "test_db"
               )

      assert {:ok, [%{"v" => 10}]} =
               Local.query_sql(
                 conn,
                 "SELECT v FROM m WHERE CASE WHEN v IS DISTINCT FROM 20 THEN true ELSE false END AND v = 10",
                 database: "test_db"
               )

      assert {:ok, [%{"v + 1" => 11, "count(*)" => 1}, %{"v + 1" => 21, "count(*)" => 1}]} =
               Local.query_sql(
                 conn,
                 ~S[SELECT v + 1 AS "v + 1", count(*) FROM m GROUP BY "v + 1" ORDER BY "v + 1"],
                 database: "test_db"
               )

      assert {:ok, [%{"v" => 10}, %{"v" => 20}]} =
               Local.query_sql(
                 conn,
                 "SELECT as.v FROM m AS as ORDER BY as.v",
                 database: "test_db"
               )

      assert SQLRewrite.into?("SELECT 1 AS select INTO t2 FROM m")
      assert :ok = Local.check_sql("SELECT ALL v FROM (m) WHERE v == 10")
      assert :ok = Local.check_sql("SELECT m.v, b.w FROM m, b")

      assert :ok =
               Local.check_sql(
                 "SELECT `v` AS having FROM m OFFSET 1 ROWS FETCH FIRST 5 ROWS ONLY"
               )

      assert {:error, %{status: 400, body: bad_time_err}} =
               Local.query_influxql(
                 conn,
                 ~S|SELECT v FROM m WHERE time > 'a\'b'|,
                 database: "test_db"
               )

      assert bad_time_err =~ "the time 'a'b' in a form the double does not read"

      assert {:ok,
              [%{"iox::measurement" => "m", "v" => 20}, %{"iox::measurement" => "m", "v" => 10}]} =
               Local.query_influxql(
                 conn,
                 ~S|SELECT v FROM test_db.autogen.m, test_db.autogen./^m;a--b$/|,
                 database: "test_db"
               )

      assert {:error, %{status: 405, body: show_rp_err}} =
               Local.query_influxql(
                 conn,
                 "SHOW TAG KEYS FROM rp./a;b--c/",
                 database: "test_db"
               )

      assert show_rp_err =~ "retention policy in from clause"

      for show_db_sql <- [
            "SHOW TAG KEYS FROM db.rp./a;b--c/",
            "SHOW TAG KEYS FROM db../a;b--c/"
          ] do
        assert {:error, %{status: 405, body: show_db_err}} =
                 Local.query_influxql(conn, show_db_sql, database: "test_db")

        assert show_db_err =~ "database name in from clause"
      end

      assert {:error, %{status: 400, body: show_esc_str}} =
               Local.query_influxql(
                 conn,
                 ~S|SHOW MEASUREMENTS WHERE host = 'a\xb'|,
                 database: "test_db"
               )

      assert show_esc_str =~
               ~S|invalid escape sequence, expected \\, \' or \n at pos 34|

      assert {:error, %{status: 400, body: show_esc_name}} =
               Local.query_influxql(
                 conn,
                 ~S|SHOW MEASUREMENTS WHERE "a\xb" = 1|,
                 database: "test_db"
               )

      assert show_esc_name =~
               ~S|invalid escape sequence, expected \\, \" or \n at pos 27|

      assert {:error, %{status: 400, body: show_where_op_err}} =
               Local.query_influxql(
                 conn,
                 "SHOW MEASUREMENTS WHERE n >== 1 AND s = 'a",
                 database: "test_db"
               )

      assert show_where_op_err =~ "invalid conditional expression at pos 28"

      assert {:error, %{status: 400, body: show_where_leftover_err}} =
               Local.query_influxql(
                 conn,
                 "SHOW MEASUREMENTS WHERE n > 1 'a",
                 database: "test_db"
               )

      assert show_where_leftover_err =~
               ~S|invalid InfluxQL statement at pos 30. Parsing Error: Nom("'a", Tag)|

      assert {:error, %{status: 400, body: group_esc_err}} =
               Local.query_influxql(
                 conn,
                 ~S|SELECT count(v) FROM m GROUP BY "a\xb|,
                 database: "test_db"
               )

      assert group_esc_err =~
               ~S|invalid escape sequence, expected \\, \" or \n at pos 35|

      assert {:error, %{status: 400, body: show_from_esc_err}} =
               Local.query_influxql(
                 conn,
                 ~S|SHOW TAG KEYS FROM "a\_b|,
                 database: "test_db"
               )

      assert show_from_esc_err =~
               ~S|invalid escape sequence, expected \\, \" or \n at pos 22|

      assert {:error, %{status: 400, body: group_offset_esc_err}} =
               Local.query_influxql(
                 conn,
                 ~S|SELECT count(v) FROM m GROUP BY time(1h, 'a\'b')|,
                 database: "test_db"
               )

      assert group_offset_esc_err =~ "GROUP BY time() with a timestamp offset"

      assert {:error, %{status: 400, body: group_offset_bad_esc}} =
               Local.query_influxql(
                 conn,
                 ~S|SELECT count(v) FROM m GROUP BY time(1h, 'a\xb')|,
                 database: "test_db"
               )

      assert group_offset_bad_esc =~
               ~S|invalid escape sequence, expected \\, \' or \n at pos 44|

      assert {:error, %{status: 400, body: sql_e_stmt_err}} =
               Local.query_sql(conn, ~S|E'a\nb' x|, database: "test_db")

      assert sql_e_stmt_err =~ "Expected: an SQL statement, found: E'a\nb' at Line: 1, Column: 1"

      assert {:error, %{status: 400, body: sql_dollar_stmt_err}} =
               Local.query_sql(conn, "$1$a$1$ x", database: "test_db")

      assert sql_dollar_stmt_err =~
               "Expected: an SQL statement, found: $1$a$1$ at Line: 1, Column: 1"

      assert {:error, %{status: 400, body: sql_split_dollar_err}} =
               Local.query_sql(conn, "SELECT b$$ x y; SELECT 1", database: "test_db")

      assert sql_split_dollar_err =~ "Expected: end of statement, found: y at Line: 1, Column: 14"

      assert {:error, %{status: 400, body: sql_split_e_err}} =
               Local.query_sql(conn, "SELECT 1e'a;b' x y", database: "test_db")

      assert sql_split_e_err =~
               "Expected: end of statement, found: E'a;b' at Line: 1, Column: 9"

      assert {:ok, [%{"a$b" => 10, "v" => 10}, %{"a$b" => 20, "v" => 20}]} =
               Local.query_sql(
                 conn,
                 "SELECT a$B.v AS a$B, a$b.v FROM m AS A$B ORDER BY a$b.v",
                 database: "test_db"
               )

      assert {:error, %{status: 400, body: where_alias_filter_err}} =
               Local.query_sql(
                 conn,
                 "SELECT v FROM m AS t WHERE v + 1",
                 database: "test_db"
               )

      assert where_alias_filter_err =~
               "Cannot create filter with non-boolean predicate 't.v + Int64(1)' returning Int64"

      assert {:error, %{status: 400, body: where_schema_filter_err}} =
               Local.query_sql(
                 conn,
                 "SELECT v FROM iox.m WHERE v",
                 database: "test_db"
               )

      assert where_schema_filter_err =~
               "Cannot create filter with non-boolean predicate 'iox.m.v' returning Int64"

      assert {:error, %{status: 400, body: having_alias_filter_err}} =
               Local.query_sql(
                 conn,
                 "SELECT sum(v) AS s FROM m AS t HAVING sum(v) + s",
                 database: "test_db"
               )

      assert having_alias_filter_err =~
               "Cannot create filter with non-boolean predicate 'sum(t.v) + sum(t.v)' returning Int64"

      assert {:error, %{status: 400, body: join_where_filter_err}} =
               Local.query_sql(
                 conn,
                 "SELECT m.v, b.w FROM m CROSS JOIN b WHERE w + 1",
                 database: "test_db"
               )

      assert join_where_filter_err =~ "Client.Local:"

      assert {:error, %{status: 400, body: join_having_filter_err}} =
               Local.query_sql(
                 conn,
                 "SELECT count(DISTINCT w) AS c FROM m CROSS JOIN b HAVING c + 1",
                 database: "test_db"
               )

      assert join_having_filter_err =~
               "Client.Local: a HAVING that is an expression of no boolean type"

      assert {:error, %{status: 400, body: distinct_having_alias_err}} =
               Local.query_sql(
                 conn,
                 "SELECT DISTINCT host FROM m AS t GROUP BY host, v HAVING count(*) > 0 ORDER BY v",
                 database: "test_db"
               )

      assert distinct_having_alias_err =~
               "For SELECT DISTINCT, ORDER BY expressions t.v must appear in select list"

      assert {:error, %{status: 400, body: distinct_having_schema_err}} =
               Local.query_sql(
                 conn,
                 "SELECT DISTINCT host FROM iox.m GROUP BY host, v HAVING count(*) > 0 ORDER BY v",
                 database: "test_db"
               )

      assert distinct_having_schema_err =~
               "For SELECT DISTINCT, ORDER BY expressions iox.m.v must appear in select list"

      assert {:error, %{status: 400, body: distinct_join_order_err}} =
               Local.query_sql(
                 conn,
                 "SELECT DISTINCT m.host FROM m CROSS JOIN b ORDER BY b.w",
                 database: "test_db"
               )

      assert distinct_join_order_err =~
               "Client.Local: SELECT DISTINCT over a CROSS JOIN with an ORDER BY column not in the select list"

      assert {:error, %{status: 405, body: distinct_on_having_err}} =
               Local.query_sql(
                 conn,
                 "SELECT DISTINCT ON (host) v FROM m HAVING count(*) > 0",
                 database: "test_db"
               )

      assert distinct_on_having_err =~
               "DISTINCT ON expressions with GROUP BY, aggregation or window functions are not supported "

      {:ok, v2} = Local.start(databases: ["b"], profile: :v2)
      on_exit(fn -> Local.stop(v2) end)

      assert {:error, %{status: 400, body: flux_empty_comma_err}} =
               Local.query_flux(v2, ~S[from(bucket: "b") |> range(start: 0) |> yield(,)])

      assert flux_empty_comma_err =~ "Client.Local: unsupported yield(): ,"

      assert {:error, %{status: 400, body: flux_leading_comma_err}} =
               Local.query_flux(v2, ~S[from(bucket: "b") |> range(start: 0) |> limit(, n: 1)])

      assert flux_leading_comma_err =~ "Client.Local: unsupported limit(): , n: 1"

      assert {:error, %{status: 400, body: flux_unbalanced_err}} =
               Local.query_flux(v2, ~S[from(bucket: "b") |> range(start: 0) |> count())])

      assert flux_unbalanced_err =~ "Client.Local: unsupported Flux expression: count())"

      assert {:error, %{status: 400, body: flux_early_close_err}} =
               Local.query_flux(v2, ~S[from(bucket: "b") |> range(start: 0) |> count() + sum()])

      assert flux_early_close_err =~
               "Client.Local: unsupported Flux expression: count() + sum()"

      assert {:ok, [%{"c" => "a", "a" => 10}]} =
               Local.query_sql(
                 conn,
                 "SELECT coalesce($from, 'x') AS c, $and a FROM m WHERE v = $having AND v = $limit + 1 AND host = $select AND host = $join AND host = $union FETCH $1 ROWS ONLY",
                 database: "test_db",
                 params: %{
                   "from" => "a",
                   "and" => 10,
                   "having" => 20,
                   "limit" => 19,
                   "select" => "a",
                   "join" => "a",
                   "union" => "a",
                   "1" => 5
                 }
               )

      assert SQLRewrite.into?("SELECT $from, $as INTO t2 FROM m")
      refute SQLRewrite.into?("SELECT $into FROM m")

      assert SQLRewrite.apply("SHOW COLUMNS FROM (m)") == "SHOW COLUMNS FROM (m)"

      assert {:error, %{status: 400, body: show_paren_err}} =
               Local.query_sql(conn, "SHOW COLUMNS FROM (m)", database: "test_db")

      assert show_paren_err =~ "Client.Local: unsupported SQL: show columns from (m)"

      assert {:error, %{status: 400, body: unicode_str_err}} =
               Local.query_sql(conn, "SELECT 1 U&'a' z", database: "test_db")

      assert unicode_str_err =~
               "Client.Local: unsupported column: 1 u&'a' z"

      assert {:error, %{status: 400, body: non_prefix_letter_err}} =
               Local.query_sql(conn, "SELECT 1 Q'a' z", database: "test_db")

      assert non_prefix_letter_err ==
               ~S[SQL error: ParserError("Expected: end of statement, found: 'a' at Line: 1, Column: 11")]

      assert {:error, %{status: 400, body: iql_into_param_err}} =
               Local.query_influxql(
                 conn,
                 "SELECT v FROM m WHERE host = $into AND v = $and",
                 database: "test_db"
               )

      assert iql_into_param_err =~ "a bind parameter in a condition"

      assert {:ok, [%{"from" => "a", "where" => 2, "limit" => 4}]} =
               Local.query_sql(
                 conn,
                 "SELECT $from AS \"from\", $where AS \"where\", $limit + 1 AS \"limit\"",
                 database: "test_db",
                 params: %{"from" => "a", "where" => 2, "limit" => 3}
               )

      assert {:error,
              %{
                status: 400,
                body:
                  "Error during planning: Cannot create filter with non-boolean predicate 'Int64(1)' returning Int64"
              }} =
               Local.query_sql(conn, "UPDATE m SET v = 1 WHERE 1L", database: "test_db")

      assert {:error,
              %{
                status: 400,
                body:
                  "Error during planning: Cannot create filter with non-boolean predicate 'Float64(0.5)' returning Float64"
              }} =
               Local.query_sql(conn, "UPDATE m SET v = 1 WHERE .5", database: "test_db")

      assert {:error,
              %{
                status: 400,
                body:
                  ~S[Error during planning: Cannot create filter with non-boolean predicate 'Utf8("hello")' returning Utf8]
              }} =
               Local.query_sql(conn, "UPDATE m SET v = 1 WHERE $$hello$$", database: "test_db")

      assert {:error,
              %{
                status: 400,
                body: "Error during planning: DML not supported: Insert Into"
              }} =
               Local.query_sql(
                 conn,
                 "INSERT INTO m (host, v) SELECT $$hello$$, 1L",
                 database: "test_db"
               )

      assert {:error,
              %{
                status: 400,
                body:
                  ~S[Error during planning: Projections require unique expression names but the expression "Utf8("hello")" at position 0 and "Utf8("hello")" at position 1 have the same name. Consider aliasing ("AS") one of them.]
              }} =
               Local.query_sql(
                 conn,
                 "INSERT INTO m (host, v) SELECT $$hello$$, E'hello'",
                 database: "test_db"
               )

      assert {:error,
              %{
                status: 500,
                body:
                  ~S[Schema error: No field named "fÉ". Valid fields are m.".a", m."99", m."a""b", m.host, m.time, m.v.]
              }} =
               Local.query_sql(conn, "UPDATE m SET v = FÉ", database: "test_db")

      assert {:ok, :written} =
               Local.write(
                 conn,
                 "a\\ b,host=a v=10 1000\na.b,host=a v=10 1000",
                 database: "test_db",
                 precision: :nanosecond
               )

      assert {:error,
              %{
                status: 500,
                body:
                  ~S[Schema error: No field named nosuch. Valid fields are iox."a b".host, iox."a b".time, iox."a b".v.]
              }} =
               Local.query_sql(conn, ~S[SELECT nosuch FROM iox."a b"], database: "test_db")

      assert {:error,
              %{
                status: 500,
                body:
                  ~S[Schema error: No field named nosuch. Valid fields are "a.b".host, "a.b".time, "a.b".v.]
              }} =
               Local.query_sql(conn, ~S[SELECT nosuch FROM "a.b"], database: "test_db")

      assert {:error, %{status: 400, body: show_num_err}} =
               Local.query_sql(conn, "SHOW COLUMNS FROM 1", database: "test_db")

      assert show_num_err =~ "Client.Local: unsupported SQL: show columns from 1"

      assert {:ok, [%{"v" => 20}]} =
               Local.query_sql(
                 conn,
                 ~S[SELECT v FROM m WHERE host LIKE 'a%' ESCAPE $$\$$ AND ] <>
                   ~S[host LIKE 'a%' ESCAPE E'\\' AND v = 20],
                 database: "test_db"
               )

      assert {:error,
              %{
                status: 500,
                body:
                  "Arrow error: Invalid argument error: Unable to represent 99999999999 days in a signed 32-bit integer"
              }} =
               Local.query_sql(
                 conn,
                 "SELECT INTERVAL 99999999999L days",
                 database: "test_db"
               )

      assert :ok = Local.check_sql("SHOW TABLES")
      assert :ok = Local.check_sql("SHOW COLUMNS FROM m")
      assert :ok = Local.check_sql("DESCRIBE m")

      assert {:error, %{status: 400, body: iql_limit_param_err}} =
               Local.query_influxql(
                 conn,
                 "SELECT v FROM m WHERE (v = $limit) AND (v = $where) AND v = $from / 2 AND v = $as / 2",
                 database: "test_db"
               )

      assert iql_limit_param_err =~ "a bind parameter in a condition"

      assert {:error, %{status: 400, body: iql_show_limit_param_err}} =
               Local.query_influxql(
                 conn,
                 "SHOW MEASUREMENTS WHERE v = $limit AND v = $from / 2 AND v = $as / 2",
                 database: "test_db"
               )

      assert iql_show_limit_param_err =~ "a bind parameter in a condition"

      assert {:ok, :written} =
               Local.write(
                 conn,
                 ~S(m,host=a fé=20i 1000),
                 database: "test_db",
                 precision: :nanosecond
               )

      assert {:ok, [%{"éa" => 21, "fé" => 20}]} =
               Local.query_sql(
                 conn,
                 "WITH c_é AS (SELECT t_é.fé + 1 AS éa, (t_é.fé) FROM m AS t_é " <>
                   "WHERE t_é.fé = $fé AND t_é.host LIKE $p_é) " <>
                   "SELECT c_é.éa, c_é.fé FROM c_é LIMIT $l_é OFFSET $o_é ROWS",
                 database: "test_db",
                 params: %{"fé" => 20, "p_é" => "a%", "l_é" => 5, "o_é" => 0}
               )

      assert SQLMask.hidden_from("SELECT $is DISTINCT FROM m") ==
               "SELECT $is DISTINCT FROM m"

      assert {:error,
              %{
                status: 400,
                body:
                  "Client.Local: unsupported column: $is distinct (it goes on at distinct, where an operator is expected)"
              }} =
               Local.query_sql(
                 conn,
                 "SELECT $is DISTINCT FROM m WHERE v = 20",
                 database: "test_db",
                 params: %{"is" => 20}
               )

      assert {:error, %{status: 400, body: iql_bind_item_err}} =
               Local.query_influxql(conn, "SELECT $1a FROM m", database: "test_db")

      assert iql_bind_item_err =~ "an expression of a form the double does not read"

      assert {:ok, []} =
               Local.query_influxql(
                 conn,
                 "SHOW MEASUREMENTS WHERE nosuch = 'a or b'",
                 database: "test_db"
               )

      assert {:ok, :written} =
               Local.write(
                 conn,
                 "m,host=a offset=10i,limit=20i 1000",
                 database: "test_db",
                 precision: :nanosecond
               )

      assert {:ok, [%{"offset" => 10}]} =
               Local.query_sql(
                 conn,
                 "SELECT offset FROM m WHERE offset + 1 > 10 AND limit - 1 > 10 AND offset * 2 = 20 ORDER BY offset + 1",
                 database: "test_db"
               )

      assert {:ok, [%{"c" => 1, "offset" => 10}, %{"c" => 2}]} =
               Local.query_sql(
                 conn,
                 "SELECT offset, count(*) AS c FROM m GROUP BY offset HAVING count(*) > 0 ORDER BY offset",
                 database: "test_db"
               )

      for bad_limit_sql <- [
            "SELECT v FROM m WHERE v > 0 LIMIT foo",
            "SELECT v FROM m ORDER BY v LIMIT foo",
            "SELECT count(*) FROM m GROUP BY host LIMIT foo",
            "SELECT count(*) FROM m GROUP BY host HAVING count(*) > 0 LIMIT foo"
          ] do
        assert {:error, %{status: 500, body: "Schema error: No field named foo."}} =
                 Local.query_sql(conn, bad_limit_sql, database: "test_db")
      end

      for del_sql <- [
            ~s|DELETE FROM m "where" WHERE v = 10|,
            ~s|DELETE FROM m "join" WHERE v = 10|,
            ~s|DELETE FROM m AS "SELECT" WHERE v = 10|,
            ~s|DELETE FROM m AS "M" WHERE v = 10|
          ] do
        assert {:error, %{status: 400, body: "Error during planning: DML not supported: Delete"}} =
                 Local.execute_sql(conn, del_sql, database: "test_db")
      end

      assert {:error,
              %{status: 400, body: "Error during planning: DML not supported: Insert Into"}} =
               Local.execute_sql(
                 conn,
                 ~s|INSERT INTO m (host, v) SELECT 'a' AS 'h', 1 "v"|,
                 database: "test_db"
               )

      assert {:error, %{status: 400, body: ins_as_eof_err}} =
               Local.execute_sql(conn, "INSERT INTO m (v) SELECT 1 AS", database: "test_db")

      assert ins_as_eof_err =~ "Expected: an identifier after AS, found: EOF"

      assert {:ok, cols_spaced} =
               Local.query_sql(conn, "SHOW COLUMNS FROM iox . m", database: "test_db")

      assert {:ok, desc_spaced} =
               Local.query_sql(conn, "DESCRIBE iox . m", database: "test_db")

      assert Enum.map(cols_spaced, & &1["column_name"]) ==
               Enum.map(desc_spaced, & &1["column_name"])

      assert {:ok, _rows} =
               Local.query_sql(
                 conn,
                 "SELECT v FROM m WHERE time < now () + INTERVAL '1 day'",
                 database: "test_db"
               )

      assert {:error, %{status: 400, body: hash_stmt_err}} =
               Local.execute_sql(conn, "#é", database: "test_db")

      assert hash_stmt_err =~ "Expected: an SQL statement, found: #é at Line: 1, Column: 1"

      assert {:ok,
              [
                %{
                  "v" => 20,
                  "a" => 1,
                  "p" => 5,
                  "unsigned" => 20,
                  "precision" => 20.0,
                  "varying" => "a",
                  "array" => 20
                }
              ]} =
               Local.query_sql(
                 conn,
                 ~s|SELECT"v"AS"v",1"a",$p"p",v::int "unsigned",v::double "precision",host::char "varying",v::int "array"FROM"m"WHERE"v"=20|,
                 database: "test_db",
                 params: %{"p" => 5}
               )

      assert {:ok, [%{"cd" => 2, "sd" => 30}]} =
               Local.query_sql(
                 conn,
                 "SELECT COUNT(DISTINCT(v)) AS cd, SUM(DISTINCT(v)) AS sd FROM m",
                 database: "test_db"
               )

      assert {:ok, [%{"v" => 10}, %{"v" => 20}, %{}]} =
               Local.query_sql(conn, "SELECT DISTINCT(v) FROM m ORDER BY v", database: "test_db")

      for bad_rel_sql <- [
            "SELECT sum(v) + other.v FROM m",
            "SELECT other.v, count(*) FROM m GROUP BY host",
            "SELECT other.v + 1, count(*) FROM m GROUP BY host",
            "SELECT DISTINCT v FROM m ORDER BY other.v + 1"
          ] do
        assert {:error, %{status: 500, body: rel_err}} =
                 Local.query_sql(conn, bad_rel_sql, database: "test_db")

        assert rel_err =~ "Schema error: No field named other.v."
      end

      assert {:ok, :written} =
               Local.write(
                 conn,
                 "m,host=a group=1i,order=2i,having=3i 1000",
                 database: "test_db",
                 precision: :nanosecond
               )

      assert {:ok, [%{"group" => 1, "order" => 2, "having" => 3}]} =
               Local.query_sql(
                 conn,
                 "SELECT t.group, t.order, t.having FROM m AS t " <>
                   "WHERE group = 1 AND order = 2 AND having = 3 AND having + 1 = 4 " <>
                   "ORDER BY group, order, having",
                 database: "test_db"
               )

      assert {:ok, [%{"group" => 1, "order" => 2, "having" => 3, "c" => 1}]} =
               Local.query_sql(
                 conn,
                 "SELECT t.group, t.order, t.having, count(*) AS c FROM m AS t " <>
                   "WHERE group = 1 AND order = 2 AND having = 3 " <>
                   "GROUP BY group, order, having " <>
                   "HAVING count(*) > 0 AND group = 1 AND order = 2 AND having = 3 " <>
                   "ORDER BY group, order, having",
                 database: "test_db"
               )

      assert {:error, %{status: 500, body: ord_qual_err}} =
               Local.query_sql(
                 conn,
                 "SELECT v AS x FROM m AS t ORDER BY offset, having, group, order, t.x",
                 database: "test_db"
               )

      assert ord_qual_err =~ "Schema error: No field named t.x."

      assert {:ok, :written} =
               Local.write(
                 conn,
                 "sub_ns v=1i 1000\nsub_ns v=2i 1001\nsub_ns v=3i 1100",
                 database: "test_db",
                 precision: :nanosecond
               )

      assert {:ok, [%{"v" => 3}, %{"v" => 2}, %{"v" => 1}]} =
               Local.query_sql(
                 conn,
                 "SELECT DISTINCT time, v FROM sub_ns ORDER BY time DESC",
                 database: "test_db"
               )

      assert {:ok, [%{"mv" => 3}, %{"mv" => 2}, %{"mv" => 1}]} =
               Local.query_sql(
                 conn,
                 "SELECT time, min(v) AS mv FROM sub_ns GROUP BY time ORDER BY time DESC",
                 database: "test_db"
               )

      assert {:ok, [%{"mv" => 3}, %{"mv" => 2}, %{"mv" => 1}]} =
               Local.query_sql(
                 conn,
                 "SELECT time AS t, min(v) AS mv FROM sub_ns GROUP BY time ORDER BY t DESC",
                 database: "test_db"
               )

      assert {:ok, [_row1, _row2, _row3]} =
               Local.query_sql(
                 conn,
                 "SELECT DISTINCT time FROM sub_ns GROUP BY time HAVING count(*) > 0",
                 database: "test_db"
               )

      assert {:ok, [%{"c1" => 3, "c2" => 3}]} =
               Local.query_sql(
                 conn,
                 "SELECT COUNT(DISTINCT time) AS c1, COUNT(DISTINCT(time)) AS c2 FROM sub_ns",
                 database: "test_db"
               )

      assert {:ok, [%{"a" => 20, "b" => 20}, %{"a" => 10, "b" => 10}]} =
               Local.query_influxql(
                 conn,
                 ~S[SELECT (v)AS a, "v"AS b FROM m],
                 database: "test_db"
               )

      assert {:ok, [%{"c" => 2, "d" => 2}]} =
               Local.query_influxql(
                 conn,
                 "SELECT count(v)AS c, count(distinct(v))AS d FROM m",
                 database: "test_db"
               )

      assert {:error,
              %{
                status: 400,
                body:
                  "rewriting statement\ncaused by\ngather information about select statement\n" <>
                    "caused by\nError during planning: field must contain at least one variable"
              }} =
               Local.query_influxql(
                 conn,
                 "SELECT 'a'AS x FROM m",
                 database: "test_db"
               )

      assert {:error, %{status: 400, body: glued_alias_dot_err}} =
               Local.query_influxql(
                 conn,
                 "SELECT (v)AS m. FROM m",
                 database: "test_db"
               )

      assert glued_alias_dot_err =~ "invalid InfluxQL statement at pos 0. Parsing Error: Nom"

      assert {:ok, [%{"vf" => 20.0, "vi" => 21}, %{"vf" => 10.0, "vi" => 11}]} =
               Local.query_influxql(
                 conn,
                 "SELECT v::FLOAT AS vf, v::INTEGER + 1 AS vi FROM m",
                 database: "test_db"
               )

      assert {:ok, [%{"ct" => 2, "cd" => 2, "cv" => 2}]} =
               Local.query_influxql(
                 conn,
                 "SELECT count(TIME) AS ct, count(distinct(TIME)) AS cd, count(v) AS cv FROM m",
                 database: "test_db"
               )

      assert {:error, %{status: 400, body: mean_time_err}} =
               Local.query_influxql(
                 conn,
                 "SELECT mean(TIME), count(v) FROM m",
                 database: "test_db"
               )

      assert mean_time_err =~ "Avg does not support inputs of type Timestamp(ns)."

      assert {:error, %{status: 400, body: expr_mean_time_err}} =
               Local.query_influxql(
                 conn,
                 "SELECT mean(TIME) + 1, count(v) FROM m",
                 database: "test_db"
               )

      assert expr_mean_time_err =~ "Avg does not support inputs of type Timestamp(ns)."

      assert {:ok,
              [
                %{"time" => t1, "time_1" => t1, "v" => 20},
                %{"time" => t2, "time_1" => t2, "v" => 10}
              ]} =
               Local.query_influxql(
                 conn,
                 "SELECT (TIME), v FROM m",
                 database: "test_db"
               )

      assert {:error, %{status: 400, body: time_paren_err}} =
               Local.query_influxql(
                 conn,
                 "SELECT v FROM m WHERE (TIME) > 0",
                 database: "test_db"
               )

      assert time_paren_err =~
               "Cannot infer common argument type for comparison operation Timestamp(ns) > Int64"

      assert {:error, %{status: 400, body: time_arith_err}} =
               Local.query_influxql(
                 conn,
                 "SELECT v FROM m WHERE TIME * 2 > 1",
                 database: "test_db"
               )

      assert time_arith_err =~
               "Cannot coerce arithmetic expression Timestamp(ns) * Int64 to valid types"

      assert {:ok,
              [
                %{"host" => "a", "count" => 1},
                %{"host" => "b", "count" => 1}
              ]} =
               Local.query_influxql(
                 conn,
                 "SELECT count(v) FROM m WHERE(v > 0) GROUP BY host",
                 database: "test_db"
               )

      assert {:error, %{status: 400, body: where_paren_cond_err}} =
               Local.query_influxql(
                 conn,
                 "SELECT v FROM m WHERE(time > now-() - 1d) ORDER BY host",
                 database: "test_db"
               )

      assert where_paren_cond_err =~ ~S[Parsing Failure: Nom("() - 1d) ORDER BY host", Char)]

      assert {:error, %{status: 400, body: dup_time_err}} =
               Local.query_influxql(
                 conn,
                 "SELECT TIME AS host_1, v AS host FROM m GROUP BY host",
                 database: "test_db"
               )

      assert dup_time_err =~ ~S[the expression "m.time AS host_1" at position 0]

      assert {:ok,
              [
                %{"x" => "a", "y" => "b", "z" => 10},
                %{"x" => "a", "y" => "b", "z" => 20},
                %{"x" => "a", "y" => "b"}
              ]} =
               Local.query_sql(
                 conn,
                 ~S[SELECT'a'AS"x", 'b'"y", "v"AS"z"FROM"m"WHERE"host"LIKE'%'ESCAPE'\' ORDER BY z ASC],
                 database: "test_db"
               )

      assert {:ok,
              [
                %{"b" => ~U[1970-01-01 00:00:00.000000Z], "c" => 1},
                %{"b" => ~U[2024-01-01 00:00:00.000000Z], "c" => 2}
              ]} =
               Local.query_sql(
                 conn,
                 "SELECT DATE_BIN(INTERVAL'1 hour', time) AS b, COUNT(*) AS c FROM m GROUP BY DATE_BIN(INTERVAL'1 hour', time) ORDER BY b ASC",
                 database: "test_db"
               )

      assert {:error, %{status: 400, body: leading_semi_err}} =
               Local.query_sql(conn, "; /* c */ foo", database: "test_db")

      assert leading_semi_err =~
               ~S[ParserError("Expected: an SQL statement, found: foo at Line: 1, Column: 11")]

      assert {:error, %{status: 400, body: bare_comment_err}} =
               Local.execute_sql(conn, "; /* c */ TRUNCATE /* c2 */ ; -- trailing",
                 database: "test_db"
               )

      assert bare_comment_err =~
               ~S[ParserError("Expected: identifier, found: ; at Line: 1, Column: 29")]

      assert {:error, %{status: 400, body: ddl_semi_err}} =
               Local.execute_sql(conn, "; CREATE TRIGGER t", database: "test_db")

      assert ddl_semi_err =~
               ~S[ParserError("Expected: one of FOR or BEFORE or AFTER or INSTEAD, found: EOF")]

      assert {:error, %{status: 400, body: grant_semi_err}} =
               Local.execute_sql(conn, "; GRANT x", database: "test_db")

      assert grant_semi_err =~
               ~S[ParserError("Expected: a privilege keyword, found: x at Line: 1, Column: 9")]

      assert {:error, %{status: 400, body: dml_comment_semi_err}} =
               Local.execute_sql(conn, "/* c */ ; DELETE FROM m WHERE v = 1", database: "test_db")

      assert dml_comment_semi_err == "Error during planning: DML not supported: Delete"

      assert {:error, %{status: 400, body: show_fill_call_err}} =
               Local.query_influxql(
                 conn,
                 "SHOW MEASUREMENTS WHERE fill(1) = 1",
                 database: "test_db"
               )

      assert show_fill_call_err =~
               "invalid expression, the only valid function calls are 'now' with no arguments, date_part(<literal>, time), or scalar math functions at pos 24"

      assert {:ok, []} =
               Local.query_influxql(
                 conn,
                 "SHOW MEASUREMENTS WHERE fill = 'a'",
                 database: "test_db"
               )

      assert {:ok,
              [
                %{"host" => "a", "count" => 1},
                %{"host" => "b", "count" => 1}
              ]} =
               Local.query_influxql(
                 conn,
                 "SELECT count(v) FROM into.m WHERE v > 0 GROUP BY host",
                 database: "test_db"
               )

      assert {:error, %{status: 500, body: "Schema error: No field named group."}} =
               Local.query_sql(conn, "SELECT group", database: "test_db")

      assert {:error, %{status: 500, body: "Schema error: No field named limit."}} =
               Local.query_sql(conn, "SELECT 1 + limit", database: "test_db")

      assert {:error,
              %{
                status: 400,
                body: "Error during planning: SELECT * with no tables specified is not valid"
              }} =
               Local.query_sql(conn, "SELECT * WHERE(false)", database: "test_db")

      assert {:ok, []} =
               Local.query_sql(conn, "SELECT 1 WHERE(false)", database: "test_db")

      assert {:ok,
              [
                %{"a" => "a", "c" => 1},
                %{"a" => "b", "c" => 1}
              ]} =
               Local.query_sql(
                 conn,
                 "SELECT(host)AS a,count(v)AS c FROM(m)WHERE(v > 0)AND(host != 'z')GROUP BY(host)HAVING(count(v) > 0)ORDER BY(a)",
                 database: "test_db"
               )

      assert {:ok, [_first | _rest]} =
               Local.query_sql(conn, ~S[SHOW COLUMNS FROM"m"], database: "test_db")

      assert {:ok, [_first | _rest]} =
               Local.query_sql(conn, ~S[DESCRIBE"m"], database: "test_db")

      assert {:ok, [%{"host" => "a", "c" => 2}, %{"host" => "b", "c" => 1}]} =
               Local.query_sql(
                 conn,
                 "SELECT (host), count(*) AS c FROM m GROUP BY (host) ORDER BY (host)",
                 database: "test_db"
               )

      assert {:ok, [%{"host" => "a"}, %{"host" => "b"}]} =
               Local.query_sql(
                 conn,
                 "SELECT DISTINCT (host) FROM m GROUP BY (host) HAVING count(*) > 0 ORDER BY (host)",
                 database: "test_db"
               )

      assert {:ok, [%{"host" => "a", "v" => 20}, %{"host" => "b", "v" => 10}]} =
               Local.query_sql(
                 conn,
                 "SELECT DISTINCT ON ((host)) (host), v FROM m WHERE v IS NOT NULL ORDER BY (host), time",
                 database: "test_db"
               )

      assert {:ok, [%{"having" => 3}]} =
               Local.query_sql(
                 conn,
                 "SELECT having FROM m WHERE (having ) = 3 AND having - 1 = 2 AND " <>
                   "CASE WHEN having = 3 THEN true ELSE false END",
                 database: "test_db"
               )

      assert {:error, %{status: 400, body: fill_cr_in_where_err}} =
               Local.query_influxql(
                 conn,
                 "SELECT v FROM m WHERE fill > 0 AND fill\r(1) > 2",
                 database: "test_db"
               )

      assert fill_cr_in_where_err =~
               "unsupported InfluxQL (a carriage return after fill, tz or a fill() option)"

      assert {:ok, [%{"having" => 3}]} =
               Local.query_sql(
                 conn,
                 "SELECT having FROM m WHERE CASE WHEN having = 3 THEN having ELSE 0 END = 3",
                 database: "test_db"
               )

      assert {:ok, [%{"v" => 20}, %{"v" => 10}]} =
               Local.query_sql(
                 conn,
                 "SELECT v FROM m WHERE (time) > '2020-01-01T00:00:00Z' AND " <>
                   "'2025-01-01T00:00:00Z' > (time) AND (time) IS NOT NULL AND " <>
                   "(time) BETWEEN '2020-01-01T00:00:00Z' AND '2025-01-01T00:00:00Z' " <>
                   "ORDER BY time",
                 database: "test_db"
               )

      assert {:ok,
              [
                %{"b" => ~U[1970-01-01 00:00:00.000000Z], "c" => 1},
                %{"b" => ~U[2024-01-01 00:00:00.000000Z], "c" => 2}
              ]} =
               Local.query_sql(
                 conn,
                 "SELECT (DATE_BIN(INTERVAL '1 hour', (time))) AS b, COUNT(*) AS c " <>
                   "FROM m GROUP BY (DATE_BIN(INTERVAL '1 hour', (time))) ORDER BY b ASC",
                 database: "test_db"
               )

      assert {:error,
              %{
                status: 400,
                body: "Error during planning: Delete-returning clause not yet supported"
              }} =
               Local.execute_sql(conn, ~S[DELETE FROM m AS 'a' RETURNING v "a"],
                 database: "test_db"
               )

      assert {:error, %{status: 400, body: "Error during planning: Using clause not supported"}} =
               Local.execute_sql(conn, ~S[DELETE FROM m USING m "a"], database: "test_db")

      assert {:error, %{status: 400, body: "Error during planning: DML not supported: Update"}} =
               Local.execute_sql(conn, "UPDATE m AS 'a' SET v = 1", database: "test_db")

      assert {:ok, [%{"v" => 20}, %{"v" => 10}]} =
               Local.query_sql(
                 conn,
                 "SELECT v FROM m WHERE (time) > ('2020-01-01T00:00:00Z') AND " <>
                   "('2025-01-01T00:00:00Z') > (time) AND " <>
                   "(time) BETWEEN ('2020-01-01T00:00:00Z') AND ('2025-01-01T00:00:00Z') AND " <>
                   "(time) IN (('2024-01-01T00:00:00Z'), ('2024-01-01T00:00:01Z')) " <>
                   "ORDER BY time",
                 database: "test_db"
               )

      assert {:error, %{status: 400, body: like_not_in_err}} =
               Local.query_sql(
                 conn,
                 "SELECT 'ab' LIKE 'a' NOT IN ('b') AS r",
                 database: "test_db"
               )

      assert like_not_in_err =~
               "the pattern of a LIKE goes on with NOT IN, which the engine reads into the pattern"

      assert {:error, %{status: 400, body: fill_then_tz_cr_err}} =
               Local.query_influxql(
                 conn,
                 "SELECT v FROM m WHERE tz\r('UTC') = 1",
                 database: "test_db"
               )

      assert fill_then_tz_cr_err =~
               "unsupported InfluxQL (a carriage return after fill, tz or a fill() option)"

      assert {:error, %{status: 400, body: tz_before_group_err}} =
               Local.query_influxql(
                 conn,
                 "SELECT count(v) FROM m WHERE v = 1 tz('UTC') GROUP BY host",
                 database: "test_db"
               )

      assert tz_before_group_err =~ "invalid InfluxQL statement at pos 45"

      assert {:error, %{status: 400, body: fill_then_bad_fill_err}} =
               Local.query_influxql(
                 conn,
                 "SELECT count(v) FROM m WHERE v = 1 AND fill(1) = 1 fill(bad)",
                 database: "test_db"
               )

      assert fill_then_bad_fill_err =~ "only valid function calls"

      assert {:error, %{status: 400, body: tz_swallowed_limit_err}} =
               Local.query_influxql(
                 conn,
                 "SELECT v FROM m WHERE v = 1 AND tz(1) = 1 LIMIT x",
                 database: "test_db"
               )

      assert tz_swallowed_limit_err =~ "only valid function calls"

      assert {:error, %{status: 400, body: group_tz_leftover_err}} =
               Local.query_influxql(
                 conn,
                 "SELECT count(v) FROM m GROUP BY host tz('UTC') foo",
                 database: "test_db"
               )

      assert group_tz_leftover_err =~ "Nom(\"foo\", Tag)"

      assert {:error, %{status: 400, body: tz_zone_leftover_err}} =
               Local.query_influxql(
                 conn,
                 "SELECT v FROM m tz('Nowhere') foo",
                 database: "test_db"
               )

      assert tz_zone_leftover_err =~
               "unsupported InfluxQL (a tz() zone other than UTC with a clause behind it)"

      assert {:ok, [%{"v" => 20}]} =
               Local.query_sql(
                 conn,
                 "SELECT v FROM m WHERE CASE WHEN v > 15 AND host = 'a' THEN true ELSE false END",
                 database: "test_db"
               )

      assert {:ok, [%{"v" => 10}]} =
               Local.query_sql(
                 conn,
                 "SELECT v FROM m WHERE CASE WHEN v = 10 OR v = 99 THEN 1 ELSE 0 END = 1 AND host = 'b'",
                 database: "test_db"
               )

      assert {:ok,
              [
                %{
                  "c" => 2,
                  "k" => 1,
                  "lv" => 20,
                  "sf" => 20,
                  "total" => 20
                },
                %{
                  "c" => 1,
                  "k" => 1,
                  "lv" => 10,
                  "sf" => 10,
                  "total" => 10
                }
              ]} =
               Local.query_sql(
                 conn,
                 "SELECT (COUNT(*)) AS c, (SUM(v)) AS total, (1) AS k, " <>
                   "(LAST_VALUE((v) ORDER BY (time))) AS lv, " <>
                   "(SELECTOR_FIRST((v), (time))['value']) AS sf " <>
                   "FROM m GROUP BY (host) ORDER BY (SUM(v)) DESC",
                 database: "test_db"
               )

      assert {:error, %{status: 400, body: ungrouped_paren_agg_err}} =
               Local.query_sql(
                 conn,
                 "SELECT (count(*)), host FROM m",
                 database: "test_db"
               )

      assert ungrouped_paren_agg_err =~
               "currently only \"count(Int64(1))\" appears in the SELECT clause"

      assert {:ok, [%{"val" => 20}]} =
               Local.query_sql(
                 conn,
                 "SELECT a.v AS 'val' FROM m AS 'a' WHERE a.host = 'a' AND a.v IS NOT NULL",
                 database: "test_db"
               )

      assert {:error,
              %{status: 400, body: "Error during planning: Inserts with an alias not supported"}} =
               Local.execute_sql(
                 conn,
                 "INSERT INTO m VALUES (1) AS 'a'",
                 database: "test_db"
               )

      assert {:error,
              %{
                status: 400,
                body: "Error during planning: Insert-returning clause not supported"
              }} =
               Local.execute_sql(
                 conn,
                 "INSERT INTO m VALUES (1) AS 'a' RETURNING *",
                 database: "test_db"
               )

      assert {:error, %{status: 400, body: show_where_plus_limit_err}} =
               Local.query_influxql(
                 conn,
                 "SHOW MEASUREMENTS WHERE v = 1 + limit",
                 database: "test_db"
               )

      assert show_where_plus_limit_err =~ "Parsing Failure: Nom(\"limit\", Char)"

      {:ok, ent_conn} = Local.start(profile: :v3_enterprise, databases: ["test_db"])

      on_exit(fn -> Local.stop(ent_conn) end)

      assert {:ok, :written} =
               Local.write(
                 ent_conn,
                 "m,host=a v=1i 1704067200000000000\nm,host=b v=2i 1704067201000000000",
                 database: "test_db"
               )

      assert {:ok, %{"rows_affected" => 1}} =
               Local.execute_sql(
                 ent_conn,
                 "DELETE FROM m AS 'a' WHERE a.host = 'a'",
                 database: "test_db"
               )

      assert {:ok, [%{"v" => 20}]} =
               Local.query_sql(
                 conn,
                 "SELECT a.v FROM \"m\"'a' WHERE a.host = 'a' AND a.v IS NOT NULL",
                 database: "test_db"
               )

      assert {:ok, [%{"c" => 9}]} =
               Local.query_sql(
                 conn,
                 "SELECT count(*) AS c FROM (m)'a',\"m\"'b'",
                 database: "test_db"
               )

      assert {:error,
              %{status: 400, body: "Error during planning: DDL not supported: CreateMemoryTable"}} =
               Local.query_sql(
                 conn,
                 "SELECT(v)INTO\"t\"FROM m",
                 database: "test_db"
               )

      assert {:ok, [%{"b" => %DateTime{}, "cd" => 1}, %{"b" => %DateTime{}, "cd" => 2}]} =
               Local.query_sql(
                 conn,
                 "SELECT DATE_BIN((INTERVAL '1 hour'), (time)) AS b, " <>
                   "COUNT(DISTINCT (host)) AS cd " <>
                   "FROM m GROUP BY DATE_BIN((INTERVAL '1 hour'), (time))",
                 database: "test_db"
               )

      assert {:error, %{status: 400, body: group_by_dot_err}} =
               Local.query_influxql(
                 conn,
                 "SELECT v FROM m WHERE v = 1 GROUP BY.x",
                 database: "test_db"
               )

      assert group_by_dot_err =~ "invalid GROUP BY clause, expected BY at pos 34"

      assert {:error, %{status: 400, body: group_by_order_dot_err}} =
               Local.query_influxql(
                 conn,
                 "SELECT count(v) FROM m GROUP BY host ORDER.x",
                 database: "test_db"
               )

      assert group_by_order_dot_err =~ "Parsing Error: Nom(\"ORDER.x\", Tag)"

      assert {:ok, [%{"iox::measurement" => "m", "v" => 20}]} =
               Local.query_influxql(
                 conn,
                 "SELECT v FROM m WHERE +time = '2024-01-01T00:00:00Z' AND host = 'a'",
                 database: "test_db"
               )

      assert [
               {:ident, "f"},
               {:raw, "("},
               {:number, "1"},
               {:raw, ","},
               {:number, "2"},
               {:raw, ")"}
             ] =
               InfluxQLSql.drop_unary_plus(
                 [
                   {:ident, "f"},
                   {:raw, "("},
                   {:number, "1"},
                   {:raw, ","},
                   {:raw, "+"},
                   {:number, "2"},
                   {:raw, ")"}
                 ],
                 []
               )

      assert {:error, %{status: 400, body: atan2_neg_str_err}} =
               Local.query_influxql(
                 conn,
                 "SELECT v FROM m WHERE atan2(1, -'x') > 0",
                 database: "test_db"
               )

      assert atan2_neg_str_err =~
               "unexpected unary expression: expected literal integer, float, duration, field, function or parenthesis at pos 35"

      assert {:error, %{status: 400, body: atan2_neg_time_err}} =
               Local.query_influxql(
                 conn,
                 "SELECT v FROM m WHERE atan2(1, -time) > 0",
                 database: "test_db"
               )

      assert atan2_neg_time_err =~
               "Error during planning: Cannot coerce arithmetic expression Int64 * Timestamp(ns) to valid types"

      assert {:ok, :written} =
               Local.write(
                 conn,
                 "u_ord,host=a u=5u,i=10i,s=\"alpha\",b=true 1000\n" <>
                   "u_ord,host=b u=1u,i=20i,s=\"beta\",b=false 2000",
                 database: "test_db",
                 precision: :nanosecond
               )

      assert {:error, %{status: 400, body: order_neg_u_alias_err}} =
               Local.query_sql(
                 conn,
                 "SELECT u AS j FROM u_ord ORDER BY -j",
                 database: "test_db"
               )

      assert order_neg_u_alias_err =~
               "Error during planning: Negation only supports numeric, interval and timestamp types"

      assert {:ok, [%{"j" => 5, "i" => 10}, %{"j" => 1, "i" => 20}]} =
               Local.query_sql(
                 conn,
                 "SELECT u AS j, i FROM u_ord ORDER BY CASE WHEN j / 2 > 2.2 THEN 1 ELSE 2 END",
                 database: "test_db"
               )

      assert {:error, %{status: 400, body: order_shadow_u_err}} =
               Local.query_sql(
                 conn,
                 "SELECT s AS u FROM u_ord ORDER BY u + 1",
                 database: "test_db"
               )

      assert order_shadow_u_err =~
               "Cannot coerce arithmetic expression Utf8 + Int64 to valid types"

      assert {:ok, [%{"u" => 20}, %{"u" => 10}]} =
               Local.query_sql(
                 conn,
                 "SELECT i AS u FROM u_ord ORDER BY -u",
                 database: "test_db"
               )

      assert {:ok, [%{"j" => 20}, %{"j" => 10}]} =
               Local.query_sql(
                 conn,
                 "SELECT i AS j FROM u_ord ORDER BY CASE WHEN b THEN j ELSE 15.5 END DESC",
                 database: "test_db"
               )

      assert {:error, %{status: 400, body: u_fold_gap_err}} =
               Local.query_sql(
                 conn,
                 "SELECT u FROM u_ord WHERE NOT (u IN (1) AND (u IN (2)) = true)",
                 database: "test_db"
               )

      assert u_fold_gap_err =~
               "two IN lists (or an IN and a NOT IN list) of one operand under a NOT or inside an expression"

      assert {:ok, [%{"i" => 10}, %{"i" => 20}]} =
               Local.query_sql(
                 conn,
                 "WITH 'cte' AS (SELECT i FROM u_ord) SELECT i FROM cte ORDER BY i",
                 database: "test_db"
               )

      assert :ok =
               Local.check_sql("SELECT * FROM u_ord AS a ('u', 'i')")

      assert {:error, %{status: 400, body: into_spaced_dot_err}} =
               Local.query_sql(
                 conn,
                 "SELECT i INTO iox . target_tbl FROM (iox . u_ord)",
                 database: "test_db"
               )

      assert into_spaced_dot_err =~ "Error during planning: DDL not supported: CreateMemoryTable"

      assert {:error, %{status: 400, body: update_alias_set_eof_err}} =
               Local.check_sql("UPDATE u_ord AS a SET")

      assert update_alias_set_eof_err =~ "Expected: identifier, found: EOF"

      assert {:error, %{status: 400, body: update_implicit_alias_set_eof_err}} =
               Local.check_sql("UPDATE u_ord a SET")

      assert update_implicit_alias_set_eof_err =~ "Expected: identifier, found: EOF"

      assert {:error, %{status: 400, body: delete_alias_where_eof_err}} =
               Local.check_sql("DELETE FROM u_ord AS a WHERE")

      assert delete_alias_where_eof_err =~ "Expected: an expression, found: EOF"

      assert {:error, %{status: 400, body: delete_implicit_alias_where_eof_err}} =
               Local.check_sql("DELETE FROM u_ord a WHERE")

      assert delete_implicit_alias_where_eof_err =~ "Expected: an expression, found: EOF"

      assert {:error, %{status: 400, body: update_as_eof_err}} =
               Local.check_sql("UPDATE u_ord AS")

      assert update_as_eof_err =~ "Expected: an identifier after AS, found: EOF"

      assert {:error, %{status: 400, body: delete_as_eof_err}} =
               Local.check_sql("DELETE FROM u_ord AS")

      assert delete_as_eof_err =~ "Expected: an identifier after AS, found: EOF"

      assert {:error, %{status: 400, body: insert_with_str_err}} =
               Local.query_sql(
                 conn,
                 "INSERT INTO u_ord WITH 'cte' X",
                 database: "test_db"
               )

      assert insert_with_str_err =~ "Expected: AS, found: X"

      assert {:error, %{status: 400, body: show_where_call_args_err}} =
               Local.query_influxql(
                 conn,
                 "SHOW MEASUREMENTS WHERE abs(1 2) = 1",
                 database: "test_db"
               )

      assert show_where_call_args_err =~
               ~S[invalid InfluxQL statement at pos 0. Parsing Failure: Nom("2) = 1", Char)]

      assert {:error, %{status: 400, body: show_where_tz_err}} =
               Local.query_influxql(
                 conn,
                 "SHOW MEASUREMENTS WHERE host = 'a' tz('UTC')",
                 database: "test_db"
               )

      assert show_where_tz_err =~
               ~S[invalid InfluxQL statement at pos 35. Parsing Error: Nom("tz('UTC')", Tag)]

      assert {:error, %{status: 400, body: regex_alias_leftover_err}} =
               Local.query_influxql(
                 conn,
                 "SELECT /u/ AS a x FROM u_ord",
                 database: "test_db"
               )

      assert regex_alias_leftover_err =~ "invalid InfluxQL statement at pos 0"

      assert {:error, %{status: 400, body: regex_reserved_alias_leftover_err}} =
               Local.query_influxql(
                 conn,
                 "SELECT /u/ AS limit x FROM u_ord",
                 database: "test_db"
               )

      assert regex_reserved_alias_leftover_err =~
               "invalid field alias, expected identifier at pos 13"

      assert {:error, %{status: 400, body: where_limit_fill_cr_err}} =
               Local.query_influxql(
                 conn,
                 "SELECT i FROM u_ord WHERE i > 1 AND fill\r(1) > 2",
                 database: "test_db"
               )

      assert where_limit_fill_cr_err =~
               "unsupported InfluxQL (a carriage return after fill, tz or a fill() option)"

      assert {:error, %{status: 400, body: where_not_and_dot_err}} =
               Local.query_influxql(
                 conn,
                 "SELECT i FROM u_ord WHERE not AND.x = 1",
                 database: "test_db"
               )

      assert where_not_and_dot_err =~
               ~S[invalid InfluxQL statement at pos 30. Parsing Error: Nom("AND.x = 1", Tag)]
    end
  end
end
