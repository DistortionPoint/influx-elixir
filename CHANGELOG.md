# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.1.88] - 2026-12-28

### Fixed
- **`Client.Local.InfluxQLShowCondition` (`@cond_end`, `condition_end/2`, and `condition/4`) omitted `InfluxQLCheck.check_where_call/4` on `SHOW ... WHERE` clauses (`SHOW MEASUREMENTS WHERE fill(1) = 1`, `SHOW MEASUREMENTS WHERE abs(1 2) = 1`, `SHOW TAG VALUES FROM m WITH KEY = host WHERE usage(nosuch > = 1)`) and did not terminate `SHOW ... WHERE` conditions before a clause-position `tz(...)` (`SHOW MEASUREMENTS WHERE host = 'a' tz('UTC')`), `Client.Local.InfluxQLArgs` (`item_leftover/1` and `alias_leftover/3`) did not detect trailing leftover tokens after an aliased regular-expression column (`SELECT /u/ AS a x FROM m`, `SELECT /u/ AS "a" x FROM m`) or parenthesized leftover tokens after an alias (`SELECT v AS a (1) FROM m`), `Client.Local.InfluxQLBlanks.condition_stages/1` only checked `InfluxQLCheck.clause_position?/2` for `tz` and `fill` rather than all `:end` clause keywords, and `Client.Local.InfluxQLTokens` (`connective?/1` and `word_token("NOT", ...)`) used `\b` / `(?![\w])` instead of `(?![\w$.])` (`SELECT i FROM m WHERE not AND.x = 1`).**
  `InfluxQLShowCondition` now runs `InfluxQLCheck.check_where_call/4` in `condition/4` and includes `tz\s*\(` in `@cond_end` and `call_clause_at?/2`; `InfluxQLArgs.item_leftover/1` falls back to matching leading `/.../` regex items via `item_tail_leftover/2` and includes `()` in `alias_leftover/3`; `InfluxQLBlanks.condition_stages/1` requires `InfluxQLCheck.clause_position?/2` for every non-`WHERE` stage; and `InfluxQLTokens` uses `(?![\w$.])` for `AND` / `OR` boundaries in `connective?/1` and `word_token("NOT", ...)`.
- **`Client.Local.SQLSyntax.common_tables/1`, `Client.Local.SQLDmlInsert.with_head/1`, and `Client.Local.SQLParser.take_ctes/3` rejected single-quoted CTE names (`WITH 'cte' AS (SELECT i FROM m) SELECT i FROM cte`, `INSERT INTO m WITH 'cte' X`), `Client.Local.SQLSyntax.column_names/1` rejected single-quoted column names in table alias and `INSERT` column lists (`SELECT * FROM m AS a ('u', 'i')`), `Client.Local.SQLSyntax` (`dml_statement/1`, `dml_expressions/1`, and `update_alias/1`) did not skip table aliases before checking trailing `SET` / `WHERE` tokens or validate missing identifiers after `AS` (`UPDATE m AS a SET`, `UPDATE m a SET`, `DELETE FROM m AS a WHERE`, `DELETE FROM m a WHERE`, `UPDATE m AS`, `DELETE FROM m AS`), and `Client.Local.SQLRewrite` (`drop_name/1` and `name_parts/3`) did not skip whitespace around `.` in `SELECT ... INTO` targets or parenthesized `FROM` table references (`SELECT i INTO iox . t FROM (iox . m)`).**
  `SQLSyntax.common_tables/1`, `SQLSyntax.column_names/1`, `SQLDmlInsert.with_head/1`, and `SQLParser.take_ctes/3` now accept single-quoted `:string` names alongside `:word` and `:quoted`; `SQLSyntax.dml_statement/1` and `SQLSyntax.dml_expressions/1` pipe `UPDATE` and `DELETE` targets through `update_alias/1` (which guards `@table_reserved` and delegates `AS` to `alias_name/1`); and `SQLRewrite.drop_name/1` and `SQLRewrite.name_parts/3` skip `:space` tokens before and after `.`.
- **`Client.Local.SQLTyping.retype/2`, `Client.Local.SQLClauses.output_items/2`, and `Client.Local.SQLCoerce.apply/3` did not resolve `SELECT` output aliases before typing or coercing `ORDER BY` expressions (`SELECT u AS j FROM m ORDER BY -j`, `SELECT u AS j, i FROM m ORDER BY CASE WHEN j / 2 > 2.2 THEN 1 ELSE 2 END`, `SELECT s AS u FROM m ORDER BY u + 1`, `SELECT i AS u FROM m ORDER BY -u`, `SELECT i AS j FROM m ORDER BY CASE WHEN b THEN j ELSE 15.5 END DESC`), and `Client.Local.SQLContradict` (`fold_key/1`, `operand_key/1`, and `float_beside?/2`) did not unwrap `{:uint_col, name}` column nodes (`SELECT u FROM m WHERE NOT (u IN (1) AND (u IN (2)) = true)`).**
  `SQLTyping.retype/2` now passes `order_unsigned/2` to `order_by/2` so output aliases in `ORDER BY` take the unsignedness of their projected source column rather than a shadowed table column; `SQLClauses.output_items/2` matches both `:field` and `:uint_col` nodes; `SQLCoerce` resolves `ORDER BY` output aliases when collecting column types and passes `order_types/2` when coercing `query.order_by`; and `SQLContradict.fold_key/1` and `SQLContradict.operand_key/1` unwrap `{:uint_col, name}` alongside `{:field, name}` (with `float_beside?/2` comparing operands via `same_operand?/2`).
- **`Client.Local.InfluxQLSql.unary_plus_before?/1`, `Client.Local.InfluxQLTokens.unary_sign?/1`, and `Client.Local.InfluxQLWhere.negated_time/2` omitted `","` from the list of tokens that can precede a unary `+` or `-` sign in InfluxQL `WHERE` expressions (`SELECT v FROM m WHERE atan2(1, -'x') > 0`, `SELECT v FROM m WHERE atan2(1, -time) > 0`), and `Client.Local.InfluxQLWhere.time_plan/3` did not strip unary `+` tokens via `InfluxQLSql.drop_unary_plus/2` on non-bound `time` comparisons (`SELECT v FROM m WHERE +time = '2024-01-01T00:00:00Z'`).**
  `InfluxQLSql.unary_plus_before?/1`, `InfluxQLTokens.unary_sign?/1`, and `InfluxQLWhere.negated_time/2` now include `","` in their unary-sign predecessor token lists, and `InfluxQLWhere.time_plan/3` pipes non-bound `time` tokens through `InfluxQLSql.drop_unary_plus/2` before `InfluxQLSql.rewrite/3`.
- **`Client.Local.SQLRewrite` (`from_lists/5` and `pad_after_name/1`) fused `CROSS JOIN` with the right-hand table name when a comma in `FROM` had no trailing space (`FROM a,b`) and did not pad unwrapped parenthesized table names before `:string` aliases (`FROM (m)'a'`), `Client.Local.SQLIdentifiers.after_quote_space/1` did not insert a separator space between `"..."` and `'...'` (`"m"'b'`), `Client.Local.SQLSelect.distinct_column/5`, `Client.Local.SQLSelect.date_bin_time_interval/1`, and `Client.Local.SQLClauses.date_bin_interval/1` did not unwrap balanced outer parentheses around `COUNT(DISTINCT (col))` or `DATE_BIN((INTERVAL '...'), (time))`, and `Client.Local.InfluxQLParser.out_of_order/3`, `Client.Local.InfluxQLGroup` (`@after_clause` and `extract/3`), and `Client.Local.InfluxQLCheck` (`check_swallowed/4`, `after_fill/4`, and `check_group_keyword/3`) did not enforce `(?![\w$.])` keyword boundaries or scan past operand-position `GROUP BY` matches (`SELECT v FROM m WHERE v = 1 GROUP BY.x`, `SELECT count(v) FROM m GROUP BY host ORDER.x`).**
  `SQLRewrite` now pads after `,` via `pad_space/1` and includes `:string` in `pad_after_name/1`; `SQLIdentifiers.after_quote_space/1` includes `?'`; `SQLSelect` and `SQLClauses` unwrap parenthesized `COUNT(DISTINCT ...)` and `DATE_BIN((INTERVAL ...), ...)` arguments; and `InfluxQLParser.out_of_order/3`, `InfluxQLGroup`, and `InfluxQLCheck` enforce `(?![\w$.])` keyword boundaries and scan all `GROUP BY` matches in `find_group_by/1`.
- **`Client.Local.SQLLiteral.unquoted/1`, `Client.Local.SQLSelect.split_alias/1`, and `Client.Local.SQLQualifier` (`@cross_join_pattern` and `@from_alias_pattern`) did not unwrap single-quoted string aliases after `AS` or on `FROM` / `CROSS JOIN` tables (`SELECT a.v AS 'val' FROM m AS 'a' WHERE a.host = 'a'`, `DELETE FROM m AS 'a' WHERE a.host = 'a'`), `Client.Local.SQLDmlInsert.returning/1` and `Client.Local.SQLSyntax.update_alias/1` did not accept `:string` tokens for `AS 'a'` aliases (`INSERT INTO m VALUES (1) AS 'a'`, `INSERT INTO m VALUES (1) AS 'a' RETURNING *`), and `Client.Local.InfluxQLShowCondition.condition_end/2` truncated `WHERE` conditions at operand-position clause keywords (`SHOW MEASUREMENTS WHERE v = 1 + limit`).**
  `SQLLiteral.unquoted/1` now unwraps single-quoted `'...'` aliases via `SQLLiteral.body/1`, `SQLSelect.split_alias/1` and `SQLQualifier` match `'(?:[^']|'')*'`, `SQLDmlInsert.returning/1` and `SQLSyntax.update_alias/1` accept `:string` tokens, and `InfluxQLShowCondition.condition_end/2` requires `InfluxQLCheck.clause_position?/2` for clause keywords past index `0`.
- **`Client.Local.SQLWhere` (`scan_keyword/3` and `append/3`) split `WHERE` predicates on `AND` and `OR` tokens nested inside `CASE ... END` (`WHERE CASE WHEN v > 15 AND host = 'a' THEN true ELSE false END`, `WHERE CASE WHEN v = 10 OR v = 99 THEN 1 ELSE 0 END = 1`), `Client.Local.SQLPredicate.top_level_comparison/1` fell back to matching comparison operators inside a closed `CASE ... END` when no operator stood outside it and did not distinguish a column named `case` from a `CASE ... WHEN ... END` expression, `Client.Local.SQLAggExpr.expression?/1`, `Client.Local.SQLSelect` (`parse_item/2`, `ordered_aggregate/4`, `parse_selector_column/4`, `selector_error/1`), and `Client.Local.SQLClauses.aggregate_term/3` did not unwrap balanced outer parentheses around aggregate calls, constants, `FIRST_VALUE` / `LAST_VALUE` arguments, or `SELECTOR_*` arguments (`SELECT (COUNT(*)) AS c, (SUM(v)) AS total, (1) AS k, (FIRST_VALUE((v) ORDER BY (time))) AS fv, (SELECTOR_FIRST((v), (time))['value']) AS sf FROM m GROUP BY (host) ORDER BY (SUM(v)) DESC`, `SELECT (count(*)), host FROM m`), and `Client.Local.InfluxQLParser` (`clause_position?/2`, `clauses_error/4`, and `@after_condition`) did not treat `tz(...)` at the start of `masked_rest` (after `FROM` or a blanked `GROUP BY`) as a clause position (`SELECT count(v) FROM m GROUP BY host tz('UTC') foo`, `SELECT v FROM m tz('Nowhere') foo`).**
  `SQLWhere` now tracks `case_depth` via `SQLPredicate.opens_case?/1` so `AND` and `OR` inside `CASE ... END` stay within the predicate, `SQLPredicate.top_level_comparison/1` checks `opens_case?/1` and returns `nil` when all `CASE ... END` blocks close with no outer comparison operator, `SQLAggExpr`, `SQLSelect`, and `SQLClauses.aggregate_term/3` unwrap balanced outer parentheses via `SQLLiteral.unparenthesize/1`, and `InfluxQLCheck.clause_position?/2` and `InfluxQLParser` reuse `InfluxQLCheck.fill_clause_position?/2`.
- **`Client.Local.InfluxQLCheck.clause_position?/2` treated a `fill(` or `tz(` call immediately after `WHERE` as a clause end when called on `masked_rest` (`SELECT v FROM m WHERE tz\r('UTC') = 1`), `Client.Local.InfluxQLCheck.swallowed/2` and `Client.Local.InfluxQLCheck.fill_error/3` only inspected the first `@clause_keyword` or `fill(` match via `Regex.run/3` rather than scanning past operand-position matches inside `WHERE` (`SELECT v FROM m WHERE v = 1 AND tz(1) = 1 LIMIT x`, `SELECT count(v) FROM m WHERE v = 1 AND fill(1) = 1 fill(bad)`), `Client.Local.InfluxQLGroup.plain_before?/1` did not reject `GROUP BY` after a `tz(...)` clause in `WHERE ... tz('UTC') GROUP BY ...` (`SELECT count(v) FROM m WHERE v = 1 tz('UTC') GROUP BY host`) and misclassified operand-position `ORDER` / `LIMIT` / `OFFSET` / `fill(` inside `WHERE` as clauses before `GROUP BY`, `Client.Local.SQLTime.comparand/1` and `Client.Local.SQLPredicate.mirrored_time_comparison/4` did not unwrap balanced outer parentheses around `time` comparands (`WHERE (time) > ('2020-01-01T00:00:00Z') AND ('2025-01-01T00:00:00Z') > (time) AND (time) BETWEEN ('2020-01-01T00:00:00Z') AND ('2025-01-01T00:00:00Z') AND (time) IN (('2024-01-01T00:00:00Z'))`), and `Client.Local.SQLExpr` (`like_ends/1` and `parse_cast/1`) checked partial case lists for `IN` / `BETWEEN` / `AS`.**
  `InfluxQLCheck.clause_position?/2` now rejects `before` ending with `WHERE` and exposes `fill_clause_position?/2`, `InfluxQLCheck.swallowed/2` and `InfluxQLCheck.fill_error/3` scan all matches via `Regex.scan/3` and `Enum.find_value/2`, `InfluxQLGroup.plain_before?/1` checks `@later_clause` (`ORDER`, `S?LIMIT`, `S?OFFSET`, `fill(`, `tz(`) with `InfluxQLCheck.fill_clause_position?/2`, `SQLTime.comparand/1` and `SQLPredicate.mirrored_time_comparison/4` unwrap balanced outer parentheses via `SQLLiteral.unparenthesize/1`, and `SQLExpr.like_ends/1` and `SQLExpr.parse_cast/1` match `IN`, `BETWEEN`, `NOT IN`, `NOT BETWEEN`, and `AS` case-insensitively.
- **`Client.Local.SQLPredicate.parse_binary_where_clause/1` split binary comparisons at the first comparison operator even when nested inside `CASE ... END` (`WHERE CASE WHEN having = 3 THEN having ELSE 0 END = 3`), `Client.Local.SQLPredicate` (`comparison_clause/4` and `parse_operand/1`) and `Client.Local.SQLSelect.date_bin_time_interval/1` did not unwrap balanced outer parentheses around `time`, column operands, or `DATE_BIN` calls (`WHERE (time) > '2020-01-01T00:00:00Z' AND '2025-01-01T00:00:00Z' > (time) AND (time) IS NOT NULL AND (time) BETWEEN '2020-01-01T00:00:00Z' AND '2025-01-01T00:00:00Z'`, `SELECT (DATE_BIN(INTERVAL '1 hour', (time))) AS b, COUNT(*) AS c FROM m GROUP BY (DATE_BIN(INTERVAL '1 hour', (time)))`), `Client.Local.SQLPredicate.boolean_test_predicate/1` used `\b` instead of `(?![\w$])`, and `Client.Local.SQLDmlExpr` (`alias_word/1`, `from_tables/1`, and `returning_items/1`) did not accept string table aliases after `AS`, quoted/string or implicit aliases in `FROM` / `USING` and `RETURNING`, or report missing identifiers after `AS` (`UPDATE m AS 'a' SET v = 1`, `DELETE FROM m USING m "a"`, `DELETE FROM m AS 'a' RETURNING v "a"`).**
  `SQLPredicate.parse_binary_where_clause/1` now scans for the first comparison operator outside `CASE ... END` via `top_level_comparison/1`, `SQLPredicate.comparison_clause/4`, `SQLPredicate.parse_operand/1`, and `SQLSelect.date_bin_time_interval/1` unwrap parenthesized column tokens via `SQLLiteral.plain_column/1` and `SQLLiteral.unparenthesize/1`, `SQLPredicate.boolean_test_predicate/1` uses `(?![\w$])`, and `SQLDmlExpr` accepts `[:quoted, :string]` after `AS` in `alias_word/1` and reuses `select_alias/1` in `from_tables/1` and `returning_items/1`.
- **`Client.Local.SQLLiteral.plain_columns/1`, `Client.Local.SQLAggExpr.expression_shape?/1`, and `Client.Local.SQLSelect.parse_item/2` did not unwrap balanced outer parentheses around column tokens in `SELECT DISTINCT`, `SELECT DISTINCT ON`, and aggregate/grouped `SELECT` lists (`SELECT DISTINCT(v) FROM m`, `SELECT DISTINCT (host) FROM m GROUP BY (host) HAVING count(*) > 0 ORDER BY (host)`, `SELECT DISTINCT ON ((host)) (host), v FROM m ORDER BY (host), time`, `SELECT (host), count(*) AS c FROM m GROUP BY (host)`), `Client.Local.SQLLimit.@having_not_next` and `Client.Local.SQLLimit.@start` misclassified columns named `having` in `WHERE`, `GROUP BY`, or `ORDER BY` when followed by `WHEN` / `THEN` / `ELSE` / `END` / `SIMILAR` / `ESCAPE` / `AS`, binary `- `, `~`, or `)` (`WHERE (having ) = 3 AND having - 1 = 2 AND CASE WHEN having = 3 THEN true ELSE false END`) and used `\b` instead of `(?![\w$])` in `@start`, and `Client.Local.InfluxQLBlanks.@stage` and `Client.Local.InfluxQLCheck.split_fill/3` treated bare `fill` / `tz` column references or operand-position `fill(...)` calls inside `WHERE` as clause boundaries (`SELECT v FROM m WHERE fill > 0 AND fill\r(1) > 2`).**
  `SQLLiteral` now provides `unparenthesize/1` and `plain_column/1` for reuse across `SQLLiteral.plain_columns/1`, `SQLClauses`, `SQLParser`, `SQLAggExpr`, and `SQLSelect`, `SQLLimit` expands `@having_not_next` and uses `(?![\w$])` in `@start`, `InfluxQLBlanks.condition_stages/1` requires `(?=[ \t\n]*\()` and `InfluxQLCheck.clause_position?/2` for `tz` and `fill`, and `InfluxQLCheck.split_fill/3` scans all `fill(` matches for the first one in `clause_position?/2`.

## [0.1.87] - 2026-12-23

### Fixed
- **`Client.Local.SQLNoFrom.add_table/1` misclassified bare column references named `group`, `order`, `having`, `limit`, `offset`, or `where` in `SELECT` statements without `FROM` as clause starts and inserted `FROM "__dual__"` inside the select list (`SELECT group`, `SELECT 1 + limit`), `Client.Local.SQLRewrite.unparenthesized/1` fused `FROM` or trailing clause keywords with unwrapped parenthesized table names when written without whitespace (`FROM(m)WHERE(v > 0)`), `Client.Local.SQLIdentifiers.normalize/1` did not insert separator spaces between clause/logical keywords and `(` or between `)` and following words, placeholders, or quoted literals, `Client.Local.SQLClauses` (`group_term/3`, `order_term/2`, and `order_target/1`) did not unwrap parenthesized column or alias names in `GROUP BY` and `ORDER BY` (`SELECT(host)AS a,count(v)AS c FROM(m)WHERE(v > 0)AND(host != 'z')GROUP BY(host)HAVING(count(v) > 0)ORDER BY(a)`), and `Client.Local.SQLShow` required whitespace before double-quoted table names in `SHOW COLUMNS` and `DESCRIBE` (`SHOW COLUMNS FROM"m"`, `DESCRIBE"m"`).**
  `SQLNoFrom` now checks `preceded_by_item?/2` and `clause_tail?/2` (`GROUP\s+BY`, `ORDER\s+BY`, `SQLLimit.having_start_source/0`, `SQLLimit.start_source/0`, and `WHERE(?:\s+\S|\s*\()`), `SQLRewrite.unparenthesized/1` pads unwrapped table names when adjacent to `FROM` or a following token, `SQLIdentifiers` separates `@paren_keywords` before `(` and `)` before words, `$name`, `"..."`, or `'...'`, `SQLClauses` unwraps parenthesized column and alias names via `unparenthesize/1`, and `SQLShow` matches `(?:\s+|\s*(?="))` before table references.
- **`Client.Local.SQLStatement.parser_error/3`, `Client.Local.SQLStatement.bare_error/2`, `Client.Local.SQLDdl.error/1`, `Client.Local.SQLGrant` (`display/1` and `error/1`), `Client.Local.SQLDml.error/5`, and `Client.Local.SQLSyntax` (`check/2` and `nesting_verdict/1`) did not blank leading empty-statement semicolons (`;`) when preceded by or combined with comments (`; /* c */ foo`, `; CREATE TRIGGER t`, `; GRANT x`, `/* c */ ; DELETE FROM m WHERE v = 1`), `Client.Local.SQLStatement.bare_error/2` did not allow `--` or `/* ... */` comments after bare statement words (`; /* c */ TRUNCATE /* c2 */ ; -- trailing`), `Client.Local.InfluxQLShowCondition` (`@cond_end` and `condition_end/2`) truncated `WHERE` conditions at bare `fill` column names (`SHOW MEASUREMENTS WHERE fill = 'a'`) or `fill(...)` calls inside `WHERE` (`SHOW MEASUREMENTS WHERE fill(1) = 1`), and `Client.Local.InfluxQLCheck`, `Client.Local.InfluxQLGroup.plain_before?/1`, `Client.Local.InfluxQLParser` (`INTO`, `@after_condition`, `clauses_stop/3`), and `Client.Local.InfluxQLQuery.no_column/1` (`OR`) used `\b` instead of `(?![\w$.])` (`SELECT count(v) FROM into.m WHERE v > 0 GROUP BY host`).**
  `SQLStatement.without_leading_semicolons/1` now blanks leading `;` tokens across whitespace and comments for `SQLStatement`, `SQLDdl`, `SQLGrant`, `SQLDml`, and `SQLSyntax`, `SQLStatement.bare_error/2` skips trailing comments before and after an optional `;` via `split_blank_strict/1`, `InfluxQLShowCondition` checks `InfluxQLCheck.clause_position?/2` on `fill\s*\(`, and `InfluxQLCheck`, `InfluxQLGroup`, `InfluxQLParser`, `InfluxQLShowCondition`, and `InfluxQLQuery` use `(?![\w$.])` at keyword endings.

## [0.1.86] - 2026-12-22

### Fixed
- **`Client.Local.SQLIdentifiers.normalize/1` fused single-quoted string literals (`'...'`) with adjacent keywords, words, `$name` placeholders, or double-quoted identifiers when written without whitespace (`SELECT'a'AS"x", 'b'"y", "v"AS"z"FROM"m"WHERE"host"LIKE'%'ESCAPE'\'`), `Client.Local.SQLSelect.date_bin_time_interval/1` and `Client.Local.SQLClauses.date_bin_interval/1` required whitespace between `INTERVAL` and `'...'` (`DATE_BIN(INTERVAL'1 hour', time)`), `Client.Local.InfluxQLGroup.plain_before?/1`, `Client.Local.InfluxQLCheck.condition_error/4`, and `Client.Local.InfluxQLParser.verified_condition?/1` required whitespace after `WHERE` even when followed by `(`, `+`, or `-` (`SELECT count(v) FROM m WHERE(v > 0) GROUP BY host`, `SELECT v FROM m WHERE(time > now-() - 1d) ORDER BY host`), and `Client.Local.InfluxQLParser.column_item/2` left the source column un-normalized on uppercase or mixed-case `TIME` / `Time` select items (`SELECT TIME AS host_1, v AS host FROM m GROUP BY host`).**
  `SQLIdentifiers` now applies `before_quote_space/1` and `after_quote_space/1` to both `"` and `'` tokens, `SQLSelect.date_bin_time_interval/1` and `SQLClauses.date_bin_interval/1` match `INTERVAL\s*'`, `InfluxQLText.operand_open_class/0` is exposed so `InfluxQLGroup.plain_before?/1`, `InfluxQLCheck.condition_error/4`, and `InfluxQLParser.verified_condition?/1` accept `WHERE` followed by `(?=#{InfluxQLText.operand_open_class()})`, and `InfluxQLParser.column_item/2` normalizes `column` via `InfluxQLNames.normalize_time/1`.
- **`Client.Local.InfluxQLSql.ident_sql/1` emitted uppercase or mixed-case `TIME` / `Time` identifiers without normalizing them to `"time"` (`SELECT v FROM m WHERE (TIME) > 0`, `SELECT v FROM m WHERE TIME * 2 > 1`), `Client.Local.InfluxQLExpr.names/1` kept uppercase or mixed-case `TIME` / `Time` column names in parenthesized expressions (`SELECT (TIME), v FROM m`), and `Client.Local.InfluxQLPlan.time_error/1` did not inspect aggregates of `time` inside `:expr` items (`SELECT (mean(time)), count(v) FROM m`, `SELECT mean(TIME) + 1, count(v) FROM m`).**
  `InfluxQLSql.ident_sql/1` and `InfluxQLExpr.names/1` (`:ref` and `:cast`) now normalize `time` identifiers via `InfluxQLNames.normalize_time/1`, and `InfluxQLPlan.time_error/1` inspects `InfluxQLExpr.aggregates(ast)` on `:expr` select items.

## [0.1.85] - 2026-12-21

### Fixed
- **`Client.Local.InfluxQLExpr.tokenize/2` matched `::float` and `::integer` case-sensitively (`SELECT v::FLOAT, v::INTEGER + 1 FROM m`), and `Client.Local.InfluxQLParser` (`@count_distinct` and `signed_or_column/4`) and `Client.Local.InfluxQLExpr` (`multi/2` and `classify_call/1`) kept uppercase or mixed-case `TIME` / `Time` aggregate arguments instead of normalizing them to `"time"` (`SELECT count(TIME), count(distinct(TIME)), max(TIME), count(v) FROM m`, `SELECT mean(TIME), count(v) FROM m`).**
  `InfluxQLExpr.tokenize/2` now matches `(?:::(?i:(float|integer)))?` and downcases the cast type before `name_token/2`, and `InfluxQLNames.normalize_time/1` normalizes `time` in any case across `InfluxQLParser` (`@count_distinct`, `column_item/2`, `signed_or_column/4`) and `InfluxQLExpr` (`multi/2`, `classify_call/1`).
- **`Client.Local.InfluxQLParser`, `Client.Local.InfluxQLSelectCheck` (`operator_before/1` and `dangling_dot/1`), and `Client.Local.InfluxQLArgs.aliased?/2` required whitespace before `AS` after `)`, `"`, `'`, or `/` (`SELECT (v)AS a, "v"AS b FROM m`, `SELECT count(v)AS c, count(distinct(v))AS d FROM m`, `SELECT 'a'AS x FROM m`, `SELECT (v)AS m. FROM m`), `Client.Local.InfluxQLText` omitted `.` from `@open_operand` and `@fill_call` lookbehinds (`m.and`, `m.or`, `m.fill(1)`), and `Client.Local.InfluxQLShowParser.keyword_cr/1` omitted `$` and `.` from its reserved-keyword lookbehind (`$on\r`, `db.on\r`).**
  `InfluxQLParser` now uses `@as_alias` (`(?:\s+|(?<=#{InfluxQLText.item_end_class()}))AS\s+`) and `\s*AS\s+` after call parentheses across `@function`, `@literal`, `@count_distinct`, `@column`, `expression_item/1`, and `unread_reason/1`, `InfluxQLSelectCheck.operator_before/1` and `dangling_dot/1` match `(?:\A|\s|(?<=#{InfluxQLText.item_end_class()}))AS`, `InfluxQLArgs.aliased?/2` accepts `AS` directly after `)`, `"`, or `'`, and `InfluxQLText` and `InfluxQLShowParser.keyword_cr/1` use `(?<![\w$.])`.
- **`Client.Local.SQLExecutor.execute_distinct_query/2` converted points to row maps (truncating `time` to microsecond `DateTime` values) before applying `ORDER BY` (`SELECT DISTINCT time, v FROM m ORDER BY time DESC`), `Client.Local.SQLExecutor.execute_aggregate_query/2` sorted and deduplicated grouped rows on microsecond `DateTime` values instead of nanosecond timestamps for selected `time` (`GROUP BY time`) columns (`SELECT time, min(v) FROM m GROUP BY time ORDER BY time DESC`, `SELECT time AS t, min(v) FROM m GROUP BY time ORDER BY t DESC`, `SELECT DISTINCT time FROM m GROUP BY time HAVING count(*) > 0`), and `Client.Local.SQLAggregate.column_result/3` counted distinct `time` values using microsecond `SQLRow.column_value/2` instead of nanosecond `SQLRow.sort_value/2` (`SELECT COUNT(DISTINCT time), COUNT(DISTINCT(time)) FROM m`).**
  `SQLExecutor.execute_distinct_query/2` now applies `apply_order_by/2` and `apply_limit/3` on raw points before building output row maps, `SQLExecutor.grouped_pairs/2` pairs each group's output row with a `sort` map carrying nanosecond timestamps from `select_sort_times/2` for `apply_order_by_pairs/3` and `distinct_rows: true` deduplication, and `SQLAggregate.column_result/3` evaluates `{:count_distinct, column, alias}` and `{:aggregate, :count_distinct, {:field, column}, alias}` via `SQLRow.sort_value/2`.
- **`Client.Local.SQLAggExpr.plain_columns/1` filtered out `{:qualified, relation, column}` tuples with `is_binary/1` so `SQLSchema.select_column_refs/1` missed unknown relation-qualified column references inside aggregate or grouped `SELECT` expressions (`SELECT sum(v) + other.v FROM m`, `SELECT other.v, count(*) FROM m GROUP BY host`), `Client.Local.SQLParser.unselected_columns/2` only ignored bare `{:field, {:qualified, rel, col}}` terms instead of qualified column references inside `ORDER BY` expressions on `SELECT DISTINCT` (`SELECT DISTINCT v FROM m ORDER BY other.v + 1`), `Client.Local.SQLWhere.parsed/1`, `Client.Local.SQLClauses.@group_clause`, and `Client.Local.SQLAggExpr.@having` matched bare `GROUP` and `ORDER` (without `BY`) and bare `HAVING` column names as clause boundaries (`SELECT group, order, having FROM m WHERE group = 1 AND order = 2 AND having = 3`, `GROUP BY group, order, having HAVING count(*) > 0 AND group = 1 AND order = 2 AND having = 3`), and `Client.Local.SQLQualifier.clause_starts/2` scanned before the `FROM` clause and matched column names (`where`, `offset`, `limit`, `having`, `group`, `order`) as clause transitions (`SELECT v AS x FROM m AS t ORDER BY offset, having, group, order, t.x`).**
  `SQLAggExpr.plain_columns/1` now preserves `{:qualified, relation, column}` references while guarding `SQLAggExpr.placeholder?/1` with `is_binary/1`, `SQLParser.unselected_columns/2` filters `SQLExpr.columns(expr)` with `is_binary/1`, `SQLLimit.having_start_source/0` is shared across `SQLParser`, `SQLSelect`, `SQLDistinctOn`, `SQLWhere`, `SQLClauses`, `SQLAggExpr`, and `SQLQualifier` alongside `GROUP\s+BY` and `ORDER\s+BY`, and `SQLQualifier.clause_starts/2` scans from `from_end` onward using `SQLLimit.start_source/0` and monotonic clause transitions (`next_clause/2`).
- **`Client.Local.SQLIdentifiers.normalize/1` fused double-quoted identifiers with adjacent words, numbers, or `$name` placeholders when written without whitespace (`SELECT"v"AS"v",1"a",$p"p"FROM"m"WHERE"v"=20`) and unwrapped double-quoted multi-word cast type suffixes (`"unsigned"`, `"precision"`, `"varying"`, `"without"`, `"zone"`, `"array"`) so `SQLSelect.type_word?/2` misclassified quoted column aliases after `::` casts as part of the cast type (`SELECT v::int "unsigned", v::double "precision", host::char "varying", v::int "array" FROM m`), `Client.Local.SQLParser.@select_pattern` and `Client.Local.SQLSelect.parse_agg_column/4` required whitespace between `DISTINCT` and `(` (`SELECT DISTINCT(v) FROM m`, `SELECT COUNT(DISTINCT(v)), SUM(DISTINCT(v)) FROM m`), and `Client.Local` SQL clause regexes (`SQLQualifier`, `SQLClauses`, `SQLAggExpr`, `SQLWhere`, `SQLParser`, `SQLSelect`, and `SQLDistinctOn`) used `\b` instead of `(?![\w$])` at keyword endings.**
  `SQLIdentifiers` now preserves double quotes on `unsigned`, `precision`, `varying`, `without`, `zone`, and `array` and inserts a separator space between double-quoted identifiers and adjacent words, numbers, or `$name` placeholders, `SQLParser.@select_pattern` and `SQLSelect.parse_agg_column/4` match `DISTINCT(?:\s+|\s*(?=\())`, and `SQLQualifier`, `SQLClauses`, `SQLAggExpr`, `SQLWhere`, `SQLParser`, `SQLSelect`, and `SQLDistinctOn` use `(?![\w$])` at keyword endings.
- **`Client.Local.SQLDmlExpr.plain_word/1` converted quoted table aliases in `DELETE` statements into `:word` tokens that collided with `@alias_reserved`, `@join_words`, and `@as_reserved` (`DELETE FROM m "where" WHERE v = 1`, `DELETE FROM m "join" WHERE v = 1`, `DELETE FROM m AS "SELECT" WHERE v = 1`), `Client.Local.SQLDmlExpr.select_alias/1` omitted `:string` after `AS`, omitted `:quoted` on implicit aliases, and fell through when `AS` was not followed by an identifier (`INSERT INTO m (host, v) SELECT 'a' AS 'h', 1 "v"`, `INSERT INTO m (v) SELECT 1 AS`), `Client.Local.SQLLimit` misclassified columns named `limit` or `offset` before arithmetic/cast operators or `GROUP` / `HAVING` / `ORDER` / `CASE` keywords (`WHERE offset + 1 > 10 AND limit - 1 > 10`, `GROUP BY offset HAVING count(*) > 0 ORDER BY offset`) and did not terminate `WHERE`, `GROUP BY`, `HAVING`, or `ORDER BY` before `LIMIT <name>` / `OFFSET <name>` (`SELECT v FROM m WHERE v > 0 LIMIT foo`, `SELECT v FROM m ORDER BY v LIMIT foo`), `Client.Local.SQLTable.@reference` did not allow whitespace around `.` in `SHOW COLUMNS` and `DESCRIBE` (`SHOW COLUMNS FROM iox . m`, `DESCRIBE iox . m`), `Client.Local.SQLTime.@now_pattern` did not allow whitespace in `now()` (`WHERE time < now () + INTERVAL '1 day'`), and `Client.Local.SQLStatement.@hash` used ASCII `\w*` (`#é`).**
  `SQLDmlExpr.plain_word/1` now preserves `:quoted` and `:string` token kinds while downcasing their printed text, `SQLDmlExpr.select_alias/1` accepts `[:word, :quoted, :string]` with or without `AS` and returns `SQLDdl.expected("an identifier after AS", token)` when `AS` is not followed by an identifier, `SQLLimit` expands `@limit_keywords`, operator matching in `token/1`, and `@start` identifier matching, `SQLTable.@reference` allows `\s*\.\s*`, `SQLTime.@now_pattern` matches `now\s*\(\s*\)`, and `SQLStatement.@hash` uses `[\p{L}\p{N}_$]*`.

## [0.1.84] - 2026-12-18

### Fixed
- **`Client.Local.SQLQuery.statement_kinds/0`, `Client.Local.SQLQuery.grant_object/1`, and `Client.Local.SQLStatement` used ASCII `\b` and `\w` boundaries for statement head keywords and object names (`DELETE$1`, `DELETEé`, `INSERT$1`, `UPDATE$1`, `VALUES$1`, `FROM$1`, `case$1`, `caseé`, `CREATE DATABASE dbé`, `PREPARE p$1 AS SELECT 1`), `Client.Local.SQLDdl.named_kind/2` did not skip `IF NOT EXISTS` before checking for a missing identifier (`CREATE SEQUENCE IF NOT EXISTS`, `CREATE EXTENSION IF NOT EXISTS`), `Client.Local.SQLSelect.parse_agg_column_arg/4` and `Client.Local.SQLParser.unwrap_rest/3` used ASCII `\w` / `\b` boundaries on unmasked SQL (`SELECT min(distincté) FROM m`), `Client.Local.InfluxQLTokens.word_token/4` bypassed `operand_token/3` unary minus checks for the identifier `not` (`WHERE - -not = 1`), and `Client.Local.InfluxQLCheck` and `Client.Local.InfluxQLSelectCheck` omitted `.` in keyword/call lookbehinds and `"` in `field_start?/1` (`$"p1"`).**
  `SQLQuery`, `SQLStatement`, `SQLSelect`, and `SQLParser` now use `[\p{L}\p{N}_$]` Unicode identifier boundaries, `SQLDdl.named_kind/2` skips optional `IF NOT EXISTS` via `skip_if_not_exists/1` before `bare_name/1`, `InfluxQLTokens.word_token/4` routes `"NOT"` through `operand_token/3`, and `InfluxQLCheck` and `InfluxQLSelectCheck` include `.` in `(?<![\w$.])` lookbehinds and `\$[\w"]` in `field_start?/1`.
- **`Client.Local.SQLMask.scan/4` preserved unquoted non-ASCII SQL identifier characters (`<<c::utf8>>` where `not config.backslash`, `c >= 128`, and `SQLIdentifiers.word_char?(c)`) instead of masking them to ASCII word filler bytes, causing ASCII `\w` / `\b` / `word_byte?` boundary checks across `SQLParser`, `SQLNoFrom`, `SQLSelect`, `SQLClauses`, `SQLLimit`, `SQLDistinctOn`, `SQLQualifier`, and `SQLPredicate` to split identifiers at non-ASCII character boundaries (`SELECT éjoin, joiné, fromé, whereé, ésum FROM m`, `SELECT 1, fromé, whereé`), `Client.Local.SQLParser.check_clauses/1` used `~r/^\w*/u` for trailing token checks after `FROM <table>` (`SELECT * FROM m AS t É`), `Client.Local.SQLWhere.append/3` and `Client.Local.SQLRewrite.into?/1` used `\w` word boundaries on unmasked SQL (`WHERE ébetween = 6 AND éis = 7`, `SELECT éinto, intoé FROM m`), and `Client.Local.SQLDmlInsert.with_head/1` did not match double-quoted CTE names or report `Expected: identifier` on non-identifier tokens after `WITH` (`INSERT INTO m WITH "cte" X`, `INSERT INTO nosuch WITH "cte" AS (SELECT 1) SELECT 1`, `INSERT INTO m WITH 1`).**
  `SQLMask.scan/4` now replaces non-ASCII SQL word characters (`not config.backslash`, `c >= 128`, and `SQLIdentifiers.word_char?(c)`) with `:binary.copy("x", byte_size(<<c::utf8>>))` so byte offsets stay exact while non-ASCII identifier characters act as word bytes in masked SQL scans, `SQLParser.check_clauses/1`, `SQLWhere.append/3`, and `SQLRewrite.into?/1` use Unicode `[\p{L}\p{N}_]` boundaries, and `SQLDmlInsert.with_head/1` accepts `:quoted` CTE names and returns `SQLDdl.expected("identifier", token)` for non-identifier tokens after `WITH`.

## [0.1.83] - 2026-12-17

### Fixed
- **`Client.Local` SQL modules (`SQLLiteral`, `SQLExpr`, `SQLParser`, `SQLSelect`, `SQLQualifier`, `SQLLimit`, `SQLPredicate`, and `SQLRewrite`) used `\w` (which in Erlang `:re` without `(*UCP)` only matches ASCII `[a-zA-Z0-9_]`) for unquoted identifiers and `$name` placeholders after `SQLIdentifiers.normalize/1` unwrapped non-ASCII identifiers (`fé`, `$fé`), `Client.Local.SQLMask.hide_inner_from/1` matched `$is DISTINCT FROM m` as `IS DISTINCT FROM`, `Client.Local.InfluxQLSelectCheck` matched `$1a` as the number `1` followed by leftover `a` in `number_leftover?/1`, `Client.Local.InfluxQLParser` and `Client.Local.InfluxQLGroup` keyword boundary regexes matched `$`-prefixed and `.`-prefixed names (`SELECT m.into FROM m`, `WHERE m.limit = 1 GROUP BY host`), and `Client.Local.InfluxQLQuery` matched unmasked `now(` and `OR` inside string literals in `tagless_where/1` and `no_column/1` (`SHOW MEASUREMENTS WHERE nosuch = 'a or b'`).**
  `SQLLiteral`, `SQLExpr`, `SQLParser`, `SQLSelect`, `SQLQualifier`, `SQLLimit`, `SQLPredicate`, and `SQLRewrite` now match Unicode letters and numbers via `[\p{L}\p{N}_]` for unquoted column names, table aliases, CTE names, and `$name` placeholders, `SQLMask.hide_inner_from/1` anchors `IS [NOT] DISTINCT FROM` with `(?<![\w$."])` and `(?![\w$])`, `InfluxQLParser`, `InfluxQLGroup`, and `InfluxQLSelectCheck` anchor keyword, number, and dotted-name regexes with `(?<![\w$.])`, and `InfluxQLQuery.tagless_where/1` and `InfluxQLQuery.no_column/1` scan `InfluxQLText.mask_literals/1` with `(?<![\w$.])`.
- **`Client.Local.SQLLiteral.render_qualifier/1` wrapped schema-qualified non-plain table names in a single outer pair of double quotes (`"iox.a b".v` instead of `iox."a b".v` on `SELECT nosuch FROM iox."a b"`) and left 1-part table or alias names containing dots unquoted (`a.b.v` instead of `"a.b".v` on `SELECT nosuch FROM "a.b"`), `Client.Local.SQLTable.@part` and `@part_regex` accepted unquoted identifier parts starting with digits or `$` (`SHOW COLUMNS FROM 1`, `SHOW COLUMNS FROM $1`), `Client.Local.SQLSyntax` rejected `E'...'` and `$$...$$` / `$tag$...$tag$` string `:literal` tokens in `INTERVAL`, `LIKE ... ESCAPE`, and typed literals (`TIMESTAMP`, `DATE`, `TIME`) and passed trailing `L` on `:number` tokens to `SQLInterval.overflow/2` (`SELECT INTERVAL 99999999999L days`), `Client.Local.SQLParser.rewrite/2` did not run `SQLShow.rewrite/1` for `Client.Local.check_sql/1` (`SHOW TABLES`, `SHOW COLUMNS FROM m`, `DESCRIBE m`), and `Client.Local` SQL (`SQLSelect`, `SQLClauses`) and InfluxQL (`InfluxQLBlanks`, `InfluxQLCheck`, `InfluxQLParens`, `InfluxQLSelectCheck`, `InfluxQLShowCondition`, `InfluxQLShowParser`, `InfluxQLText`) keyword regexes matched `$`-prefixed and `.`-prefixed names (`WHERE (v = $limit)`, `WHERE v = $limit`, `SHOW MEASUREMENTS WHERE v = $limit`, `WHERE v = $from / 2 AND v = $as / 2`, `SELECT v FROM m WHERE $from 'a`).**
  `SQLLiteral.render_qualifier/1` now matches known catalog/schema prefixes (`public.iox.`, `public.information_schema.`, `public.system.`, `iox.`, `information_schema.`, `system.`) and renders the table part via `SQLLiteral.render_identifier/1`, `SQLTable.@part` and `@part_regex` require unquoted parts to start with `[\p{L}_]`, `SQLSyntax.typed_literal/1`, `SQLSyntax.interval/1`, `SQLSyntax.interval_overflow/3`, and `SQLSyntax.like_escape/1` accept string `:literal` tokens and strip trailing `"L"` from `:number` tokens, `SQLParser.rewrite/2` rewrites `SHOW TABLES`, `SHOW COLUMNS`, and `DESCRIBE` queries via `SQLShow.rewrite/1`, and `SQLSelect`, `SQLClauses`, `InfluxQLBlanks`, `InfluxQLCheck`, `InfluxQLParens`, `InfluxQLSelectCheck`, `InfluxQLShowCondition`, `InfluxQLShowParser`, and `InfluxQLText` anchor keyword patterns against preceding `$` and `.` characters.

## [0.1.82] - 2026-12-16

### Fixed
- **`Client.Local.SQLNoFrom.scan/5` treated `$from` as a top-level `FROM` keyword and `$where` / `$limit` / `$group` / `$having` / `$order` / `$offset` as top-level clause boundaries in `SELECT` queries without a `FROM` clause (`SELECT $from`, `SELECT $where`, `SELECT $limit + 1`), `Client.Local.SQLDmlExpr` kept the trailing `L` suffix on `:number` tokens (`1L`, `1.5L`) and replaced `E'...'` and `$$...$$` / `$tag$...$tag$` string `:literal` tokens with `"x"` (`UPDATE m SET v = 1 WHERE 1L`, `UPDATE m SET v = 1 WHERE $$hello$$`, `INSERT INTO m (host, v) SELECT $$hello$$, E'hello'`), `Client.Local.SQLDmlItem.number/1` returned `:unknown` on leading-dot and trailing-dot float literals (`.5`, `1.`), and `Client.Local.SQLDmlName.part/2` and `Client.Local.SQLDmlExpr` folded non-ASCII uppercase letters in unquoted identifiers (`UPDATE m SET v = FÉ`).**
  `SQLNoFrom.scan/5` now includes `?$` and `?.` in scanned word spans so `$from`, `$where`, `$limit`, and qualified column references (`t.from`, `t.where`) are not mistaken for top-level `FROM` or clause keywords, `SQLDmlExpr.prefix/1` strips trailing `"L"` from `:number` tokens and unquotes string `:literal` tokens (including `LIKE ... ESCAPE` literals) via `SQLDmlName.unquote_token/1`, `SQLDmlItem.number/1` and `SQLDmlItem.float/1` delegate to `SQLLiteral.integer?/1`, `SQLLiteral.float?/1`, and `SQLLiteral.float_value/1`, and `SQLDmlName.part/2`, `SQLDmlExpr.alias_word/1`, and `SQLDmlExpr.ident/2` fold unquoted identifiers with `String.downcase(printed, :ascii)`.
- **`Client.Local.SQLRewrite` tokenized `$name` placeholders as `{:symbol, "$"}, {:word, name}` (`SELECT coalesce($from, 'x') FROM m`, `SELECT $from, $as INTO t2 FROM m`), failed to strip `FETCH` clauses with placeholder, boolean/null, or leading-dot quantities (`FETCH $1 ROWS ONLY`, `FETCH TRUE ROWS ONLY`), and unwrapped parenthesized arguments after `FROM` outside `SELECT` queries (`SHOW COLUMNS FROM (m)`), `Client.Local.SQLTokenizer.word/4` tokenized `U&'...'` / `u&'...'` unicode string literals as `U & '...'` (`SELECT 1 U&'a' z`, `UPDATE main SET v = U&'a'`) while bailing on non-prefix 1-letter identifiers before `'...'` (`SELECT 1 Q'a' z`), and `Client.Local` SQL and InfluxQL keyword boundary regexes matched `$keyword` parameter names (`$having`, `$limit`, `$offset`, `$select`, `$join`, `$union`, `$except`, `$intersect`, `$where`, `$group`, `$order`, `$between`, `$and`, `$or`, `$into`, `$from`).**
  `SQLRewrite.tokens/2` now emits `$name` placeholders as single `{:other, placeholder}` tokens, `SQLRewrite.clause?/1` and `SQLRewrite.skip_quantity/1` accept `:other`, `:string`, and `TRUE`/`FALSE`/`NULL` quantities, and `SQLRewrite.from_lists/5` tracks active `SELECT` parenthesis depths so `FROM (t)` and comma-separated `FROM` lists are only rewritten inside `SELECT` queries, `SQLTokenizer.word/4` returns `:bail` on `U&'...'` / `u&'...'` and restricts 1-letter string prefixes to `E`/`e` and `@string_prefixes` (`N`, `n`, `X`, `x`, `B`, `b`, `R`, `r`), and `SQLAggExpr`, `SQLClauses`, `SQLDistinctOn`, `SQLLimit`, `SQLParser`, `SQLPredicate`, `SQLQualifier`, `SQLSelect`, `SQLWhere`, `InfluxQLGroup`, `InfluxQLParser`, and `InfluxQLText` anchor keyword regexes against preceding `$` characters.

## [0.1.81] - 2026-12-15

### Fixed
- **`Client.Local.SQLPlan` and `Client.Local.SQLGrouping` formatted non-boolean `WHERE` and `HAVING` filter errors with `query.measurement` instead of `query.qualifier` (`SELECT v FROM m AS t WHERE v + 1`, `SELECT v FROM iox.m WHERE v`, `SELECT sum(v) AS s FROM m AS t HAVING sum(v) + s`, `SELECT m.v, b.w FROM m CROSS JOIN b WHERE w + 1`, `SELECT count(DISTINCT w) AS c FROM m CROSS JOIN b HAVING c + 1`), `Client.Local.SQLParser.parse_distinct_having/3` and `Client.Local.SQLParser.build_distinct_query/4` formatted unselected `SELECT DISTINCT ... ORDER BY` errors with `split.table` / `measurement` instead of `qualifier` (`SELECT DISTINCT host FROM m AS t GROUP BY host, v HAVING count(*) > 0 ORDER BY v`, `SELECT DISTINCT host FROM iox.m GROUP BY host, v HAVING count(*) > 0 ORDER BY v`, `SELECT DISTINCT m.host FROM m CROSS JOIN b ORDER BY b.w`), `Client.Local.SQLDistinctOn.check_grouping/3` did not reject `SELECT DISTINCT ON (...)` with a `HAVING` aggregate (`SELECT DISTINCT ON (host) v FROM m HAVING count(*) > 0`), and `Client.Local.Flux` accepted empty comma-separated arguments in `named_args/3` (`yield(,)`, `limit(, n: 1)`) and unbalanced call parentheses in `split_pipeline/1` (`count())`, `count() + sum()`).**
  `SQLPlan.filter_error/3`, `SQLPlan.having_items/1`, and `SQLPlan.filter_outputs/2` now use `SQLPlan.filter_qualifier/1` (`query.qualifier` for single-table queries, or `nil` for `CROSS JOIN`), `SQLPlan.filter_text/3` renders bare `{:column, column}` predicates through `SQLExpr.render/3`, `SQLGrouping.filter_term/2` and `SQLGrouping.aggregate_term/2` accept a `nil` table qualifier and return `:unrenderable` when a joined query's `HAVING` aggregate references a table column, `SQLParser.parse_distinct_having/3` and `SQLParser.build_distinct_query/4` pass `qualifier` to `SQLParser.parse_distinct_order_by/3` (which refuses when `is_nil(qualifier)` and an `ORDER BY` column is not in the select list), `SQLDistinctOn.check_grouping/3` rejects `HAVING` clauses containing aggregate calls with 405, and `Flux.split_pipeline/1` and `Flux.named_args/3` verify `balanced_args?/3` and reject empty comma-separated segments.

## [0.1.80] - 2026-12-14

### Fixed
- **`Client.Local.SQLClauses.order_target/1` unwrapped both unquoted integer ordinals (`ORDER BY 2`) and double-quoted identifiers starting with a digit or dot (`ORDER BY "99"`, `SELECT v AS "99" FROM m ORDER BY 1`, `SELECT * FROM m ORDER BY "2"`, `ORDER BY ".a"`) to plain binaries that `SQLClauses.position_term?/1` treated as positional ordinals, `Client.Local.SQLClauses.group_item/1` used `SQLLiteral.name_token?/1` instead of `SQLLiteral.column_token?/1`, `Client.Local.SQLClauses.group_term/3` failed to resolve double-quoted `SELECT` aliases whose text matched the underlying expression (`SELECT v + 1 AS "v + 1", count(*) FROM m GROUP BY "v + 1"`), `Client.Local.SQLSelect` matched `DATE_BIN` without `\bDATE_BIN\s*\(` (`SELECT v, date_bin, v AS date_bin_alias FROM date_bin_metrics`) and matched `@aggregate_call` without a leading identifier boundary (`SELECT v FROM m WHERE my_sum(v) > 0`, `SELECT v FROM m ORDER BY my_sum(v)`), `Client.Local.SQLSelect.output_name/3` generated non-deterministic `@unnamed` placeholders across `SQLParser.item_name/2` and projection parsing (`SELECT m.v + 1 FROM m CROSS JOIN b ORDER BY 1`, `SELECT m.v + 1 FROM m CROSS JOIN b ORDER BY bad_col`), `Client.Local.SQLWhere` and `Client.Local.SQLPredicate` leaked `between: true` / `distinct: true` out of parenthesized and `CASE` expressions (`(v BETWEEN 5 AND 15) IS TRUE AND v = 10`, `coalesce(v IS DISTINCT FROM 20, false) AND v = 10`, `CASE WHEN v BETWEEN 5 AND 15 THEN true ELSE false END AND v = 10`, `CASE WHEN v IS DISTINCT FROM 20 THEN true ELSE false END AND v = 10`), `Client.Local.SQLRewrite` omitted `AS` from `@structural` (`SELECT as.v FROM m AS as`), treated keywords after `AS` as non-item-ending tokens (`SELECT 1 AS select INTO t2 FROM m`), and did not run inside `SQLParser.parse_select/2` for `Client.Local.check_sql/1`, `Client.Local.SQLTable.resolve/1`, `Client.Local.SQLQualifier`, `Client.Local.SQLParser`, and `Client.Local.SQLExecutor` did not resolve schema-qualified column prefixes on single-part quoted tables (`SELECT iox."a b".v, public.iox."a b".v FROM "a b"`, `SELECT "a.b".v, iox."a.b".v, public.iox."a.b".v FROM "a.b"`), matched shorter qualifier prefixes before longer ones (`SELECT iox.iox.v, public.iox.iox.v FROM iox`, `SELECT iox.public.v, public.iox.public.v FROM public`), allowed unquoted dotted table names (`SELECT a.b.v FROM "a.b"`) in the bare qualifier alternation, stripped qualifiers inside the `FROM <table_ref>` span itself (`SELECT bad.v FROM bad.m AS bad`, `SELECT v FROM bad.m CROSS JOIN bad`), misclassified CTE shadowing when a schema-qualified `FROM` or `CROSS JOIN` table had an alias or a CTE had a dotted alias (`WITH m AS (...) SELECT t.v FROM iox.m AS t`, `WITH m AS (...) SELECT "a.b".v FROM m AS "a.b"`, `WITH b AS (...) SELECT m.v, b.w FROM m CROSS JOIN iox.b`), and discarded `table_error` on the right table of a `CROSS JOIN` (`SELECT * FROM m CROSS JOIN a.b.c.d`, `SELECT * FROM m CROSS JOIN wrong.b`), `Client.Local.SQLQuery.enterprise_delete/4` and `Client.Local.SQLQuery.execute_delete/4` split schema-qualified quoted table names containing spaces (`DELETE FROM iox."a b" WHERE iox."a b".host = 'a'`) and ignored `table_error` from `SQLQualifier.resolve_table/1` (`DELETE FROM a.b.c.d`, `DELETE FROM wrong.iox.m`), `Client.Local.SQLIdentifiers.scan_token/2` split unquoted identifiers containing `$` (`SELECT a$B.v AS a$B, a$b.v FROM m AS A$B ORDER BY a$b.v`), `Client.Local.SQLSchema.relation_field?/1` misclassified relation-qualified fields whose relation qualifier required double quotes (`"a$b".v`, `"a b".v`) as unqualified projection aliases in `check_order_ambiguous/2` and `suggestion/4`, `Client.Local.SQLTokenizer.split/4` split byte-by-byte instead of consuming number and word tokens (`SELECT b$$ x y; SELECT 1`, `SELECT 1e'a;b' x y`), `Client.Local.SQLStatement` did not decode `E'...'` escape strings containing backslash escapes (`E'a\nb'`) or use `SQLIdentifiers.take_dollar/1` for dollar-quoted strings (`$1$a$1$`), `Client.Local.InfluxQLShowClauses.qualified_database/5` swallowed lexer errors on the retention policy name (`SHOW MEASUREMENTS ON db."rp`, `SHOW MEASUREMENTS ON db."r\xp"`) and did not quote retention policy names that require quotes (`SHOW MEASUREMENTS ON db."x y"`), `Client.Local.InfluxQLShowCondition.where/3` bypassed `InfluxQLCheck.lexer_error/2` (`SHOW MEASUREMENTS WHERE host = 'a\xb'`, `SHOW MEASUREMENTS WHERE "a\xb" = 1`, `SHOW MEASUREMENTS WHERE n >== 1 AND s = 'a`, `SHOW MEASUREMENTS WHERE n > 1 'a`), `Client.Local.InfluxQLGroup` and `Client.Local.InfluxQLShowText.quoted_name/2` reported `:unterminated_string` instead of `:escape_name` on unterminated double-quoted identifiers containing an invalid escape sequence and rejected or masked escape sequences in single-quoted `GROUP BY time(1h, '...')` offsets (`SELECT count(v) FROM m GROUP BY "a\xb`, `SHOW TAG KEYS FROM "a\_b`, `SELECT count(v) FROM m GROUP BY time(1h, 'a\'b')`, `SELECT count(v) FROM m GROUP BY time(1h, 'a\xb')`), `Client.Local.InfluxQLParser` rejected escaped double quotes (`\"`) inside double-quoted `SELECT` columns, function arguments, and `AS` aliases (`SELECT "a\"b", v AS "c\"d", mean("a\"b") AS "e\"f", count(distinct("a\"b")) AS "g\"h", v + 1 AS "i\"j", /v/ AS "k\"l" FROM m`), `Client.Local.InfluxQLExpr.tokenize/2` did not unescape single-quoted string literals (`'a\'b'`) before formatting planning errors while `Client.Local.InfluxQLTokens.lex/2` pre-doubled single quotes (`''`) inside `{:str, content}` tokens (`WHERE time > 'a\'b'`), and `Client.Local.InfluxQLText`, `Client.Local.InfluxQLSelectCheck`, `Client.Local.InfluxQLShowParser`, and `Client.Local.InfluxQLShowText` did not mask or accept qualified `/.../` regex literals after commas or dots (`FROM db.rp.m, db.rp./a;b--c/`, `SHOW TAG KEYS FROM rp./a;b--c/`, `SHOW TAG KEYS FROM db.rp./a;b--c/`, `SHOW TAG KEYS FROM db../a;b--c/`).**
  `SQLClauses.order_target/1` now checks `SQLLiteral.column_token?/1` first and wraps unquoted integer ordinals in `{:position, target}` across `SQLClauses`, `SQLExecutor`, `SQLParser`, `SQLPrune`, and `SQLSchema` so double-quoted numeric or dot-prefixed column and alias names are never confused with positional ordinals, `SQLClauses.group_item/1` uses `SQLLiteral.column_token?/1` and `SQLClauses.group_term/3` compares `expr != term`, `SQLSelect` and `SQLClauses.date_bin_interval/1` anchor `DATE_BIN` and aggregate call patterns with `(?<![\w."])`, `SQLSelect.output_name/3` and `SQLSelect.unnamed?/1` produce deterministic `@unnamed <> col` placeholders while `SQLParser.check_unique/1` and `SQLSchema` (`unknown_field/4` and `unavailable_order/3`) defer to `SQLSelect.check_named/1` instead of surfacing `@unnamed` placeholders as schema errors, `SQLWhere.append/3` only sets `between` and `distinct` when `state.depth == 0` and resets `distinct` on `THEN`, `ELSE`, and `END` while `SQLPredicate.parse/1` checks `boolean_test_predicate/1` and `expression_predicate/1` before `between_predicate/1` and `distinct_predicate/1`, `SQLRewrite` includes `"AS"` in `@structural`, treats words after `AS` as alias tokens in `following/2` and `keyword_aliases/3`, and runs in `SQLParser.parse_select/2` when `identifiers != :exact`, `SQLTable.resolve/1` unquotes single-part `"..."` table identifiers via `SQLLiteral.identifier_name/1` while `SQLQualifier` resolves `SQLTable.qualifiers/1` for all table references, sorts qualifiers longest-first in `do_drop_qualifiers/3`, excludes the `FROM <table_ref>` span when scanning and stripping column qualifiers, restricts the unquoted qualifier branch to `bare_qualifier?/1`, and preserves `{:table, measurement}` and `{:error, table_error}` in `split_cross_join/1` alongside `schema_table` on `SQLParser.parsed_query()` for `SQLExecutor.visible_sources/2`, `SQLExecutor.read_tables/2`, and `SQLExecutor.fetch_source/3`, `SQLQuery.enterprise_delete/4` and `SQLQuery.execute_delete/4` match the table reference via `SQLMask.run/2` and propagate `table_error` from `SQLQualifier.resolve_table/1`, `SQLIdentifiers.scan_token/2` calls `take_span(sql, true)` and wraps `$`-containing identifiers in double quotes after ASCII lowercase folding, `SQLSchema.relation_field?/1` delegates to `SQLTable.dotted_reference?/1`, `SQLTokenizer.split/4` advances over number and word tokens via `SQLIdentifiers.take_number/1` and `SQLIdentifiers.take_span(rest, true)`, `SQLStatement.prefixed/1` and `SQLStatement.dollar/1` decode `E'...'` strings via `SQLLexer.escaped/1` and dollar-quoted strings via `SQLIdentifiers.take_dollar/1`, `InfluxQLText.database_with_policy/2` is shared by `InfluxQLParser.database_named/1` and `InfluxQLShowClauses.qualified_database/5` while `qualified_database/5` propagates `{:error, _reason}` from `Text.name_at/2`, `InfluxQLShowCondition.condition/4` runs `InfluxQLCheck.lexer_error/2` and `InfluxQLCheck.check_where/4` through `InfluxQLCheck.settle/2`, `InfluxQLCheck.skip_literal/3` is shared across `InfluxQLCheck`, `InfluxQLGroup` (`quoted/2` and `quoted_offset/4`), and `InfluxQLShowText.quoted_name/2`, `InfluxQLParser` matches `"(?:[^"\\]|\\.)+"` across `@function`, `@literal`, `@count_distinct`, `@column`, `parse_item/1`, and `expression_item/1`, `InfluxQLExpr.tokenize/2` and `InfluxQLTokens.lex/2` unescape single-quoted string literals via `InfluxQLText.unescape/1` while `InfluxQLSql.token_sql/1` quotes `{:str, content}` via `SQLLiteral.quote_text/1`, and `InfluxQLText.@regex_context`, `InfluxQLSelectCheck.mask_regex_columns/1`, `InfluxQLShowParser.walk/4`, and `InfluxQLShowText.qualifiers/3` mask and parse qualified `/.../` regex literals across `SELECT`, `FROM`, `GROUP BY`, and `SHOW ... FROM`.

### Changed
- **Consolidated duplicate helpers across `Client.Local` (`InfluxQLCheck`, `InfluxQLGroup`, `InfluxQLParser`, `InfluxQLShowClauses`, `InfluxQLShowParser`, `InfluxQLShowText`, `InfluxQLText`, `SQLDmlName`, `SQLLiteral`, `SQLSchema`, `SQLStatement`, `SQLTable`, and `SQLTokenizer`).**
  Added `InfluxQLText.database_with_policy/2` for reuse across `InfluxQLParser` and `InfluxQLShowClauses`, exposed `InfluxQLCheck.skip_literal/3` for reuse across `InfluxQLCheck`, `InfluxQLGroup`, and `InfluxQLShowText` (removing `InfluxQLShowText.unescape/3`, `InfluxQLShowText.lexer_error/2`, and `InfluxQLShowParser`'s `bad` / `bad_at` scanner state), removed `SQLTokenizer.word_before?/2`, reused `SQLTable.dotted_reference?/1` in `SQLSchema.relation_field?/1`, and delegated `SQLDmlName.quote_ident/1` to `SQLLiteral.render_identifier/1`.

## [0.1.79] - 2026-12-08

### Fixed
- **`Client.Local.InfluxQLQuery` interpolated measurement names directly into `SELECT * FROM "#{measurement}"` without escaping double quotes (`SELECT v FROM "a\"b"`, `SHOW TAG KEYS FROM "a\"b" WHERE v = 7`), and `Client.Local.SQLTable.tails/2` and `Client.Local.SQLQualifier.drop_qualifiers/2` did not quote non-plain table names in `iox."<name>"` / `public.iox."<name>"` or anchor quoted qualifiers against a preceding dot (`SELECT "a b".v, iox."a b".v, public.iox."a b".v FROM iox."a b"`).**
  `InfluxQLQuery.show_points/4` and `InfluxQLQuery.influxql_rows/7` now quote measurement names via `SQLLiteral.quote_identifier/1` so embedded `"` characters are doubled in generated SQL, `SQLTable.tails/2` quotes table names that require quotes (`not SQLIdentifiers.plain_word?(name) or SQLIdentifiers.keyword?(name)`) via `SQLLiteral.quote_identifier/1` in `schema <> "." <> part` and `"public." <> schema <> "." <> part`, and `SQLQualifier` guards empty qualifier lists, anchors quoted qualifiers with `(?<![\w."])` so `"a b".` is not matched inside `iox."a b".v` or `other."a b".v`, and normalizes multi-part qualifier tokens via `SQLQualifier.table_name/1` in `written_with/2`.

### Changed
- **Consolidated duplicate helpers across `Flight.Reader` and `Client.Local` (`SQLDmlName`, `SQLDmlOperand`, `SQLDmlPlan`, `SQLEval`, `SQLIdentifiers`, and `SQLTable`).**
  Exposed `SQLIdentifiers.plain_word?/1` for reuse in `SQLTable.tails/2`, removed `SQLDmlName.quote_always/1` in favor of `SQLLiteral.quote_identifier/1` across `SQLDmlName`, `SQLDmlOperand`, and `SQLDmlPlan`, removed `SQLEval.unsigned/1` in favor of `SQLNumber.to_unsigned/1`, and extracted `Flight.Reader.unix_datetime/2` for reuse across `Date64` and `Timestamp` column decoding.

## [0.1.78] - 2026-12-04

### Fixed
- **`Client.Local.SQLTable`, `Client.Local.SQLQualifier`, `Client.Local.SQLParser`, and `Client.Local.SQLQuery` did not resolve dotted table references with double-quoted parts (`SELECT * FROM iox."a b"`, `SELECT * FROM "public"."iox"."a b"`), `CROSS JOIN` with a schema-qualified right table (`SELECT m.v, r.rv, iox.r.rk FROM m CROSS JOIN iox.r`), Enterprise `DELETE FROM` statements with schema-qualified table names, table aliases, or column qualifiers (`DELETE FROM iox.m AS t WHERE t.host = 'a'`, `DELETE FROM public.iox.m WHERE m.host = 'b'`, `DELETE FROM m WHERE m.host = 'c'`), or parenthesized CTE bodies and main queries after `WITH` (`WITH t AS ((SELECT 1 AS a)) (SELECT a FROM t)`), `Client.Local.SQLSelect.implicit_alias/1` did not split an implicit alias after a trailing-dot float literal (`SELECT 1. a FROM m`), `Client.Local.SQLClauses.group_term/3` matched unquoted `GROUP BY` expressions against double-quoted `SELECT` aliases of the same text (`SELECT a + b AS "v + 1", v + 1 FROM m GROUP BY a, b, v + 1`), `Client.Local.InfluxQLText` and `Client.Local.InfluxQLParser` did not mask `/.../` regex literals in `FROM` or `GROUP BY` (`SELECT v FROM /m|a--b;into/ GROUP BY /host|x--y;limit 1/`), `Client.Local.InfluxQLSelectCheck` bypassed `reserved_alias/2` on regex column items (`/re/ AS select`, `/re/ AS 1`) and only matched uppercase `AS` in `@regex_column` (`/re/ as x`), and `Client.Local.Flux.named_args/3` split colons inside positional string arguments (`yield("a:b")`) as keyword parameter names.**
  `SQLTable.resolve/1` now splits multi-part dotted table references via `SQLTable.raw_parts/1` and `SQLLiteral.unquoted/1` so quoted parts inside `iox."a b"` or `"public"."iox"."a b"` resolve to measurement `"a b"`, `SQLQualifier` adds `resolve_table/1`, uses `(?!\.)` after `"[^"]+"` in `@cross_join_pattern`, `@from_alias_pattern`, and `SQLParser.@select_pattern` (and excludes `,` from bare table names in `@from_alias_pattern`) so dotted references starting with a quoted schema are matched whole, and resolves `CROSS JOIN iox.r` to measurement `"r"` while stripping `r.`, `iox.r.`, and `public.iox.r.` column qualifiers, `SQLQuery.enterprise_delete/4` and `SQLQuery.execute_delete/4` run `SQLQualifier.strip/2` to strip table aliases and column qualifiers and resolve schema-qualified table names via `SQLQualifier.resolve_table/1`, `SQLParser.parse_single_select/1` unwraps parenthesized queries via `unwrap/1`, `SQLSelect.implicit_alias/1` accepts `\d\.` at the end of an expression body before an implicit alias and `SQLSelect.date_bin_time_interval/1` trims surrounding whitespace, `SQLClauses.group_term/3` guards select-alias resolution with `SQLLiteral.column_token?/1`, `InfluxQLText.mask_regex_literals/1` and `InfluxQLParser.regex_closing?/2` mask `/.../` regex literals after `FROM` (including `db.rp./re/` and `db../re/`) and `GROUP BY`, `InfluxQLSelectCheck` uses case-insensitive `@regex_column` with `[A-Za-z_]\w*` and checks `reserved_alias/2` on regex columns, and `Flux.named_args/3` requires a valid identifier key before `:` (`\A\s*([A-Za-z_]\w*)\s*:\s*(.*)\z`).

### Changed
- **Consolidated duplicate helpers across `Flight.Reader`, `Write.LineProtocol`, and `Client.Local` (`Flux`, `SQLCast`, `SQLParser`, `SQLQualifier`, `SQLShow`, `SQLTable`, and `Writes`).**
  Added `SQLTable.reference_pattern/0`, `SQLTable.dotted_reference?/1`, `SQLTable.raw_parts/1`, and `SQLTable.parts/1` for reuse across `SQLQualifier`, `SQLShow`, and `SQLTable` (removing `SQLShow.raw_parts/1`, `SQLShow.parts/1`, and `SQLShow.normalize_part/1`), reused `SQLQualifier.resolve_table/1` across `SQLParser`, `SQLQualifier`, and `SQLQuery`, exposed `LineProtocol.escape/2` for reuse in `Writes.series_key/1` (removing `Writes.escape_key/1`), exposed `SQLCast.decimal_text/2` and reused `Durations.pad/2` in `Flight.Reader`, and reused `Options.safe_float_parse/1` in `Flux.number/1`.

## [0.1.77] - 2026-12-03

### Fixed
- **`Client.Local.SQLIdentifiers` unwrapped double-quoted structural keywords (`"case"`, `"when"`, `"then"`, `"else"`, `"end"`, `"escape"`, `"over"`, `"filter"`, `"within"`, `"rollup"`, `"cube"`, `"grouping"`, `"values"`, `"into"`, `"similar"`, and `"exists"`), `Client.Local.SQLParser.take_ctes/3` rejected double-quoted CTE names (`WITH "my cte" AS (...), "select" AS (...)`), `Client.Local.SQLQualifier` rejected double-quoted table aliases in `FROM` and `CROSS JOIN` (`FROM m AS "a b"`, `CROSS JOIN r AS "R Id"`), failed to strip bare table or alias qualifiers before double-quoted column names (`SELECT t."a b", m."order" FROM m AS t`), and allowed parenthesis depth to go negative in `SQLQualifier.depth/2`, `Client.Local.SQLRewrite` allowed parenthesis depth to go negative in `open_list?/1` and `from_lists/4`, `Client.Local.SQLSelect.expression_end?/1` rejected implicit aliases after empty, punctuation-only, or keyword-ending string literals (`SELECT '' a, '!' b, 'hello and' c FROM m`), `Client.Local.SQLShow` and `Client.Local.SQLDdl` rejected double-quoted table names in `SHOW COLUMNS` and `DESCRIBE` (`SHOW COLUMNS FROM "Cpu"`, `DESCRIBE "Cpu"`, `DESC "extended"`, `DESC EXTENDED "main"`, `SHOW COLUMNS FROM "a'b"`) and did not report `Expected: identifier, found: .` for `DESC extended.main`, `Client.Local.SQLWhere` treated columns starting with `between` (`WHERE between_a = 1 AND v = 2`) as `BETWEEN` predicates and missed `AND`/`OR` directly following `\r`, `)`, `'`, or `"`, `Client.Local.SQLClauses.identifier_text/1` left SQL clause keywords (`"where"`, `"having"`, `"limit"`) unquoted when rewriting positional or aggregate `ORDER BY` terms (`SELECT v AS "where" FROM m ORDER BY 1 DESC`), `Client.Local.InfluxQLSql.ident_sql/1` left SQL keywords (`"and"`, `"or"`, `"in"`, `"true"`, `"false"`, `"null"`, `"where"`, `"end"`) unquoted when rewriting InfluxQL `WHERE` clauses, `Client.Local.InfluxQLShowParser.walk/4` did not mask regex literals after `WITH MEASUREMENT =`, and `Client.Local.SQLBind` and `Client.Local.SQLTyping` did not synchronize `query.where_tree` or `having.tree` when binding parameters or retyping unsigned and double-negated columns.**
  `SQLIdentifiers.@keywords` now includes `case`, `when`, `then`, `else`, `end`, `escape`, `over`, `filter`, `within`, `rollup`, `cube`, `grouping`, `values`, `into`, `similar`, and `exists` so double-quoted columns and aliases with those names keep their quotes through `SQLIdentifiers.normalize/1`, `SQLParser.take_ctes/3` matches double-quoted CTE names and unquotes them via `SQLLiteral.unquoted/1`, `SQLQualifier` accepts double-quoted table aliases in `@cross_join_pattern` and `@from_alias_pattern`, matches doubled quotes `"(?:[^"]|"")*"` and bare qualifiers before double-quoted columns `(?=[\\w"])` in `drop_qualifiers/2`, and clamps `depth - 1` at `0` in `depth/2`, `SQLRewrite` reuses `next_depth/2` and `max(depth - 1, 0)` in `open_list?/1` and `from_lists/4`, `SQLSelect.expression_end?/1` inspects `SQLMask.mask(body)` so string literals before an implicit alias are not split into unquoted words, `SQLShow` accepts double-quoted table and schema identifiers (preserving case on quoted parts while folding unquoted parts to lowercase) and escapes single quotes via `SQLLiteral.quote_text/1`, `SQLDdl.describe_name/1` reports `Expected: identifier` when `.` follows `DESC EXTENDED` / `DESC FORMATTED`, `SQLWhere` checks `not word_continues?(rest)` and `(?<![\w.$])` in `append/3` and includes `"\r"`, `")"`, `"'"`, and `"\""` in `word_boundary?/1`, `SQLClauses.identifier_text/1` and `InfluxQLSql.ident_sql/1` quote any name matching `SQLIdentifiers.keyword?/1`, `InfluxQLShowParser.walk/4` masks `/.../` regex literals after `=`, and `SQLBind.bind_partial/2` and `SQLTyping.retype/2` now synchronize `query.where_tree` and `having.tree` via `SQLWhere.sync_tree/2` so planner checks on filter trees see bound parameter values (`WHERE coalesce($p, NULL)`, `WHERE coalesce($p, NULL) AND b`, `HAVING coalesce($p, NULL)`) and retyped unsigned/double-negated expressions (`WHERE -(-u)`, `HAVING u + u`).

### Changed
- **Consolidated duplicate helpers across `Client.HTTP`, `Client.Options`, `Query.ResponseParser`, `Write.LineProtocol`, and `Client.Local` (`FluxQuery`, `InfluxQLShow`, `InfluxQLSql`, `LineProtocolNumber`, `LineProtocolTime`, `SQLBind`, `SQLClauses`, `SQLDistinctOn`, `SQLDmlPlan`, `SQLExecutor`, `SQLGrouping`, `SQLIdentifiers`, `SQLLimit`, `SQLLiteral`, `SQLParser`, `SQLRewrite`, `SQLShow`, `SQLSimplify`, `SQLTable`, `SQLTyping`, and `SQLWhere`).**
  Added `Options.safe_float_parse/1` for reuse across `LineProtocolNumber`, `ResponseParser`, and `SQLLiteral`, reused `Connection.api_version/1` in `Client.HTTP` (removing `Client.HTTP.api_version/1`), added `LineProtocolTime.infer_precision/1` and reused `LineProtocolTime.precision_ns/1` in `Write.LineProtocol`, added `LineProtocolNumber.uinteger_kind?/1` for reuse across `FluxQuery`, `SQLDmlPlan`, and `SQLExecutor` (removing `@unsigned` and `@uinteger_kind`), added `SQLIdentifiers.keyword?/1` for reuse across `InfluxQLSql`, `SQLClauses`, and `SQLIdentifiers` (removing `InfluxQLSql.@sql_words`), added `SQLLimit.negative_error_body/3` for reuse across `InfluxQLShow` and `SQLLimit` (removing `InfluxQLShow.failed/3`), reused `InfluxQLShow.window/3` in `SQLExecutor.apply_limit/3`, reused `SQLSelect.output_names/1` and `SQLSelect.column_output/1` in `SQLGrouping` and `SQLExecutor`, added `SQLLiteral.unescape_identifier/1` and `SQLLiteral.plain_columns/1` for reuse across `SQLDistinctOn`, `SQLLiteral`, and `SQLParser` (removing `SQLParser.plain_distinct_columns/1`), extended `SQLTable.resolve/1` to accept `[binary()]` parts for reuse in `SQLShow`, and moved `bind_leaves/2`, `sync_tree/2`, `leaves/1`, and `put_leaves/2` to `SQLWhere` for reuse across `SQLBind`, `SQLSimplify`, and `SQLTyping`.

## [0.1.76] - 2026-12-01

### Fixed
- **`Client.Local.SQLRewrite` matched `INTO` inside parenthesized expressions (`SELECT coalesce(1, into) INTO t2 FROM m`) and quoted structural keywords used as target type names inside `CAST(x AS <keyword>)`, `TRY_CAST(x AS <keyword>)`, and `SAFE_CAST(x AS <keyword>)`, `Client.Local.InfluxQLText` and `Client.Local.InfluxQLSelectCheck` did not mask `/.../` regex columns or call arguments in `SELECT` lists (`SELECT /^v\d{1,2}$/, /[(]a[)]/, /into/, /a;b/, /a--b/, mean(/a.b.c.d/), count(/a::bad/), sum(/a \+ from/), max(/fn\(select\)/) FROM m`), and `Client.Local.Flux.split_top_level/2` allowed parenthesis depth to go negative on an unmatched closing bracket or parenthesis.**
  `SQLRewrite.split_into/4` now tracks parenthesis depth and only splits on `INTO` at depth `0` so an `into` identifier inside function arguments or parenthesized expressions does not shadow a top-level `SELECT ... INTO` clause, `SQLRewrite.keyword_aliases/3` tracks whether an open parenthesis belongs to `CAST`, `TRY_CAST`, or `SAFE_CAST` so `CAST(1 AS order)` and `TRY_CAST(1 AS having)` do not rewrite the target type word into `"order"` or `"having"`, `SQLRewrite.tokens/2` scans multi-character symbols via `SQLTokenizer.multi_char_symbols/0` (including `"=>"`), `InfluxQLText.mask_literals/1` and `InfluxQLSelectCheck.mask_regex_columns/1` now mask `/.../` regex columns and call arguments after `SELECT`, `,`, `(`, or `AS` so commas, parentheses, `;`, `--`, `::`, `.`, and keywords (`FROM`, `INTO`, `SELECT`) inside regex literals are not misinterpreted as statement delimiters, clauses, or syntax errors, and `Flux.do_split/6` clamps `depth - 1` at `0`.

### Changed
- **Consolidated duplicate helpers across `Client.Local` (`Flux`, `InfluxQLArgs`, `InfluxQLGroup`, `InfluxQLParens`, `InfluxQLProjection`, `InfluxQLSelectCheck`, `InfluxQLText`, `InfluxQLWild`, `SQLCompare`, `SQLCondition`, `SQLEval`, `SQLExecutor`, `SQLIdentifiers`, `SQLNumber`, `SQLRewrite`, `SQLStatement`, `SQLSyntax`, and `SQLTokenizer`).**
  Added `InfluxQLText.wildcard_types/0`, `InfluxQLText.cast_types/0`, `InfluxQLText.wildcard_type?/1`, `InfluxQLText.cast_type?/1`, and `InfluxQLText.masked_literal_size/2` for reuse across `InfluxQLArgs`, `InfluxQLGroup`, `InfluxQLParens`, and `InfluxQLSelectCheck` (removing `@types`, `@field_types`, `@data_types`, and `InfluxQLParens.literal_size/2`), exposed `InfluxQLProjection.star_columns/3` for reuse in `InfluxQLWild.star_columns/3`, added `SQLCompare.compare3/4` for three-valued (`nil`-propagating) comparisons across `SQLCondition.compare_values/4`, `SQLCondition.time_compare/3`, `SQLCondition.compare3/4`, and `SQLEval.compare/3`, added `SQLNumber.to_unsigned/1` for reuse across `SQLEval.unsigned/1` and `SQLExecutor.tag_unsigned/2`, added `SQLIdentifiers.printed_number/1` for reuse across `SQLStatement.number/1` and `SQLTokenizer.number/4`, exposed `SQLTokenizer.multi_char_symbols/0` for reuse in `SQLRewrite.tokens/2` (removing `SQLRewrite.@symbols`), and reused `SQLDdl.is_subquery_head/1` in `SQLSyntax.bare_name?/1`.

## [0.1.75] - 2026-11-30

### Fixed
- **`Client.Local.SQLPrune` omitted `select_columns` and `group_by_columns` from `all_terms/1` and `empty?/2`, `Client.Local.SQLBind`, `Client.Local.SQLCoerce`, `Client.Local.SQLFold`, `Client.Local.SQLNullType`, and `Client.Local.SQLPlan` omitted `group_by_columns` expressions (`{:expr, expr}`), `Client.Local.SQLRegexRewrite.member/1` and `Client.Local.SQLRustRegex.class_items/3` did not handle braced `\x{...}` hex escapes inside character classes, `Client.Local.SQLDmlInsert`, `Client.Local.SQLDmlExpr`, and `Client.Local.SQLSyntax` did not handle quoted `TABLE` source names (`INSERT INTO m TABLE "a"`), non-identifier tokens after `TABLE` (`INSERT INTO m TABLE 1`), or parenthesized `(TABLE ...)` / `(VALUES ...)` subqueries, `Client.Local.SQLDmlType` did not report `Expected: TIME` / `Expected: ZONE` for incomplete `TIME WITH [TIME]` type names, `Client.Local.InfluxQLCheck.check_unsigned/3` matched a carriage return (`\r`) immediately after `LIMIT`/`OFFSET`/`SLIMIT`/`SOFFSET` as a count clause instead of leaving the keyword unparsed, and `Client.Local.InfluxQLSelectCheck.reserved_alias/2` required a blank before `AS` even when `AS` stood directly after `)`, `*`, `"`, `'`, or `/`.**
  `SQLPrune.all_terms/1` and `SQLPrune.empty?/2` now include `query.select_columns` and `query.group_by_columns` (matching `SQLPrune.live_terms/2`) so dead CTEs with aggregate or grouping negations (`WITH t AS (SELECT sum(-u) AS s FROM m) SELECT 1 FROM t WHERE false`) are pruned before physical planning, `SQLBind`, `SQLCoerce`, `SQLFold`, `SQLNullType.duration_misuse?/1`, and `SQLPlan.select_items/1` now include `query.group_by_columns` expressions via `SQLSelect.grouped_exprs/1` and `SQLSelect.expressions/1`, `SQLRegexRewrite` extracts `hex_escape/1` for reuse across `hex_backslash?/1`, `atom/3`, and `member/1`, `SQLRustRegex.class_items/3` delegates `\x` escapes inside `[...]` to `hex/1` so valid braced hex escapes (`[\x{61}]`) are accepted just like outside character classes, `SQLDmlInsert.table_source/2` and `SQLSyntax.insert_body/1` now accept `:quoted` table names (unquoting via `SQLDmlName.unquote_token/1`) and report `Expected: Table name, found: <token>` for non-identifier tokens after `TABLE` (matching `SQLSyntax.select_term/1`), `SQLDdl.is_subquery_head/1` includes `"SELECT"`, `"WITH"`, `"VALUES"`, and `"TABLE"` across `SQLDmlInsert.column_list/1`, `SQLDmlExpr.in_list/3`, `SQLDmlExpr.prefix/1`, and `SQLSyntax.insert_columns/1`, `SQLDmlType.sign/2` now parses `WITH | WITHOUT TIME ZONE` uniformly for both `:timestamp` and `:clock` (`TIME`), `InfluxQLCheck.check_unsigned/3` requires `[ \t\n]` as the first blank after a count keyword so `LIMIT\r99999999999999999999` reports `InfluxQLBlanks`'s `Nom` failure at `LIMIT`, and `InfluxQLSelectCheck` matches `@as_keyword` after `InfluxQLText.item_end_class()` across `@bad_alias_start`, `@reserved_word_alias`, and `@trailing_as`.

### Changed
- **Consolidated duplicate helpers across `Client.QueryParams`, `Write.LineProtocol`, and `Client.Local` (`Flux`, `InfluxQLArithmetic`, `InfluxQLCheck`, `InfluxQLDepth`, `InfluxQLParser`, `InfluxQLQuery`, `InfluxQLRun`, `InfluxQLSelectCheck`, `InfluxQLTokens`, `InfluxQLWild`, `SQLAggExpr`, `SQLAggregate`, `SQLBatch`, `SQLBind`, `SQLBounds`, `SQLCast`, `SQLCoerce`, `SQLCommonType`, `SQLCompare`, `SQLCondition`, `SQLDdl`, `SQLDml`, `SQLDmlExpr`, `SQLDmlInsert`, `SQLDmlName`, `SQLDmlOperand`, `SQLDmlType`, `SQLError`, `SQLEval`, `SQLExecutor`, `SQLExprCheck`, `SQLFold`, `SQLFunctions`, `SQLGrouping`, `SQLIdentifiers`, `SQLInterval`, `SQLLexer`, `SQLNativeType`, `SQLNullType`, `SQLNumber`, `SQLPlan`, `SQLPrune`, `SQLQuery`, `SQLRegexRewrite`, `SQLRustRegex`, `SQLScalar`, `SQLScalarCheck`, `SQLSchema`, `SQLSelect`, `SQLShow`, `SQLStatement`, `SQLSyntax`, `SQLTime`, `SQLTokenizer`, and `SQLTyping`).**
  Added `SQLError.throw_refusal/1` and `SQLError.throw_closed/0` for reuse across `SQLAggregate`, `SQLBatch`, `SQLCast`, `SQLCompare`, `SQLCondition`, `SQLEval`, `SQLExecutor`, `SQLFunctions`, `SQLNumber`, and `SQLScalar` (removing `closed/0`, `refused/1`, and `refuse_timestamp/0`), exposed `SQLCompare.timestamp_ns!/1` for reuse in `SQLEval` (removing `SQLEval.time_distinct/2`), extracted `null_log_value/2` in `SQLEval` and `signed_float/2` in `SQLFunctions` (removing `SQLFunctions.toward_zero/1`), reused `fits?/2` in `SQLCast.timestamp/2`, added `SQLSelect.grouped_exprs/1` and `SQLSelect.expressions/1` for reuse across `SQLCoerce`, `SQLFold`, `SQLGrouping`, and `SQLPlan` (removing `SQLCoerce.expressions/1` and `SQLFold.expressions/1`), exposed `SQLAggExpr.name_aggregates/2` for reuse across `SQLAggExpr.default_name/3` and `SQLPlan.having_text/3` (removing `SQLPlan.name_aggregates/2`), reused `bind_operand/2` in `SQLBind.bind_group_by/2` and `SQLBind.bind_order_by/2`, reused `operand/2` in `SQLTyping.order_by/2` and `SQLTyping.groups/2`, extended `SQLSchema.expr_fields/1` for reuse across `SQLPlan.filter_fields/1` and `SQLSchema.clause_refs/1` (removing `SQLSchema.group_refs/1` and `SQLSchema.projection_refs/1`), reused `deep_statement/1`, `scrubbed/1`, `bare_statement/1`, and `dml_error/4` across `query_sql/3` and `execute_sql/3` in `SQLQuery` (removing `scrubbed_sql/5` and `delete_error/3`), reused `clash?/1`, `incompatible?/2`, and `SQLExprType.is_decimal_type/1` in `SQLExprCheck.uncomparable?/2`, `SQLExprCheck.comparison/5`, and `SQLExprCheck.number_family/1` (removing `@not_time` and covering `Decimal128` operands in `CASE operand WHEN`), reused `expectation/2` in `SQLScalarCheck.internal_text/2`, reused `SQLCommonType.is_text_type/1` in `SQLCommonType.family/1` and `SQLNativeType.native_plain/1`, reused `Durations.ns/1` in `SQLGrouping`, `SQLInterval`, and `SQLTime.unit_ns/1`, added `SQLDdl.is_end_of/1`, `SQLDdl.is_subquery_head/1`, and `SQLDdl.query_body_expected/0` for reuse across `SQLDdl`, `SQLDmlExpr`, `SQLDmlInsert`, and `SQLSyntax` (removing `SQLDmlInsert.is_end/2` and `SQLSyntax.is_statement_end/1`), exposed `SQLDmlExpr.placeholder_node/1` and reused `direction_words/1` across `SQLDmlExpr` and `SQLDmlInsert` (removing `SQLDmlExpr.direction/1` and `SQLDmlExpr.direction_nulls/1`), unified `sized/2` and `sign/2` for `:timestamp` and `:clock` in `SQLDmlType` and inlined `limit_error/0` and `no_target/3` in `SQLDml`, added `SQLIdentifiers.take_dollar/1` and exposed `SQLLexer.skip_line/1` for reuse across `SQLLexer`, `SQLStatement`, and `SQLTokenizer`, added `SQLDmlName.quote_names/1` for reuse across `SQLDml` and `SQLDmlOperand` and unified `reachable/2` and `reaching/2` in `SQLDmlOperand`, extracted `hex_escape/1` in `SQLRegexRewrite` (removing `backslash_code?/1` and `@hex_digits`), reused `hex/1` in `SQLRustRegex.class_items/3`, simplified `SQLBind.bind_aggs/2`, `SQLBounds.interval/1`, `SQLShow.described/2`, and `InfluxQLWild.expand_item/4` (removing `InfluxQLWild.sorted/1`), reused `all_terms/1` in `SQLPrune.empty?/2`, reused `Options.map_ok/2` directly in `Flux`, `InfluxQLParser`, and `InfluxQLQuery`, reused `SQLLimits.is_int64/1`, `SQLLimits.is_uint64/1`, `SQLLimits.int64_min/0`, and `SQLLimits.uint64_max/0` across `InfluxQLArithmetic`, `InfluxQLRun`, `QueryParams`, and `Write.LineProtocol` and extracted `split_sign/1` in `QueryParams`, reused `InfluxQLShow.window/3` in `Flux.apply_stage/3` and `InfluxQLRun.window_divisions/2` and consolidated `@logic_words` in `Flux.token/1`, reused `word_end?/1` in `InfluxQLDepth.where_start/1` and `paren_step/1` in `InfluxQLTokens.open_parens/1`, and extracted `@as_keyword`, `@reserved_word_alias`, and `@trailing_as` in `InfluxQLSelectCheck`.

## [0.1.74] - 2026-11-26

### Fixed
- **`Client.Local.SQLLimit` scanned unmasked query tails for `LIMIT` and `OFFSET` tokens, `Client.Local.SQLParser` rejected double-quoted column names (`"a b"`, `"order"`, `"a""b"`) while accepting unquoted `true`, `false`, and `null` literals as column names in `SELECT DISTINCT`, `Client.Local.SQLSelect.selector_error/1` missed selector calls with a constant first argument and a quoted second argument (`SELECT selector_first(1, "a b")`), and `Client.Local.SQLFold`, `Client.Local.SQLCoerce`, and `Client.Local.SQLTyping.check_cte_outputs/1` missed aggregate expressions (`{:expression, expr, aggs, output}`) and `HAVING` clauses.**
  `SQLLimit.scan/1` and `SQLLimit.trailing_garbage?/2` now mask `rest` with `SQLMask.mask/1` before scanning so string literals containing `'limit -1 '` or `'limit foo '` in `WHERE` are not mistaken for `LIMIT` clauses, `SQLParser.parse_distinct_select/3` and `SQLParser.parse_distinct_having/3` now validate and unquote plain column lists via `SQLMask.split_commas/1`, `SQLLiteral.column_token?/1`, and `SQLLiteral.unquoted/1`, `SQLSelect.aggregate_call?/1` now masks quoted text via `SQLMask.match?/2`, `SQLSelect.selector_error/1` matches `@name` for both arguments and cuts matched spans from the unmasked select list via `SQLMask.cut/2`, and `SQLSelect.select_exprs/1` and `SQLSelect.having_exprs/1` now include expressions and inner aggregate arguments from `{:expression, expr, aggs, output}` columns and `HAVING` clauses across `SQLFold`, `SQLCoerce`, and `SQLTyping.check_cte_outputs/1`.

### Changed
- **Consolidated duplicate helpers across `Client.QueryParams` and `Client.Local` (`InfluxQLBuckets`, `InfluxQLExpr`, `InfluxQLSql`, `LineProtocolEscape`, `LineProtocolNumber`, `SQLClauses`, `SQLCoerce`, `SQLDistinctOn`, `SQLDmlOperand`, `SQLFold`, `SQLLimit`, `SQLLiteral`, `SQLMask`, `SQLNoFrom`, `SQLNullType`, `SQLParser`, `SQLPredicate`, `SQLQualifier`, `SQLRewrite`, `SQLSelect`, and `SQLTyping`).**
  Added `SQLMask.match?/2` and `SQLMask.hidden_from/1` for reuse across `SQLDistinctOn`, `SQLLiteral`, `SQLNoFrom`, `SQLParser`, `SQLPredicate`, `SQLQualifier`, and `SQLSelect` (removing `SQLQualifier.hidden_mask/1` and `SQLPredicate.single_literal?/1`), added `SQLSelect.select_exprs/1` and `SQLSelect.having_exprs/1` for reuse across `SQLCoerce`, `SQLFold`, and `SQLTyping` (removing `SQLCoerce.aggregate_expressions/1`), returned the parsed `split()` directly from `SQLParser.check_clauses/1` and passed `split.columns` to `SQLDistinctOn.check_grouping/3` (avoiding duplicate `split_select/1` passes and removing `SQLParser.select_list/1`), reused `SQLLiteral.column_token?/1` in `SQLParser.plain_column/1`, reused `SQLExpr.constant?/1` in `SQLNullType.constant_null?/1` (removing `SQLNullType.reads_column?/1`), unified `unescape_string_field/1`, `unescape_measurement/1`, and `unescape_tag/1` via `unescape_v3/2` in `LineProtocolEscape` (removing `do_unescape_string/2`), added `word_is?/2` and reused `SQLDmlName.unquote_token/1` in `SQLRewrite` (removing `into_word?/1`, `from?/1`, and `as?/1`), reused `SQLLiteral.quote_text/1` in `InfluxQLSql.regex_sql/3`, used `Enum.zip_with/2,3` in `InfluxQLBuckets.carry_previous/2` and `InfluxQLBuckets.transpose/1`, simplified `classify_inner/1` and `function/2` in `InfluxQLExpr`, reused `SQLMask.run/2` in `SQLLimit.count/2`, reused `SQLDmlOperand.check_all/2` in `SQLClauses.check_date_bins/2`, simplified `SQLDmlOperand.any_nullable/2` with `Enum.find_value/3`, and reused `LineProtocolNumber.digit_count/2` in `QueryParams.take_digits/1` (removing `QueryParams.digits/2`).

## [0.1.73] - 2026-11-25

### Fixed
- **`Client.Local.SQLDistinctOn` treated unquoted numeric (`1`), boolean (`true`, `false`), and `null` literals in `SELECT DISTINCT ON (...)` as column names instead of refusing them as non-column expressions, `Client.Local.SQLClauses` failed to resolve double-quoted select aliases in `GROUP BY` (`SELECT upper(host) AS "Host", count(*) FROM m GROUP BY "Host"`) and rewrote positional `ORDER BY` references to aliases named `"true"`, `"false"`, or `"null"` without quotes (`SELECT n AS "true" FROM m ORDER BY 1 DESC`), and `Client.Local.SQLSelect` rejected non-ASCII unquoted column names in `first_value` / `last_value`.**
  `SQLDistinctOn.apply/2` and `SQLSelect.ordered_aggregate/4` now use `SQLLiteral.column_token?/1` so non-column literals are rejected while double-quoted and non-ASCII column names are accepted, `SQLClauses.group_term/3` unquotes `GROUP BY` terms via `SQLLiteral.unquoted/1` before matching select aliases and table-qualified column sets, and `SQLClauses.identifier_text/1` quotes `"true"`, `"false"`, and `"null"` via `SQLLiteral.bare_column_name?/1` so `order_target/1` resolves them as column names rather than boolean/null literals.

### Changed
- **Consolidated duplicate helpers across `Client.Local` (`Flux`, `InfluxQLAggregate`, `InfluxQLArgs`, `InfluxQLArithType`, `InfluxQLExpr`, `InfluxQLLiteral`, `InfluxQLNested`, `InfluxQLPlan`, `InfluxQLProjection`, `InfluxQLRun`, `InfluxQLTokens`, `InfluxQLTyped`, `InfluxQLWhereArith`, `SQLBounds`, `SQLClauses`, `SQLCoerce`, `SQLDistinctOn`, `SQLDml`, `SQLDmlInsert`, `SQLDmlOperand`, `SQLLiteral`, `SQLMask`, `SQLPredicate`, `SQLSelect`, and `SQLTime`).**
  Added `SQLLiteral.bare_column_name?/1` and `SQLLiteral.column_token?/1` for reuse across `SQLClauses`, `SQLDistinctOn`, `SQLPredicate`, and `SQLSelect` (removing `SQLSelect.column_token?/1` and simplifying `SQLClauses.order_target/1`, `SQLPredicate.column_predicate/1`, and `SQLPredicate.parse_operand/1`), exposed `SQLDmlOperand.check_all/2` for reuse across `SQLDml`, `SQLDmlInsert`, and `SQLDmlOperand` (replacing nine inline `Enum.reduce_while` loops), simplified `SQLBounds.divzero/2`, `SQLBounds.column_empty?/3`, and `SQLCoerce.compared_as_text/3`, delegated quote skipping in `SQLMask.closing_paren/3` to `SQLIdentifiers.take_quoted/2` (removing `SQLMask.skip_literal/3`), merged `SQLTime.timestamp_ns/1` and `SQLTime.literal/1`, exposed `InfluxQLPlan.field?/3` and reused `InfluxQLExpr.absent?/3` across `InfluxQLAggregate`, `InfluxQLPlan`, `InfluxQLProjection`, and `InfluxQLRun` (removing `InfluxQLPlan.known_column?/3` and `InfluxQLPlan.selector_name?/1`), reused `InfluxQLTokens.boolean_word?/1` across `InfluxQLArgs`, `InfluxQLExpr`, `InfluxQLLiteral`, `InfluxQLNested`, and `InfluxQLTokens`, reused `InfluxQLExpr.number_text/1` in `InfluxQLExpr.non_integer_limit/1` and `InfluxQLExpr.render/3`, simplified `InfluxQLNested.arithmetic_expression/3` (removing `refuse_expression/0`), inlined `bare_error/1`, `refuse_bare/0`, and `arithmetic_field/4` in `InfluxQLTyped`, removed the redundant `@erasable` and `erased_by_null?/1` in `InfluxQLArithType`, unified `shape/1` and `shaped/1` in `InfluxQLWhereArith`, and simplified `parse_stage/2` and `token/1` in `Flux`.

## [0.1.72] - 2026-11-24

### Fixed
- **`Client.Local.InfluxQLPlan` compiled `GROUP BY /regex/` patterns with raw PCRE (`Regex.compile/2`) instead of InfluxQL regex escaping rules when checking numeric aggregates on tag columns.**
  `InfluxQLPlan.group_tags/2` now delegates to `InfluxQLGroup.grouped_tags/2` (which compiles patterns via `InfluxQLRegex.compile/2`), so InfluxQL backslash escapes such as `\b` (`b`, not a word boundary) are respected when determining whether a tag column is already a `GROUP BY` dimension in `SELECT mean(host), mean(usage) FROM m GROUP BY /\bhost/`.
- **`Client.Local.SQLSyntax` double-unescaped quoted `TABLE` query body names (`with a as (select 1) table "a""""b"`) and kept outer backticks (`with a as (select 1) table `A``), and `Client.Local.SQLStatement` stopped at the first inner backtick of a backtick-quoted identifier containing doubled backticks (``SELECT 1; `a``b` ``).**
  `SQLSyntax.select_term/1` now strips outer quotes on `:quoted` tokens via `SQLDmlName.unquote_token/1` (matching `SQLDmlName.part/2`), and `SQLStatement.quoted/1` now delegates single-, double-, and backtick-quoted token scanning and undoubling to `SQLIdentifiers.take_quoted/2` and `SQLIdentifiers.printed_quoted/2` (matching `SQLTokenizer.quoted/7`).

### Changed
- **Consolidated duplicate helpers across `Client.Local` (`InfluxQLCheck`, `InfluxQLExpr`, `InfluxQLGroup`, `InfluxQLNames`, `InfluxQLParser`, `InfluxQLPlan`, `InfluxQLProjection`, `InfluxQLRegex`, `InfluxQLRun`, `InfluxQLShowParser`, `InfluxQLTimeComparand`, `InfluxQLTokens`, `InfluxQLTyped`, `LineProtocolTime`, `LineProtocolV2`, `SQLBatch`, `SQLBoundsExpr`, `SQLConstantCall`, `SQLContradict`, `SQLDmlItem`, `SQLError`, `SQLEval`, `SQLExecutor`, `SQLExpr`, `SQLExprCheck`, `SQLIdentifiers`, `SQLInterval`, `SQLLexer`, `SQLPlan`, `SQLPlanItems`, `SQLRegexGuard`, `SQLSimplify`, `SQLStatement`, `SQLSyntax`, `SQLTokenizer`, and `Writes`).**
  Added `InfluxQLRegex.close_offset/2` and `InfluxQLRegex.take_regex/1` for reuse across `InfluxQLCheck`, `InfluxQLExpr`, `InfluxQLGroup`, and `InfluxQLTokens` (removing `InfluxQLCheck.skip_regex/2`, `InfluxQLExpr.regex_end/2`, `InfluxQLGroup.close_regex/2`, and the recursive `InfluxQLTokens.take_regex/2`), added `InfluxQLNames.time_name?/1` for reuse across `InfluxQLExpr`, `InfluxQLNames`, `InfluxQLParser`, `InfluxQLPlan`, `InfluxQLProjection`, `InfluxQLRun`, and `InfluxQLTokens` (removing `InfluxQLRun.time_column?/1`), delegated `InfluxQLPlan.group_tags/2` to `InfluxQLGroup.grouped_tags/2`, added `SQLError.duplicate_projection_name/4` and `SQLError.strip_candidates/1` for reuse across `InfluxQLProjection`, `SQLConstantCall`, `SQLDmlItem`, and `SQLExprCheck`, reused `SQLError.planning/1` and `SQLError.not_implemented/1` in `InfluxQLShowParser` and `InfluxQLTyped`, reused `InfluxQLError.cannot_infer_comparison/3` in `InfluxQLTimeComparand.chain/3` (removing `cannot_infer/1`), added `SQLExpr.constant?/1` for reuse across `SQLBatch`, `SQLBoundsExpr`, `SQLContradict`, `SQLEval`, `SQLExecutor`, `SQLPlan`, `SQLPlanItems`, and `SQLSimplify` (removing `SQLEval.constant?/1` and `SQLSimplify.constant?/1`), added `SQLIdentifiers.printed_quoted/2` and `SQLIdentifiers.ascii?/1` and reused `SQLIdentifiers.number_start?/1` across `SQLIdentifiers`, `SQLInterval`, `SQLLexer`, `SQLRegexGuard`, `SQLStatement`, and `SQLTokenizer` (removing `SQLInterval.ascii?/1`, `SQLLexer.scan_number/3`, `SQLRegexGuard.ascii?/1`, and `@single`/`@double`/`@backtick` in `SQLStatement`), reused `SQLDmlName.unquote_token/1` in `SQLSyntax`, reused `LineProtocolNumber.sign_size/1` in `LineProtocolV2` (removing `negative/1`), and added `LineProtocolTime.precision_ns/1` for reuse across `LineProtocolTime` and `Writes` (removing `Writes.precision_ns/1`).

## [0.1.71] - 2026-11-23

### Fixed
- **`Client.Local.SQLDistinctOn` falsely rejected quoted column names containing escaped double quotes (`SELECT DISTINCT ON ("a""b") *`) and `Client.Local.SQLDmlName.part/2` double-unescaped already-undoubled `:quoted` and `:string` tokens.**
  `SQLDistinctOn.apply/2` now delegates identifier validation and unquoting to `SQLLiteral.name_token?/1` and `SQLLiteral.unquoted/1`, and `SQLDmlName.part/2` now strips outer quotes via `SQLDmlName.unquote_token/1` instead of re-unescaping tokens that `SQLTokenizer.quoted/7` already undoubled.

### Changed
- **Consolidated duplicate helpers and guards across `InfluxElixir`, `Client`, `Client.HTTP`, `Client.HTTP.Request`, `Client.HTTP.Stream`, `Client.Options`, `Config`, `Connection`, `ConnectionSupervisor`, `ConnectionSupervisor.Registration`, `Flight.Client`, `Flight.FlatBuffer`, `Query.ResponseParser`, `Write.BatchWriter`, `Write.LineProtocol`, `Write.Writer`, and `Client.Local` (`Admin`, `Durations`, `Flux`, `Format`, `InfluxQL`, `InfluxQLAggregate`, `InfluxQLArithType`, `InfluxQLArithmetic`, `InfluxQLBlanks`, `InfluxQLBuckets`, `InfluxQLCheck`, `InfluxQLError`, `InfluxQLExpr`, `InfluxQLGroup`, `InfluxQLKernel`, `InfluxQLLex`, `InfluxQLLiteral`, `InfluxQLNames`, `InfluxQLNested`, `InfluxQLParser`, `InfluxQLPlan`, `InfluxQLProjection`, `InfluxQLQuery`, `InfluxQLRun`, `InfluxQLShowParser`, `InfluxQLSql`, `InfluxQLTime`, `InfluxQLTimeComparand`, `InfluxQLTokens`, `InfluxQLWhere`, `InfluxQLWild`, `LineProtocolEscape`, `LineProtocolNumber`, `LineProtocolScanner`, `LineProtocolV2`, `LineProtocolV3`, `Scope`, `SQLAggExpr`, `SQLAggType`, `SQLAggregate`, `SQLBatch`, `SQLBind`, `SQLBoundsExpr`, `SQLCast`, `SQLClauses`, `SQLCoerce`, `SQLCommonType`, `SQLCompare`, `SQLConstantCall`, `SQLContradict`, `SQLDdl`, `SQLDistinctOn`, `SQLDml`, `SQLDmlExpr`, `SQLDmlInsert`, `SQLDmlItem`, `SQLDmlName`, `SQLDmlOperand`, `SQLDmlType`, `SQLError`, `SQLEval`, `SQLExecutor`, `SQLExprCheck`, `SQLFold`, `SQLFunctions`, `SQLGrouping`, `SQLIdentifiers`, `SQLLexer`, `SQLLimits`, `SQLLiteral`, `SQLNativeType`, `SQLNullType`, `SQLNumber`, `SQLParser`, `SQLPlan`, `SQLPredicate`, `SQLQualifier`, `SQLQuery`, `SQLRange`, `SQLRewrite`, `SQLRow`, `SQLRustRegex`, `SQLScalar`, `SQLScalarCheck`, `SQLSchema`, `SQLSelect`, `SQLShow`, `SQLStatement`, `SQLSyntax`, `SQLTime`, `SQLTokenizer`, `SQLTyping`, `SQLWhere`, `Store`, and `Writes`).**
  Added `Options.is_name_atom/1`, `Options.is_url_text/1`, `Options.boolean_opt?/1`, `Options.connection?/1`, `Options.validate_nimble/2`, and `Options.map_ok/2` for reuse across `InfluxElixir`, `Client`, `Client.HTTP.Request`, `Config`, `Connection`, `ConnectionSupervisor`, `ConnectionSupervisor.Registration`, `Flight.Client`, `Query.ResponseParser`, `Write.BatchWriter`, `Write.LineProtocol`, `Write.Writer`, and `SQLPredicate`, added `ResponseParser.coerce_rows/1` and `ResponseParser.decode_jsonl_line/1` for reuse across `Client.HTTP`, `Client.HTTP.Stream`, and `ResponseParser`, delegated `FlatBuffer.read_string/2` to `read_vector_header/2`, extracted `jitter/1` in `Write.BatchWriter` and `with_batch_writer/3` in `InfluxElixir`, shared `InfluxQLAggregate.orderable?/1`, `InfluxQLBuckets.time_ns/1`, and `InfluxQLBuckets.ns_time/1` across `InfluxQLBuckets` and `InfluxQLRun`, shared `InfluxQLNames.rename/2` with `InfluxQLProjection.renamed/3`, added `InfluxQLKernel.typed_value/2` for reuse across `InfluxQLArithmetic` and `InfluxQLExpr`, added `InfluxQLLex.rest_after/2` and extended `InfluxQLLex.byte_at/2` for reuse across `Flux`, `InfluxQLExpr`, `InfluxQLGroup`, `InfluxQLLex`, `InfluxQLTokens`, `LineProtocolV2`, `SQLIdentifiers`, `SQLRewrite`, `SQLStatement`, and `SQLTokenizer`, added `Durations.fraction_ns/1`, `Durations.pad/2`, `Durations.fraction_digits/1`, and `Durations.iso_ns/1` for reuse across `Admin`, `Flux`, `InfluxQLTime`, `InfluxQLWhere`, `SQLTime`, and `Writes`, extended `LineProtocolEscape.trim_leading_blanks/2` to `:v2` for reuse in `LineProtocolScanner` and collapsed boolean literal clauses in `LineProtocolV3.v3_value/1`, added `InfluxQLError.invalid_time_op_error/0`, `InfluxQLError.cannot_coerce_arithmetic/3`, and `InfluxQLError.cannot_infer_comparison/3` (and normalized `<>` in `InfluxQLError.cannot_use_int_unsigned/1`) for reuse across `InfluxQLArithType`, `InfluxQLNested`, `InfluxQLTimeComparand`, and `InfluxQLWhere`, added `SQLError.abs_error/2` for reuse across `InfluxQLArithType` (removing `@native` and `abs_body/3`) and `SQLFunctions`, added `InfluxQLGroup.grouped_tags/2` for reuse across `InfluxQLRun` and `InfluxQLWild`, replaced `InfluxQLNested.unwrap/1` with `InfluxQLTokens.strip_parens/1`, extracted `nom_error/4` in `InfluxQLShowParser`, unified `read_fill_error/5` in `InfluxQLCheck`, shared `InfluxQLBlanks.select_list/1` with `InfluxQLParser.lexer_in_list/2`, shared `LineProtocolNumber.split_sign/1` with `InfluxQLLiteral.shift/2` and extended `InfluxQLLiteral.display/1` to integers (replacing `InfluxQLPlan.number_text/1`), shared `InfluxQLPlan.multi?/1` across `InfluxQLPlan`, `InfluxQLProjection`, and `InfluxQLRun`, shared `SQLNumber.integer_of/1`, `SQLNumber.square_root/1`, and `align_decimals/2` across `SQLAggregate`, `SQLCast`, `SQLNumber`, and `SQLScalar` (removing `SQLAggregate.integer_of/1`, `SQLAggregate.square_root/1`, `SQLScalar.integer/1`, and `SQLScalar.square_root/1` and combining integer unwrapping clauses in `SQLCast`), added `SQLSelect.date_bin_time_interval/1`, `SQLSelect.format_date_bin/3`, `SQLSelect.output_names/1`, `SQLSelect.projected_exprs/1`, and `SQLSelect.ordered_exprs/1` and exposed `SQLWhere.conjunction_exprs/1`, `SQLWhere.refs/1`, and `SQLWhere.conjunction_refs/1` for reuse across `SQLClauses`, `SQLCoerce`, `SQLExecutor`, `SQLFold`, `SQLGrouping`, `SQLNullType`, `SQLParser`, `SQLRange`, `SQLSchema`, `SQLSelect`, `SQLTyping`, and `SQLWhere`, shared `SQLGrouping.grouped_columns/1` with `SQLSchema.check_order_available/2`, added `SQLError.not_implemented/1`, `SQLError.zero_placeholder/1`, `SQLError.no_table_star/0`, `SQLError.unary_plus/0`, `SQLError.ambiguous_field/2`, `SQLError.selector_second_arg/2`, `SQLError.interval_type/1`, `SQLError.internal_message/1`, `SQLError.type_coercion_500/1`, `SQLError.comparison_message/3`, and `SQLError.aggregate_signature_error/2` for reuse across `InfluxQLError`, `InfluxQLExpr`, `InfluxQLPlan`, `SQLBind`, `SQLBoundsExpr`, `SQLClauses`, `SQLDdl`, `SQLDistinctOn`, `SQLDml`, `SQLDmlInsert`, `SQLDmlItem`, `SQLDmlOperand`, `SQLDmlType`, `SQLError`, `SQLExprCheck`, `SQLFunctions`, `SQLLexer`, `SQLPlan`, `SQLQuery`, `SQLScalarCheck`, `SQLSchema`, `SQLSelect`, `SQLStatement`, `SQLSyntax`, and `SQLTime` and reused `SQLError.refusal/1` across `Client.Local`, `Admin`, `Format`, `InfluxQLQuery`, `Scope`, and `Writes`, delegated `SQLConstantCall`'s optimizer error wrapping to `SQLError.simplify/2`, added `SQLNativeType.struct_type/1` and `SQLNativeType.struct_value_type/1` for reuse across `SQLAggType`, `SQLNativeType`, `SQLPlan`, and `SQLScalarCheck`, added `SQLRow.put_non_nil/3` for reuse across `InfluxQLRun`, `SQLAggType`, `SQLAggregate`, and `SQLExecutor` and replaced `SQLBatch.any_field?/3` with `SQLRow.column_value/2`, added `SQLCommonType.is_text_type/1` for reuse across `SQLCoerce`, `SQLCommonType`, and `SQLContradict`, shared `SQLLiteral.safe_float_parse/1`, `SQLLiteral.quote_identifier/1`, `SQLDmlName.unquote_token/1`, `SQLDmlName.case_sensitive_hint/1`, `SQLDmlName.close?/3`, `SQLLimits.integer_type/1`, `SQLClauses.position_error/2`, and `Format.render_decimal/1` across `InfluxQLSql`, `SQLClauses`, `SQLContradict`, `SQLDmlExpr`, `SQLDmlItem`, `SQLDmlName`, `SQLDmlOperand`, `SQLLiteral`, `SQLQualifier`, `SQLRewrite`, and `SQLSchema`, delegated constant comparison in `SQLPredicate` to `SQLCompare.compare/3` (removing `compare_constants/3`, `ordered/2`, and `compare_values/3`) and extracted `null_clause/3`, shared `SQLPredicate.map_ok/2` across `Flux`, `InfluxQLParser`, `InfluxQLQuery`, `SQLAggExpr`, `SQLBind`, `SQLClauses`, `SQLParser`, and `SQLSchema`, reused `SQLPlan.pattern_error/3` in `SQLEval.like/2`, simplified `SQLShow.columns/2` and `SQLShow.columns/3` via `SQLTable.locate/1` and `SQLTable.resolve/1` (removing `SQLShow.unresolved/1`), extracted `resource_not_found/1` in `Admin`, `lookup_value/2,3` in `Store`, and `Enum.min_max_by/2` in `Writes.v2_retention_result/4`, deduplicated error message attributes in `SQLRustRegex`, and reused `SQLTime.param/1`, `LineProtocolNumber.digit_count/2`, and `Durations.fraction_ns/1` in `SQLTime`.

## [0.1.70] - 2026-11-18

### Changed
- **Consolidated duplicate helpers across `Client.Local` (`SQLConstantCall`, `SQLDdl`, `SQLError`, `SQLExpr`, `SQLExprCheck`, `SQLFunctions`, `SQLGrant`, `SQLIdentifiers`, `SQLLexer`, `SQLPlan`, `SQLRewrite`, `SQLScalarCheck`, `SQLStatement`, `SQLSyntax`, and `SQLTokenizer`).**
  Added `SQLIdentifiers.span_length/3`, `SQLIdentifiers.take_span/2`, and `SQLIdentifiers.number_start?/1` for reuse across `SQLIdentifiers`, `SQLLexer`, `SQLRewrite`, `SQLStatement`, and `SQLTokenizer` (removing `SQLIdentifiers.take_word/2`, `SQLIdentifiers.word_chars?/1`, `SQLLexer.take_word/1`, `SQLLexer.take_word_chars/3`, `SQLRewrite.digit_next?/1`, `SQLTokenizer.digit_next?/1`, `SQLTokenizer.word_length/2`, `SQLTokenizer.tag_length/2`, and `SQLTokenizer.span_length/3`), shared `SQLLexer.skip_block/2` across `SQLLexer`, `SQLStatement`, and `SQLTokenizer`, delegated `SQLLexer.position/1` and `SQLSyntax.advance/2` to codepoint-counting `SQLTokenizer.advance/2`, delegated `SQLTokenizer.skip_dollar/3` to `dollar_string/2` and combined `SQLLexer.dollar/1` clauses, unified `drop_words/2` and `skip_words/2` in `SQLRewrite`, added `SQLError.no_function_matches/4` and `SQLError.when_coercion/1` for reuse across `SQLConstantCall`, `SQLExprCheck`, `SQLFunctions`, `SQLPlan`, and `SQLScalarCheck`, extended `SQLExpr.symbol/1` to `:and` and `:or` for reuse across `SQLExpr`, `SQLExprCheck`, and `SQLPlan`, shared `SQLExprCheck.incompatible?/2` with `SQLPlan`, extracted `zero_args_problem/2` and `timestamp_text_refusal/1` in `SQLScalarCheck`, extracted `closed/0` in `SQLFunctions`, extracted `expected_at_end/2` in `SQLDdl`, delegated `SQLGrant.granted_by/1` to `named/2`, and simplified `merged/2`, `split_blank/1`, `number/1`, and `symbol/1` in `SQLStatement`.

## [0.1.69] - 2026-11-17

### Changed
- **Consolidated duplicate helpers and clauses across `Client.Local` (`InfluxQLAggregate`, `InfluxQLArithmetic`, `InfluxQLDepth`, `InfluxQLExpr`, `InfluxQLNested`, `InfluxQLParser`, `InfluxQLPlan`, `InfluxQLQuery`, `InfluxQLRun`, `InfluxQLWhere`, `SQLBatch`, `SQLBoundsExpr`, `SQLCastType`, `SQLCompare`, `SQLCondition`, `SQLDmlExpr`, `SQLDmlOperand`, `SQLEval`, `SQLExpr`, and `SQLSyntax`).**
  Unified `columns/6` via `lone_time_selector?/1` and combined `pick/3` for `"max"` and `"min"` in `InfluxQLAggregate`, delegated `planner_kind/1` to `kind(expr, false)` in `InfluxQLArithmetic`, unified `message/1` via `message_tail/2` in `InfluxQLDepth`, simplified `limit_error/2`, `wildcard_arguments/2`, and `classify_wild/1` in `InfluxQLExpr`, reused `unsigned_column?/3` and collapsed duplicate `:expression` branches in `InfluxQLNested`, removed the duplicate `@known_statements` regex attribute in `InfluxQLParser`, consolidated `@type_signatures`, `signature_error/2`, `text_fill_error/2`, and `call_or_time_or_constant?/1` in `InfluxQLPlan`, unified statement-error wrapping via `check_step/1` and `plan_error/1` in `InfluxQLQuery`, reused `computed/3` and `lone_selector?/1` and combined `mark_bucket/1` clauses in `InfluxQLRun`, delegated symmetric `tag_comparison/2` clauses in `InfluxQLWhere`, delegated `SQLBatch.risky_scale?/1` to `SQLCast.fits?(value, 32)`, extracted `is_column/2` and `meet_all/1` in `SQLBoundsExpr`, consolidated integer `target/3` clauses via `@int_targets` in `SQLCastType`, shared `SQLCompare.both/2` and `SQLCompare.member/2` across `SQLCondition` and `SQLEval` and delegated `SQLCondition.eval_node(point, {:not, conjunction})` to `negate/1`, consolidated `is/2` keyword clauses via `@is_words` in `SQLDmlExpr`, delegated `predicate_type({:pos, {:num, _}}, ctx)` and shared `@arrow_numeric` between `from_arrow/1` and `column_type/1` in `SQLDmlOperand`, unified `parse_or/1` and `parse_and/1` via `parse_chain/4` and grouped `map_children/2` clauses in `SQLExpr`, and unified `optional_word/2`, `with_ties/1`, `keyword_expression/2`, and `expression_list/1` in `SQLSyntax`.

## [0.1.68] - 2026-11-16

### Changed
- **Consolidated duplicate helpers and clauses across `InfluxElixir`, `Admin.TokenRequest`, `Client.HTTP`, `Client.HTTP.Request`, `Client.Options`, `Client.QueryParams`, `ConnectionSupervisor`, `Flight.Client`, `Flight.Reader`, `Supervisor`, `Telemetry`, `Write.BatchWriter`, `Write.Writer`, and `Client.Local` (`Admin`, `Body`, `Buckets`, `Durations`, `Flux`, `FluxQuery`, `Format`, `InfluxQLAggregate`, `InfluxQLArgs`, `InfluxQLArithType`, `InfluxQLBlanks`, `InfluxQLCheck`, `InfluxQLError`, `InfluxQLExpr`, `InfluxQLGroup`, `InfluxQLKernel`, `InfluxQLLex`, `InfluxQLLiteral`, `InfluxQLNested`, `InfluxQLParser`, `InfluxQLPlan`, `InfluxQLProjection`, `InfluxQLQuery`, `InfluxQLRegex`, `InfluxQLRun`, `InfluxQLSelectCheck`, `InfluxQLShowClauses`, `InfluxQLShowParser`, `InfluxQLShowText`, `InfluxQLSources`, `InfluxQLSql`, `InfluxQLText`, `InfluxQLTime`, `InfluxQLTimeComparand`, `InfluxQLTokens`, `InfluxQLTransform`, `InfluxQLTyped`, `InfluxQLWhere`, `InfluxQLWhereArith`, `InfluxQLWild`, `LineProtocolNumber`, `LineProtocolTime`, `LineProtocolV2`, `LineProtocolV3`, `Scope`, `SQLAggExpr`, `SQLAggType`, `SQLAggregate`, `SQLBounds`, `SQLBoundsExpr`, `SQLClauses`, `SQLCoerce`, `SQLCommonType`, `SQLCondition`, `SQLConstantCall`, `SQLContradict`, `SQLDistinctOn`, `SQLDml`, `SQLDmlExpr`, `SQLDmlItem`, `SQLDmlName`, `SQLDmlOperand`, `SQLExecutor`, `SQLExprCheck`, `SQLExprType`, `SQLFunctions`, `SQLGrouping`, `SQLInformation`, `SQLInterval`, `SQLLiteral`, `SQLNumber`, `SQLParser`, `SQLPlan`, `SQLQualifier`, `SQLQuery`, `SQLSchema`, `SQLSelect`, `SQLSyntax`, `SQLWhere`, and `Writes`).**
  Added `Options.timeout?/1`, `Options.timeout_opt?/1`, `Options.json_body/1`, and `Options.query_format/1` for reuse across `InfluxElixir`, `Admin.TokenRequest`, `Client.HTTP`, `Client.HTTP.Request`, `Client.QueryParams`, `Flight.Client`, and `Scope` (and delegated `Scope.resolve_database/2` to `Options.database/2`), shared `ConnectionSupervisor.named_child_spec/2` across `InfluxElixir` and `Supervisor`, shared `Writer.client?/1` and `Writer.encode_options/2` with `BatchWriter`, extracted `span/3` in `Telemetry`, extracted `message_header/2` and extended `type_slot/5` to `:bool` in `Flight.Reader` (simplifying `parse_message_schema/1`, `parse_message_record_batch/1`, `timestamp_unit/3`, and `resolve_type_id/3`), shared `Scope.utf8_name/2` across `Admin` and `Scope`, added `Buckets.exists?/2` and `Buckets.v2_error/3` for reuse across `Admin`, `Body`, `FluxQuery`, and `Writes` and delegated `Writes.go_duration/1` to `Retention.format/1`, combined `{:selector, kind}` clauses and unified `parse_or/1` and `parse_and/1` via `parse_chain/3` in `Flux`, shared `LineProtocolNumber.take_integer/1` with `LineProtocolV3`, unified `name_end/1`, `measurement_end/1`, `key_end/1`, and `quote_end/1` via `separator_end/3` in `LineProtocolV3`, reused `SQLLimits.is_int64/1` in `LineProtocolTime`, combined boolean prefix clauses in `LineProtocolV2.v2_value/1`, shared `SQLInformation.arrow_type/1` with `SQLQuery`, delegated quote and balanced-parenthesis scanning in `SQLWhere` to `SQLIdentifiers.take_quoted/2` and `SQLMask.balanced/1`, replaced raw `throw({:refused, "unsupported InfluxQL (...)"})` tuples with `InfluxQLError.refuse/1` across `InfluxQLAggregate`, `InfluxQLExpr`, `InfluxQLKernel`, `InfluxQLProjection`, `InfluxQLQuery`, `InfluxQLRegex`, `InfluxQLRun`, `InfluxQLSql`, `InfluxQLTime`, `InfluxQLTransform`, `InfluxQLTyped`, and `InfluxQLWhere`, added `InfluxQLError.prefix/0`, `InfluxQLError.timestamp_out_of_range/1`, `InfluxQLError.cannot_use_int_unsigned/1`, `InfluxQLError.logical_boolean_error/3`, and `InfluxQLError.bare_condition_error/1` for reuse across `InfluxQLArithType`, `InfluxQLExpr`, `InfluxQLShowText`, `InfluxQLTime`, `InfluxQLTyped`, and `InfluxQLWhere`, added `InfluxQLShowText.syntax_error/3` for reuse across `InfluxQLShowClauses`, `InfluxQLShowParser`, and `InfluxQLShowText`, delegated leading-blank offset calculations in `InfluxQLBlanks`, `InfluxQLCheck`, `InfluxQLError`, and `InfluxQLSelectCheck` to `InfluxQLLex.skip_blanks/2`, shared `InfluxQLSelectCheck.top_level_comma/3` with `InfluxQLCheck.reading_limit/2`, added `InfluxQLRegex.unescape_slashes/1` and `InfluxQLText.blank_range/3` for reuse across `InfluxQLGroup`, `InfluxQLParser`, `InfluxQLShowText`, and `InfluxQLSources`, added `Durations.total_ns/1` for reuse across `InfluxQLExpr`, `InfluxQLGroup`, and `InfluxQLLiteral` and derived `InfluxQLLiteral.@display_units` from `Durations.ns/1`, added `InfluxQLLex.byte_at/2` for reuse across `InfluxQLArgs` and `InfluxQLGroup`, shared `InfluxQLGroup.dimension_keys/2` across `InfluxQLRun` and `InfluxQLWild`, extracted `limit_error/2` in `InfluxQLExpr`, delegated `InfluxQLPlan.time?/1` to `InfluxQLNames.time_item?/1`, delegated `InfluxQLRun.lower_time/1` and `InfluxQLRun.point_expression/3` to `ns_time/1` and `computed/3`, added `InfluxQLTokens.bare_time?/1` and `InfluxQLTokens.flip_op/1` for reuse across `InfluxQLNested`, `InfluxQLTimeComparand`, `InfluxQLTyped`, `InfluxQLWhere`, and `InfluxQLWhereArith`, simplified `lone_selector_calls/1` and combined duplicate `percentile` clauses in `InfluxQLPlan.selector_in/2`, extracted `plan_error/1`, `measurement_error/4`, and `caught_error/1` in `InfluxQLQuery`, extracted `after_as/3` in `InfluxQLSelectCheck`, consolidated `stacked?/1` and `grouped_in_connective?/1` via `in_connective?/2` in `InfluxQLTime`, delegated `InfluxQLTimeComparand.time_last?/1` to `InfluxQLTokens.time_last?/1`, combined duplicate `:nom` and `:operand` branches in `InfluxQLTokens.word_token/4` and `InfluxQLTokens.operand/3`, combined duplicate clauses in `InfluxQLTyped.binary_operator?/1`, simplified `InfluxQLWild.call_item_of/4`, unified trailing-backslash key and series checking in `LineProtocolV3`, extracted `SQLSelect.column_output/1` and `SQLDmlExpr.last_name/1` for reuse across `SQLAggExpr`, `SQLAggType`, `SQLAggregate`, `SQLDml`, `SQLDmlItem`, `SQLDmlOperand`, `SQLExecutor`, `SQLGrouping`, `SQLParser`, `SQLPlan`, `SQLSchema`, and `SQLSelect`, added `SQLLiteral.name_token?/1` for reuse across `SQLAggExpr`, `SQLClauses`, and `SQLSelect`, shared `SQLLiteral.quote_text/1`, `SQLLiteral.identifier_name/1`, `SQLLiteral.body/1`, `SQLLiteral.unquoted/1`, and `SQLQualifier.table_name/1` across `SQLDmlExpr`, `SQLDmlName`, `SQLQualifier`, `SQLQuery`, and `SQLSelect`, shared `SQLCommonType.family/1` and `SQLCommonType.text?/1` across `SQLCoerce`, `SQLExprCheck`, and `SQLExprType`, shared `SQLBoundsExpr.interval/2` with `SQLBounds.bound_intervals/2` and simplified `numbers/2` and `solve_right/5` in `SQLBoundsExpr`, extracted `order_direction/1` in `SQLClauses.parse_order_term/1`, avoided computing `expressions(query)` twice in `SQLCoerce.apply/3`, inlined `regex_type_error/2` and `like_type_error/1` into `SQLCondition.pattern_type_error/3`, consolidated `SQLPredicate.non_boolean_error/2`, `SQLError.planning/1`, and `SQLError.coercion/1` across `SQLClauses`, `SQLCondition`, `SQLDistinctOn`, `SQLDmlOperand`, `SQLGrouping`, `SQLQuery`, and `SQLSelect`, shared `SQLCast.fits?(value, 32)`, `SQLNumber.wrap(value, 32)`, and `SQLNumber.negative_float?/1` across `Format`, `SQLFunctions`, `SQLInterval`, `SQLNumber`, and `SQLSchema`, shared `SQLAggregate.names_outputs?/2` with `SQLAggExpr.check_having/5`, replaced `SQLConstantCall.hd_or/1` with `List.first/1`, extracted `bool_polarity/2` and combined `:i64`/`:u64` `:wide` and `:f64` clauses in `SQLContradict.key/2`, reused `field_text/2` in `SQLSchema.written_name/2`, and delegated `SQLSyntax.parser_error/2` to `SQLDdl.expected/2`.

## [0.1.67] - 2026-11-12

### Changed
- **Consolidated duplicate helpers, clauses, and unused arguments across `Client.Local` (`Admin`, `Flux`, `InfluxQLClauseScan`, `InfluxQLParser`, `InfluxQLSelectCheck`, `InfluxQLShow`, `InfluxQLShowParser`, `LineProtocolScanner`, `LineProtocolV2`, `LineProtocolV3`, `SQLCompare`, `SQLDecimal`, `SQLDmlExpr`, `SQLDmlItem`, `SQLDmlOperand`, `SQLGrant`, `SQLLexer`, `SQLLimit`, `SQLRegexRewrite`, `SQLRustRegex`, and `Writes`), `Client.QueryParams`, `Flight.Reader`, and `Telemetry`.**
  Shared `SQLLimits.is_int64/1`, `SQLLimits.is_uint64/1`, and `@unencodable_errors` in `Admin`, combined symmetric `pinned/1` and `series/2` clauses in `Flux`, simplified `blank_after?/2` and `blank_or_open?/2` in `InfluxQLClauseScan`, extracted `parse_alias/1` in `InfluxQLParser`, merged the `InfluxQLBlankRegex` alias in `InfluxQLSelectCheck`, combined the `offset > SQLLimits.int64_max()` clauses in `InfluxQLShow.window_error/2`, consolidated `glued/3` and `kind/4` in `InfluxQLShowParser`, extracted `with_shown/2` in `LineProtocolScanner`, dropped the redundant `dialect` parameter in `LineProtocolV2.check_columns/2` and unused `measurement` parameter in `LineProtocolV3.v3_tag_map/3`, delegated `SQLCompare.text/1` and `SQLDecimal.decimal/1` to `SQLCast.cast/2` and combined `SQLDecimal.unscaled/1` overflow guards, consolidated `alias_word/1`, `finished/1`, and `select_alias/1` in `SQLDmlExpr`, simplified `verdict/2` and `test_word/1` in `SQLDmlItem`, extracted `check_all/2` and consolidated `nullable/2`, `predicate_type/2`, `inferred/2`, and `calls/2` in `SQLDmlOperand`, extracted `role_privilege/3` and `named_grantee/2` in `SQLGrant`, unified `scan_number/3`, `take_word_chars/3`, and `unterminated/3` in `SQLLexer`, inlined `offset_refusal/1` in `SQLLimit.refusal/3`, simplified `repeat/1` in `SQLRegexRewrite`, combined the unrecognized-escape clauses in `SQLRustRegex.escape/5`, simplified `ensure_database/3` in `Writes`, delegated `QueryParams.encodable/2` to `encode_json/1` and combined `exponent_or_parts/4` zero branches, replaced `Flight.Reader.decode_utf8_column/2` with `offsets_list/2` + `var_width_values/2`, and extracted `duration_measurements/1` in `Telemetry`.

## [0.1.66] - 2026-11-11

### Changed
- **Consolidated duplicate clauses and redundant checks across `Client.Local` (`InfluxQLAggregate`, `InfluxQLCheck`, `InfluxQLQuery`, `InfluxQLSql`, `InfluxQLWhere`, `SQLBounds`, `SQLCast`, `SQLClauses`, `SQLContradict`, `SQLError`, `SQLEval`, `SQLExecutor`, `SQLMask`, `SQLParser`, `SQLPlan`, `SQLScalar`, `SQLSchema`, `SQLSelect`, `SQLSimplify`, `SQLStatement`, `SQLSyntax`, `SQLTokenizer`, and `SQLTyping`).**
  Extracted `argument_field/1` in `InfluxQLAggregate` and `unary_plus_before?/1` in `InfluxQLSql`, combined duplicate `:order_time`, `count_clause/1`, and `:operand_after` branches in `InfluxQLCheck`, unified missing-table and missing-field result handling in `InfluxQLQuery.influxql_result/4`, simplified `engine_time_error/3`, `parse_atom/1`, `comparison/3`, and `string_partner?/2` in `InfluxQLWhere`, combined `clause/4`, `bound/4`, and `columns_of/1` clauses in `SQLBounds`, delegated `shown/1` to `to_string_value/1` in `SQLCast`, removed the redundant empty-direction check in `SQLClauses.parse_order_term/1`, consolidated `polarity/1`, `collect_lists/2`, and `foldable_with_null/3` in `SQLContradict`, extracted `debug_escape/1` and combined `interval/2` clauses in `SQLError`, simplified `compare/3`, `both/2`, `admits?/2`, `rewrite/1`, and `outermost/1` in `SQLEval`, removed the redundant `unsigned_columns/3` guard in `SQLExecutor`, unified ASCII and UTF-8 clauses in `SQLMask.scan/4`, simplified `dispatch_select/3`, `readable_expression?/1`, and `parse_projection_columns/2` in `SQLParser`, consolidated `rank/2`, `item_fields/1`, `own_fields/1`, `item_term?/1`, `duration_use/1`, and `check_item/4` in `SQLPlan`, simplified `substring/3` in `SQLScalar`, delegated `ordinal?` and `positional?/1` in `SQLSchema` to `SQLClauses.position_term?/1`, simplified `constant_value/1` in `SQLSelect` and `false_filter?/1` in `SQLSimplify`, simplified `phrase/2` and replaced `backtick/1` and `position/2` in `SQLStatement` with `simple/2` and `SQLTokenizer.advance/2`, unified query-head and prefix-depth checks in `SQLSyntax`, shared `span_length/3`, `raw_token/7`, and `advance/2` in `SQLTokenizer`, and extracted `keep_unsigned/3` in `SQLTyping`.

## [0.1.65] - 2026-11-10

### Changed
- **Consolidated duplicate clauses, redundant checks, and unused arguments across `Client.HTTP.Request`, `Client.Local` (`InfluxQLArithType`, `InfluxQLExpr`, `InfluxQLNested`, `InfluxQLParens`, `InfluxQLTransform`, `SQLBatch`, `SQLBind`, `SQLCastType`, `SQLCoerce`, `SQLCommonType`, `SQLCondition`, `SQLDmlItem`, `SQLDmlType`, `SQLExpr`, `SQLExprType`, `SQLFunctions`, `SQLNativeType`, `SQLNullType`, `SQLPlanItems`, `SQLPrune`, `SQLRewrite`, `SQLSimplify`, `SQLTable`, `SQLTime`, and `SQLWhere`), `Flight.Client`, `Flight.Reader`, `Query.ResponseParser`, and `Write.BatchWriter`.**
  Collapsed duplicate `:division` branches in `InfluxQLArithType.beside/5` and symmetric `:tag`/`:string` clauses in `InfluxQLArithType.text/3`, consolidated `nested_argument?/1`, `inner_ok?/1`, `names/1`, `operand/1`, `absent_text?/2`, and `result/3` in `InfluxQLExpr`, removed the redundant `constant?/1` helper and unified `:unsigned` column handling in `InfluxQLNested`, simplified `read/4` and `pass_condition/3` in `InfluxQLParens` and `divide/2` in `InfluxQLTransform`, combined `verdict/1` clauses in `SQLBatch`, unified `placeholders/1` and `bind_time_comparison/3` in `SQLBind`, consolidated `typed?/1` in `SQLCastType`, `family/1` and `cast/3` in `SQLCoerce`, and `family/1`, `single_type/1`, and pairwise `fold/2` in `SQLCommonType`, simplified `both/2` and `to_nanoseconds/1` in `SQLCondition`, `own_cause/1` and `pad_match/1` in `SQLDmlItem`, `base/2` in `SQLDmlType`, `children/1`, `columns/1`, and `render_leaf/3` in `SQLExpr`, `node_type/4` in `SQLExprType`, `compute/2` in `SQLFunctions`, and `native_plain/1` in `SQLNativeType`, removed the duplicate `ordered` check in `SQLNullType.duration_misuse?/1`, combined unary `:neg`/`:pos` clauses in `SQLPlanItems`, simplified `nothing_read?/1`, `merge/2`, and `equality_columns/1` in `SQLPrune`, `skip_quantity/1` in `SQLRewrite`, `conjoin/3` and `disjoin/2` in `SQLSimplify`, `resolve/1` via `tails/2` in `SQLTable`, `zone/1` in `SQLTime`, and `"("` scanning in `SQLWhere.scan_where/2`, unified `resolve_timeout/2` and `resolve_pool_timeout/2` via `resolve_opt/4` and simplified `auth_headers/1`, `valid_timeout_opt?/1`, and `valid_boolean_opt?/1` in `Client.HTTP.Request` and `Flight.Client`, combined empty-buffer guards in `Flight.Reader`, simplified `blank_row?/1` and integer `cast/3` in `Query.ResponseParser`, and merged retryable HTTP status guards in `Write.BatchWriter.classify/1`.

## [0.1.64] - 2026-11-09

### Fixed
- **`Client.Local.InfluxQLPlan` falsely rejected plain field expressions and math calls beside a lone selector (`SELECT max(v), abs(v) FROM m`, `SELECT -v, percentile(v, 50) FROM m`) and skipped negated function calls over a lone selector.**
  `InfluxQLPlan.lone_selector_expression/2` previously inspected the first `{:expr, ast, alias}` item in the select list regardless of whether that expression contained the selector, causing queries like `SELECT max(v), abs(v) FROM m` and `SELECT -v, percentile(v, 50) FROM m` to fail with `"unsupported InfluxQL (a function over a selector in that shape)"` or `"unsupported InfluxQL (arithmetic on percentile())"`. It now checks only expression items that contain an aggregate (`InfluxQLExpr.aggregates(ast) != []`), allowing plain field expressions and math calls after a lone selector to execute with full engine fidelity, and `selector_in/2` now recurses through `{:neg, operand}` so negated function calls over a lone selector (`SELECT -abs(max(v)) FROM m`) produce the engine's `"unexpected selector function"` error.
- **`Client.Local.SQLSelect` falsely rejected `AVG("time")` / `AVG((time))` with a `Client.Local:` refusal instead of DataFusion's planning error, and falsely rejected `AVG(time)` over a CTE with a numeric `time` column.**
  Removed syntax-time `time_aggregate_error/1` and `check_time_argument/3` from `SQLSelect` so all aggregate type checks over `time` go through `SQLPlan.check_aggregate/3` against the resolved relation schema, returning DataFusion's exact planning error when `time` is `Timestamp(ns)` (including quoted `"time"` and parenthesized `(time)`) and succeeding when a CTE defines a numeric `time` column.

### Changed
- **Removed unreachable clauses and duplicate helpers across `Client.Local` (`InfluxQLArgs`, `InfluxQLArithmetic`, `InfluxQLBlanks`, `InfluxQLBuckets`, `InfluxQLCheck`, `InfluxQLDepth`, `InfluxQLExpr`, `InfluxQLGroup`, `InfluxQLPlan`, `InfluxQLProjection`, `InfluxQLQuery`, `InfluxQLRegex`, `InfluxQLRun`, `InfluxQLShowCondition`, `InfluxQLShowParser`, `InfluxQLShowText`, `InfluxQLSql`, `InfluxQLText`, `InfluxQLTime`, `InfluxQLTimeComparand`, `InfluxQLTimeExpr`, `InfluxQLTokens`, `InfluxQLTyped`, `InfluxQLWhere`, `InfluxQLWhereArith`, `InfluxQLWild`, `LineProtocolScanner`, `SQLAggType`, `SQLAggregate`, `SQLBatch`, `SQLBounds`, `SQLBoundsExpr`, `SQLCast`, `SQLClauses`, `SQLContradict`, `SQLDdl`, `SQLDmlExpr`, `SQLDmlInsert`, `SQLDmlName`, `SQLDmlOperand`, `SQLDmlPlan`, `SQLEval`, `SQLExpr`, `SQLExprCheck`, `SQLPlan`, `SQLPredicate`, `SQLQuery`, `SQLRustRegex`, `SQLScalarCheck`, `SQLSchema`, `SQLSelect`, `SQLStatement`, `SQLSyntax`, and `SQLTokenizer`).**
  Replaced `InfluxQLArithmetic.fraction/1`, `InfluxQLSql.token_sql({:number, ...})`, and `InfluxQLTyped.Constants.number_text/1` with `InfluxQLText.leading_zero/1` and inlined `division_kind/2` into `InfluxQLArithmetic.kind/1`, delegated `InfluxQLArgs.read/2` to `call/3` and consolidated `signed_operand/3`, `classify_symbol/1`, and `primary/5`, unified `first_glue/2` and simplified `by_glue/5` in `InfluxQLBlanks`, unified quote and regex delimiter skipping in `InfluxQLDepth.operand/4`, inlined `time_ref?/1` into `InfluxQLProjection.time_expr?/1` and consolidated `InfluxQLTyped.decide/2`, simplified `name/1`, `incompatible/3`, `result/3`, and `value/3` in `InfluxQLExpr`, simplified `backtrack/3` and `option/1` / `option_atom/1` in `InfluxQLGroup`, simplified `unescape/2` and `scan_refuse/1` in `InfluxQLRegex`, extracted `expected_close/1` in `InfluxQLShowCondition`, collapsed duplicate fallback clauses in `InfluxQLShowParser.kind/2`, delegated `InfluxQLShowText.skip_ws/2` to `InfluxQLLex.skip_blanks/2`, extracted `InfluxQLText.quote_ident/1` for reuse by `InfluxQLText.quoted_if_needed/1` and `InfluxQLWild.call_item_of/4`, unified `offset/1` in `InfluxQLTime`, simplified `number/3`, `leaf/2`, and `combine/4` in `InfluxQLTimeComparand` and `unary/2` in `InfluxQLTimeExpr`, delegated `negated?/1` to `unary_sign?/1` and unified `take_regex/2` and `take_until/3` byte scanning in `InfluxQLTokens`, removed unreachable `unknown_call?/1` in `InfluxQLWild`, removed duplicate `split_error/4` evaluation in `InfluxQLQuery.tagless_where/1`, simplified `epoch_time/1` and `line/4` in `InfluxQLBuckets`, removed unreachable `engine_rank/1` and `blanks?/3` clauses in `InfluxQLCheck`, simplified `negated_time/2` in `InfluxQLWhere` and `clash?/3` and `check_coercion/3` in `InfluxQLWhereArith`, simplified `echoed_error/2` and `split_from/3` in `LineProtocolScanner`, consolidated `result/3` and `argument/1` in `SQLAggType`, `safe_beside_literal?/1` and `zero/1` in `SQLAggregate`, and `fails_on?/2` and `can_fail?/1` in `SQLBatch`, inlined `parse_single_column/2` and removed `call_argument/1` in `SQLSelect`, simplified `expr_token/1`, `number/2`, `parse_concat/1`, and `parse_word/3` in `SQLExpr`, consolidated `check/4` and inlined `concat_type/2` and `logical_type/2` into `raw_type/2` in `SQLExprCheck`, removed the redundant `else nil -> nil` block in `SQLEval.eval_predicate/2`, deduplicated `mixed_empty?/2` between `SQLBounds.analyse/1` and `SQLBounds.failure/3`, simplified `uncast/3` and extracted `typed_values/2` in `SQLBoundsExpr`, simplified `order_term/2` and `tuple?/1` in `SQLClauses`, simplified `operand_key/1` and `key(:f64, ...)` in `SQLContradict`, simplified `msck/1`, `bare_name/1`, and `cascade_end?/1` in `SQLDdl`, shared `SQLDmlName.part/2`, `SQLDmlName.quote_always/1`, and `SQLDmlName.edit_distance/2` across `SQLDmlInsert.listed/2`, `SQLDmlPlan.from/1`, and `SQLSchema.close?/3`, simplified `operator/1`, `apply_infix/4`, `prefix/1`, and `direction_words/1` in `SQLDmlExpr`, extracted `param_peer/2` and consolidated `reachable/2`, `predicate_type/2`, `plan_top/2`, `lower/2`, `exotic_nested?/2`, `type_of/2`, and `call_type/3` in `SQLDmlOperand`, consolidated `plan_gates/2`, `item_fields/1`, `check_item/4`, `check_where_item/3`, `check_arithmetic/6`, and `arithmetic_typed/3` in `SQLPlan`, consolidated `expression_predicate/1` and placeholder `value_comparison/4` branches in `SQLPredicate`, inlined `written_syntax/1` in `SQLQuery`, extracted `@incomplete_escape` and dropped unused parameters in `unicode/2` and `property/3` in `SQLRustRegex`, consolidated `text_problem/2`, `word/2`, `cut/2`, and `@bug` in `SQLScalarCheck`, inlined `printed/2` and combined `expr_fields/1` in `SQLSchema`, simplified `attached/2`, `merged/2`, and `number/1` in `SQLStatement`, extracted `subexpr/2` and `is_statement_end/1` and consolidated `into_verdict/1`, `group_by/1`, `fetch_quantity/1`, and `NOT SIMILAR` handling in `SQLSyntax`, consolidated quote tokenization in `SQLTokenizer`, removed unreachable `aggregating_expression?/1` and duplicate `length(multis) > 1` checks in `InfluxQLPlan` (already handled earlier in `item_errors/5` and `multi_rules/1`), simplified `column_type/4`, `expression_row/3`, and `mark_bucket/1` in `InfluxQLRun`, and removed the unreachable `to_string_value/1` fallback clause in `SQLCast`.

## [0.1.63] - 2026-11-05

### Fixed
- **`Client.Local.SQLTime` and `Client.Local.SQLPredicate` wrapped unsupported `time` comparand refusals inside `{:invalid_time, error}` in `BETWEEN` and `IN` predicates instead of returning the `Client.Local:` refusal.**
  `SQLTime.bound/1` now preserves `{:error, refusal}` for unsupported `time` comparands (such as identifiers or unmodelled expressions) while keeping `{:ok, {:invalid_time, error}}` for unreadable string literals, and `SQLPredicate.parse_between/4` and `SQLPredicate.parse_time_set/1` propagate `{:error, refusal}` immediately instead of misreporting unsupported comparands alongside numeric bounds as `"Utf8"` type-coercion errors.
- **`Client.Local.SQLEval` raised `CaseClauseError` or false timestamp parse errors when `IS [NOT] DISTINCT FROM` compared a string literal against a CTE column named `time` of type `Utf8`.**
  `SQLEval.eval_boolean/2` now dispatches to nanosecond `time_distinct/2` only when `point.timestamp` is an integer (`Timestamp(ns)`), falling through to standard value comparison when a CTE defines a non-timestamp column named `time`.

### Changed
- **Removed unreachable clauses, unused options, and duplicate symmetric branches across `Client.Local` (`SQLMask`, `InfluxQLText`, `SQLPlanItems`, `SQLPredicate`, `SQLNumber`, `InfluxQLArithType`, `InfluxQLArithmetic`, `InfluxQLTimeComparand`, `SQLConstantCall`, `SQLScalarCheck`, `SQLScalar`, `SQLAggType`, `SQLRange`, `SQLRewrite`, `InfluxQLWild`, `InfluxQLWalk`, and `InfluxQLTyped.Constants`).**
  Removed the unused `:lenient` option from `SQLMask` and `InfluxQLText.mask_literals/1`, removed `:cmp` from the 3-tuple `planner_typed?/1` guard in `SQLPlanItems`, unified `parse_value_set/1` and `parse_time_set/1` via `map_comparands/2` in `SQLPredicate`, consolidated symmetric type and special-float clauses in `SQLNumber` and `InfluxQLArithmetic.common_kind/2`, simplified `both_pending/3` in `InfluxQLArithType` and inlined `starts_with_group?/1` in `InfluxQLTimeComparand`, removed unreachable `:ok` and refusal branches in `SQLConstantCall.check/3`, removed the dead `constant/3` and `native/1` helpers in `SQLScalarCheck` (delegating to `SQLNativeType.native/1`), removed unreachable `:greatest`/`:least` and `{:u, _}` clauses in `SQLScalar.type_of/2` and `SQLScalar.integer/1`, simplified `result/3` and `kept/2` in `SQLAggType`, `observe_field/4` in `SQLRange`, and `select_list?/1`, `clause?/1`, and `skip_only/1` in `SQLRewrite`, removed the unreachable `_other` branch in `InfluxQLWild.grouped/2`, and made `leaf/2` an optional callback on `InfluxQLWalk` so `InfluxQLTyped.Constants` no longer defines an unreachable `leaf/2`.

## [0.1.62] - 2026-11-04

### Changed
- **Removed unreachable clauses, unused default arguments, and dead helpers across `Client.Local` (`Writes`, `SQLGrouping`, `SQLSchema`, `SQLSimplify`, `SQLPrune`, `SQLGrant`, `SQLFunctions`, `SQLContradict`, `InfluxQLProjection`, `InfluxQLTime`, `InfluxQLWhere`, `SQLPlan`, `SQLTime`, `SQLBind`, `SQLAggType`, `SQLPredicate`, and `Flux`).**
  Dropped unused default arguments in `Writes.write/3` and `SQLSimplify.empty?/2`, removed unreachable `check/2` and `check_select/1` `nil` clauses and consolidated `aggregate_term/2` in `SQLGrouping`, removed the redundant `{:agg_ref, _}` clause in `SQLSchema.expr_fields/1`, removed unreachable `verdict/4`, `sort_refs/1`, `tests?/2`, `dotted/1`, `identifier_error/1`, `square_and_multiply/3`, `having_nodes/2`, `listed_key/1`, and `first?/3` clauses across `SQLPrune`, `SQLSimplify`, `SQLGrant`, `SQLFunctions`, and `SQLContradict`, removed unreachable `opaque/2`, `renamed/3`, `grouped_error/1`, `check_times/3`, and `tokens_of/1` clauses across `InfluxQLProjection`, `InfluxQLTime`, and `InfluxQLWhere`, removed the unreachable `having_tree/1` and `node_tree/1` helpers in `SQLPlan` (since `SQLAggExpr.having/4` always populates `having.tree`), simplified `object_error/1`, `bad_name/1`, `after_object/2`, and `after_direction/2` in `SQLGrant`, removed unreachable `{:param, name, :left}` clauses from `SQLTime.param_bound?/1` and `SQLBind.resolve_time/2`, simplified `kept/2` in `SQLAggType` and `constant_value/1` in `SQLPredicate`, and consolidated duplicate type-guarded comparison clauses in `Flux.same_type?/3` and `Flux.matches?/3`.

## [0.1.61] - 2026-11-03

### Changed
- **Removed unreachable clauses, duplicated expression-field walkers, and unused default arguments across `Client.Local` (`SQLSchema`, `SQLPlan`, `SQLBounds`, `SQLExecutor`, `SQLQuery`, `SQLDistinctOn`, `SQLDml`, `SQLDdl`, `SQLNumber`, `InfluxQLShow`, `LineProtocolTime`, `SQLNativeType`, `InfluxQLSql`, `SQLTokenizer`, `SQLRewrite`, `SQLScalarCheck`, and `SQLCast`).**
  Moved `SQLPlan`-only plan-item clauses out of `SQLSchema.expr_fields/1` into `SQLPlan.item_fields/1` and removed the 13 duplicated/unreachable plan-item clauses and `operand_exprs/1` from `SQLSchema`, removed the unreachable `check_order_available/2` (`distinct_on != nil`) clause in `SQLSchema`, combined `check_order/2` clauses in `SQLDistinctOn`, removed unreachable `kind_of/1`, `single_statement/1`, `classify(:many)`, `attach/1`, `minimum(:uint64)`, and `mentions_time?(nil)` clauses in `SQLDml`, `SQLDdl`, `SQLNumber`, and `InfluxQLShow`, combined `nil` and `""` timestamp clauses and replaced the unreachable `:nanosecond` / `:auto` fallback in `LineProtocolTime.precision_name/1` with `Map.fetch!/2`, simplified selector struct pattern matches in `SQLNativeType.native_struct/1` and `SQLScalarCheck.printed/1`, removed unreachable `token_sql({:regex, ...})`, `to_decimal({:dec, ...})`, and `tokenize/4` / `placeholder/4` / `dollar_string/1` fallback clauses in `InfluxQLSql`, `SQLCast`, and `SQLTokenizer`, simplified `digit_next?/1` and `drop_space/2` in `SQLTokenizer` and `SQLRewrite`, and dropped unused default arguments in `SQLSchema.check/3`, `SQLBounds.check/3`, `SQLExecutor.run/4`, `SQLQuery.query_sql/3`, `SQLQuery.query_sql_stream/3`, `SQLQuery.execute_sql/3`, and `SQLScalarCheck.check/4`.

## [0.1.60] - 2026-11-02

### Changed
- **Consolidated 64-bit integer bounds, two's-complement wrapping, and Arrow integer literal typing into `Client.Local.SQLLimits`, and pruned dead map keys, unreachable clauses, and module-internal `def` functions across `Client.Local`.**
  Added `SQLLimits.integer_type/1` (`"Int64"`, `"UInt64"`, or `"Float64"`) and replaced duplicate 64-bit wrapping, range guards, and literal type classifiers across `Flux`, `InfluxQLArithmetic`, `InfluxQLExpr`, `InfluxQLShow`, `InfluxQLShowClauses`, `InfluxQLTyped`, `SQLClauses`, `SQLContradict`, `SQLDmlInsert`, `SQLDmlItem`, `SQLDmlOperand`, `SQLExprCheck`, `SQLInterval`, `SQLPlan`, `SQLSelect`, and `SQLTime` with `SQLLimits` macros and helpers. Simplified duplicate/unreachable clauses in `InfluxQLBuckets`, `InfluxQLExpr`, `InfluxQLKernel`, `SQLBatch`, `SQLMask`, `SQLNamedArg`, `SQLStatement`, and `SQLWhere`, removed the unused `:soffset` entry in `InfluxQLError`, `InfluxQLAggregate.function?/1`, `SQLSelect.parse_list/2`, `SQLWhere.nodes/1`, and `SQLWhere.tree/1`, and converted module-internal functions in `InfluxQLError`, `InfluxQLExpr`, `InfluxQLNames`, `InfluxQLNested`, `InfluxQLRun`, `InfluxQLSql`, `SQLAggExpr`, `SQLAggregate`, `SQLBatch`, `SQLDmlExpr`, `SQLDmlOperand`, `SQLExprType`, `SQLGrant`, `SQLInformation`, and `SQLWhere` from `def` to `defp`.

## [0.1.59] - 2026-10-31

### Fixed
- **`Client.Local.InfluxQLWild` and `Client.Local.InfluxQLRun` mishandled wildcard function expansion on field names containing `"` or `\` and multi-column `top(time, ...)` / `bottom(time, ...)` chronological ordering.**
  `InfluxQLWild.call_item_of/4` now escapes `\` and `"` in field names before re-parsing expanded function calls (`abs(*)`, `cumulative_sum(*)`, `top(*, N)`, etc.) via `InfluxQLExpr.parse/1`, preventing false `"unsupported InfluxQL"` errors when a measurement has quoted or backslash-containing field names. `InfluxQLRun.choose/5`, `InfluxQLRun.better?/3`, and `InfluxQLRun.orderable?/1` now treat `%DateTime{}` values as orderable and compare them by nanosecond Unix timestamp (`DateTime.to_unix(dt, :nanosecond)`) instead of Elixir structural map comparison so multi-column `SELECT top(time, N), v` and `SELECT bottom(time, N), v` queries (with or without tag arguments) order points chronologically.

## [0.1.58] - 2026-10-29

### Fixed
- **`Client.Local.SQLPlan`, `Client.Local.SQLCompare`, `Client.Local.SQLExecutor`, `Client.Local.SQLCast`, and `Client.Local.InfluxQLBuckets` mishandled `%DateTime{}` and selector struct typing, `%DateTime{}` comparisons and `SELECT DISTINCT` ordering, `SQLCast.fold/2` error formatting, and invalid `:local_influxql_max_rows` config.**
  `SQLPlan.arrow_type/1` now types `%DateTime{}` values as `"Timestamp(ns)"` and unsubscripted selector results (`%{"value" => value, "time" => %DateTime{}}`) as `Struct("value": <type>, "time": Timestamp(ns))` instead of falling through to `"Utf8"`, and `SQLPlan.boolean_comparison/4` now checks timestamp string literals on the left-hand side of comparisons against `Timestamp(ns)` expressions. `SQLCompare.compare/3` now compares `%DateTime{}` values chronologically via `DateTime.compare/2` (instead of Elixir structural map comparison, which compares `:day` before `:month`) and parses string comparands against `%DateTime{}` values via `SQLTime.timestamp_ns/1`. `SQLExecutor` now sorts `SELECT DISTINCT` rows via `SQLSort.sort_by_keys/2` instead of `Enum.sort_by/2` when `ORDER BY` is omitted. `SQLCast.fold/2` and `SQLCast.convert/2` now format `%DateTime{}` and boolean values in `shown/1` and guard unknown target types without raising `FunctionClauseError`. `InfluxQLBuckets.max_rows/0` now falls back to `2_000_000` when `:local_influxql_max_rows` is `nil` or not a positive integer.

## [0.1.57] - 2026-10-28

### Fixed
- **`Client.HTTP.Buckets.create/3`, `Client.HTTP.Request`, `ConnectionSupervisor.start_link/1`, `Flight.Client`, `Client.Options`, `Client.QueryParams`, and `Client.Local` SQL helpers mishandled per-call timeouts on org lookup, unredacted tokens on missing `:name`, or non-keyword/non-map inputs.**
  `Client.HTTP.Buckets.create/3` and `Client.HTTP.Request.get/4` now forward per-call `opts` (`:timeout`, `:pool_timeout`) to the `GET /api/v2/orgs` request when resolving an organization name to an ID, instead of ignoring per-call timeouts on the org lookup leg. `ConnectionSupervisor.start_link/1` now redacts `:token` via `Secret.redact/1` when returning `{:error, {:invalid_options, config}}` on a missing or invalid `:name`. `Flight.Client.collect_stream/1` now returns `{:error, {:unexpected_stream_item, item}}` on malformed stream elements instead of raising `FunctionClauseError`, and `Flight.Client.resolve_connect_timeout/1`, `Client.HTTP.Request.resolve_timeout/2`, `Client.HTTP.Request.resolve_pool_timeout/2`, `Client.Options.database/1`, `Client.QueryParams.engine_values/1`, and `Client.Local` SQL helpers (`SQLCoerce`, `SQLDml`, `SQLExecutor`, `SQLNullType`, `SQLSchema`, and `SQLTyping`) now guard argument shapes cleanly without raising `KeyError` or emitting Elixir 1.18+ runtime map-dot warnings.
- **`QueryParams`, `ConnectionSupervisor`, `ConnectionSupervisor.Registration`, and `Client.Local` helpers raised on direct `%Decimal{}` / unencodable values, non-atom connection names, stray messages, or non-UTF-8 / unterminated string inputs.**
  `QueryParams.problem/1` and `QueryParams.engine_values/1` now encode `%Decimal{}` and arbitrary terms through `encode_json/1` so direct `Decimal` values (`NaN`, `Infinity`, `1e400`, or finite numbers) and non-UTF-8 binaries never raise `Jason.EncodeError` or misclassify `Decimal` structs as strings. `ConnectionSupervisor.finch_name/1`, `ConnectionSupervisor.batch_writer_name/1`, and `ConnectionSupervisor.Registration.process_name/1` now guard that `name` is a non-boolean, non-`nil` atom, and `ConnectionSupervisor.Registration` implements `handle_info/2` so stray messages do not log OTP warnings or crash the registration process. `Client.Local` internal helpers (`Retention`, `InfluxQLError`, `InfluxQLText`, `SQLLexer`, `SQLIdentifiers`, `SQLMask`, `SQLTokenizer`, `SQLStatement`, `SQLLiteral`, `SQLRewrite`, `SQLShow`, `SQLTime`, `SQLDistinctOn`, `SQLLimit`, `SQLClauses`, `SQLSelect`, and `SQLAggExpr`) now handle non-UTF-8 binaries and unterminated string literals without raising when called directly.

## [0.1.56] - 2026-10-27

### Fixed
- **`Client.Local.SQLQuery`, `Client.Local.SQLParser`, `Client.Local.SQLWhere`, `Client.Local.SQLPredicate`, `Client.Local.SQLExpr`, and `Client.Local.InfluxQLTokens` mishandled unsupported `DELETE` clauses on `:v3_enterprise` and direct non-UTF-8 helper calls.**
  `Client.Local.SQLQuery` now surfaces `SQLDml`'s planning errors for `USING`, `RETURNING`, `ORDER BY`, and `LIMIT` clauses on `:v3_enterprise` `DELETE` statements instead of ignoring them and deleting rows, and `SQLParser.parse_where/1` now uses `SQLWhere.only/1` so trailing clauses or non-`WHERE` text after `DELETE FROM <table>` are rejected instead of stripped or treated as an empty filter. `SQLWhere.nodes/1`, `SQLWhere.only/1`, `SQLWhere.parsed/1`, `SQLWhere.tree/1`, `SQLPredicate.parse/1`, `SQLExpr.parse/1`, `SQLExpr.parse_arithmetic/1`, and `InfluxQLTokens.take_until/3` now handle non-UTF-8 binaries without raising.
- **`Client.Local.SQLStatement`, `Client.Local.SQLTokenizer`, `Client.Local.InfluxQLParser`, and `Client.Local.InfluxQLShowParser` mishandled non-UTF-8 byte sequences in leading SQL comments or direct parser calls.**
  `SQLStatement.parser_error/3`, `SQLStatement.bare_error/2`, and `SQLTokenizer.scan/2` now check `String.valid?(sql)` on the full SQL input instead of only the post-comment substring so non-UTF-8 bytes inside leading `--` or `/* ... */` comments preserve `SQLLexer.scrub/1`'s `"Client.Local: the SQL text is not valid UTF-8"` refusal instead of returning a synthetic `ParserError`. `InfluxQLParser.parse/1` and `InfluxQLShowParser.parse/1` now validate `String.valid?/1` when called directly, returning `{:error, "the InfluxQL text is not valid UTF-8"}`.

## [0.1.55] - 2026-10-26

### Fixed
- **`ConnectionSupervisor`, `Connection`, `Config`, and `Write.BatchWriter` mishandled non-connection atoms (`nil`, `true`, `false`), invalid `:pool_size` values under `Client.Local`, and invalid `:precision` options when encoding `Point` structs.**
  `ConnectionSupervisor` now falls back to `pool_size: 10` when `:pool_size` is `nil` or non-positive under `Client.Local` instead of crashing `Finch.start_link/1`. `Connection` now excludes `nil`, `true`, and `false` from `put/2`, `get/1`, `delete/1`, and `finch_name/1`, and returns `{:error, :not_found}`, `:ok`, or raises a descriptive `ArgumentError` from `get/1`, `delete/1`, and `fetch!/1` on non-connection terms instead of `FunctionClauseError`. `Config.validate/1` now rejects boolean `:finch_name` values and `nil`/boolean `:name` values. `Write.BatchWriter` now strips the internal `:api_version` option when `LineProtocol.encode/2` returns `{:error, {:invalid_options, ...}}` for `Point` payloads.
- **`Admin.TokenRequest`, `Client.Local.Admin`, `Client.HTTP`, `Client.HTTP.Buckets`, `Client.HTTP.Request`, and `Query.ResponseParser` raised or accepted malformed shapes on boundary inputs.**
  `Admin.TokenRequest` now rejects improper lists in `:permissions` (e.g. `["db:x:read" | "tail"]`)
  with `{:error, {:invalid_permission, permissions}}` instead of raising `FunctionClauseError` in
  `Enum.reduce_while/3`. `Client.Local.Admin` and `Client.HTTP.Request.json_body/1` now catch
  `Jason.DecodeError` and `ArgumentError` on malformed `Jason.Fragment` payloads in `retention:`
  and `expiry_secs:`, returning `{:error, {:unencodable_body, reason}}`. `Client.HTTP.create_token/3`
  and `Client.HTTP.Buckets.list/1` now reject non-object token responses and non-map bucket entries
  with `{:error, {:unexpected_response, body}}`, and `Client.HTTP.Buckets` requires non-empty binary
  `"id"` values when resolving org and bucket IDs. `Query.ResponseParser.coerce_types/1` now guards
  `not is_struct(row)` so structs and non-maps are returned unchanged instead of raising
  `Protocol.UndefinedError`.
- **`Client.impl/0`, `Flight.Reader`, and `Client.Local.SQLQuery` mishandled non-module `:client` application env, childless list schemas, and quoted/semicolon-terminated `DELETE FROM` targets.**
  `Client.impl/0` now falls back to `InfluxElixir.Client.HTTP` when `:client` in application env is `nil`, a boolean, or a non-atom instead of returning a non-module value and raising `UndefinedFunctionError`. `Flight.Reader` now guards list child decoding via `decode_child/3` so a malformed `List`, `LargeList`, or `FixedSizeList` schema with no child fields decodes an empty item list instead of raising `ArgumentError` in `hd([])`. `Client.Local.SQLQuery` now strips trailing semicolons before matching `DELETE FROM` targets and unescapes doubled quotes (`""` -> `"`) in quoted table identifiers on `:v3_enterprise`.
- **`Write.BatchWriter`, `Client.Local.Flux`, `Client.Local.LineProtocolV3`, `Client.Local.LineProtocolError`, and `Client.Local.Writes` raised on invalid `:name` options or non-UTF-8 byte sequences.**
  `Write.BatchWriter` now validates `:name` in `@options_schema` via `validate_name/1` so non-`GenServer.name()` values (`true`, `false`, strings, integers, or malformed `:via` tuples) return `{:error, %NimbleOptions.ValidationError{key: :name}}` instead of raising `ArgumentError` in `GenServer.start_link/3`. `Client.Local.Flux.parse/2` now checks `String.valid?/1` directly and scans pipeline/argument delimiters byte-wise in `do_split/6` so invalid UTF-8 returns `{:error, "Client.Local: the Flux text is not valid UTF-8"}` instead of raising `MatchError`. `Client.Local.LineProtocolV3.excerpt/3` and `Client.Local.LineProtocolError.boundary/2` now handle arbitrary non-UTF-8 byte sequences without raising `FunctionClauseError` or `ArgumentError`, and `Client.Local.Writes` replaces invalid UTF-8 bytes with U+FFFD before JSON-encoding `:v2` parse, conflict, and retention error messages.


## [0.1.54] - 2026-10-23

### Fixed
- **`QueryParams`, `Client.Local.Flux`, and `Client.Local.SQLQuery` mishandled raw `Jason.Fragment` params, nanosecond RFC3339 `range()` bounds, and cross-delegated `format:` options.**
  `QueryParams.normalize/1` now rejects caller-supplied `%Jason.Fragment{}` values with
  `{:error, {:invalid_param, name, :unsupported_type}}` instead of letting unvalidated fragments
  through to `problem/1` or `engine_values/1` (and `number_text/1` handles empty binaries safely).
  `Client.Local.Flux` now preserves nanosecond fractional digits (7–9 digits) in RFC3339 `range()`
  bounds instead of truncating to microsecond precision via `DateTime`. `Client.Local.SQLQuery`
  now validates `format:` and `params:` with `Scope.query_format(opts)` before delegating non-query
  statements from `query_sql/3` to `execute_sql/3`, and strips `:format` when `execute_sql/3`
  delegates `SELECT` queries to `query_sql/3` (matching `Client.HTTP`).
- **`StreamError.exception/1`, `Flight.Client`, and `Write.Writer` raised or leaked internal options on boundary inputs.**
  `StreamError.exception/1` now handles binary messages (`raise InfluxElixir.StreamError, "..."`),
  explicit `:message` options, unknown `:kind` atoms, and non-keyword option terms without raising
  `FunctionClauseError`. `Flight.Client` now validates non-IPv6 hostnames with `Config.host/1` so
  malformed hosts containing whitespace, control characters, slashes, userinfo, queries, or
  fragments return `{:error, {:invalid_host, host}}` before attempting a gRPC connection.
  `Write.Writer.write/3` now preserves the caller's `opts` in `{:error, {:invalid_options, opts}}`
  when `Point` encoding rejects an invalid `:precision` instead of leaking internal `encode_opts`.

## [0.1.53] - 2026-10-22

### Fixed
- **`Flight.Reader`, `ConnectionSupervisor`, and `Supervisor` raised or allocated unboundedly on malformed views, decimal scales, and supervisor configs.**
  `Flight.Reader` now handles `nil` and negative lengths/offsets/indices in `BinaryView` and
  `Utf8View` cells without raising `FunctionClauseError` in `Base.encode16/2` or indexing from the
  end of variadic buffers, and refuses `Decimal` scales outside Arrow's `-76..76` precision range
  before allocating digits. `ConnectionSupervisor.Secret` and `InfluxElixir.Supervisor.init/1`
  guard `Options.keyword?/1` and proper list shapes so non-keyword configs never raise
  `FunctionClauseError`.
- **`Client.HTTP.Request`, `Client.Local`, `Write.Writer`, `Write.BatchWriter`, `Write.LineProtocol`, and `Flight.Reader` raised or silently accepted invalid option and message shapes.**
  `Client.HTTP.Request.options/1` and `Client.Local.Write.Writes` now validate that `:gzip` is a
  boolean, and `Client.Local` rejects explicit `accept_partial: nil` and `no_sync: nil` on v3
  with the engine's serde error (matching `Client.HTTP`). `Write.Writer` validates `:client` as a
  loaded client module (treating `client: nil` as `Client.impl()`) and forwards non-boolean
  `:gzip` values to the client for rejection. `Write.BatchWriter` validates `:client` at
  `start_link/1` and keeps `child_spec/1`'s `:shutdown` valid when given `nil` or invalid values.
  `Write.LineProtocol.encode/2` treats `api_version: nil` as `:v3`, and `Flight.Reader` returns
  structured errors on non-list or non-`FlightData` inputs and handles `data_body: nil` cleanly.

## [0.1.52] - 2026-10-21

### Fixed
- **`Float.parse/1` raised `ArgumentError` on >=309-digit integer strings in `SQLLiteral`, `SQLDmlItem`, `SQLContradict`, and `ResponseParser`.**
  `SQLLiteral` (`float_value/1`, `coerce/1`, `parse_float/1`), `SQLDmlItem.number/1`,
  `SQLContradict` (`texts?/2`, `textual?/2`), and `ResponseParser` (`:flux_csv` `"double"` cells)
  now rescue `ArgumentError` when `Float.parse/1` overflows `f64`, returning `:nonfinite`,
  `:unknown`, `false`, or the raw string instead of crashing.
- **`ResponseParser.parse/2`, `Point.new/3`, and `LineProtocol.encode/2` raised or accepted invalid inputs.**
  `ResponseParser.parse/2` now returns `{:error, {:invalid_body, body}}` when `body` is not a
  binary across all formats. `Point.new/3` guards `Options.keyword?(opts)` so non-keyword `opts`
  never raise `FunctionClauseError` and are rejected by `LineProtocol.encode/2` with
  `{:error, {:invalid_point, point}}`. `LineProtocol.encode/2` now rejects `precision: false` and
  `precision: true` with `{:error, {:invalid_options, opts}}`.
- **`Config.base_url/1`, `Client.HTTP`, `Client.HTTP.Request`, and `Client.HTTP.Buckets` could raise on non-text connection or `:org` fields.**
  `Config.base_url/1` now safely formats non-keyword options or non-text `:scheme`, `:host`, and
  `:port` values without raising. `Request.connection/1` validates `:api_version`, `:scheme`,
  `:host`, `:port`, and `:token`, `Client.HTTP.write/3` (`api_version: :v2`) and
  `Client.HTTP.Buckets` validate `:org` with `Request.url_values/1` and treat `org: nil` as `""`,
  and `Client.HTTP.Stream` drops two unreachable dead clauses.
- **`InfluxElixir`, `Flight.Client`, `Client.HTTP.Request`, and `Admin.TokenRequest` raised or coalesced `false` on boundary connection names, timeouts, and options.**
  `InfluxElixir.resolve_connection/1` now excludes `nil`, `true`, and `false` so facade calls return
  `{:error, {:invalid_connection, conn}}` instead of raising `ArgumentError`. `write_batched/3`,
  `flush/2`, and `stats/2` return `{:error, :no_batch_writer}` for non-name connections and validate
  `:sync` and `:timeout` without raising. `Flight.Client` and `Client.HTTP.Request` validate
  `:timeout`, `:pool_timeout`, `:connect_timeout`, and `:tls` with `nil`-only fallbacks, and
  `TokenRequest.build/2` guards `Options.keyword?(opts)`.

## [0.1.51] - 2026-10-20

### Fixed
- **`Client.HTTP`, `Flight.Client`, and `Writer` raised on non-keyword connections or invalid Flight ports.**
  `Client.HTTP` now checks `Options.keyword?(connection)` on every callback and returns
  `{:error, {:invalid_connection, connection}}` (or raises `InfluxElixir.StreamError` on
  enumeration for `query_sql_stream/3`). `Writer.write/3` rejects non-keyword list connections
  such as charlists or improper lists, and `Flight.Client.query/3` validates `is_map(connection)`,
  `Options.keyword?(opts)`, and `port in 1..65_535` (with `nil`-only fallback for `:flight_port`
  in `Client.HTTP`).
- **`TokenRequest.build/2` and `Client.Local.create_database/3` did not rescue `Jason.encode/1` raises.**
  Passing an improper list or a map with non-string/atom keys in `expiry_secs:` or `retention:`
  now returns `{:error, {:unencodable_body, message}}` instead of raising `FunctionClauseError` or
  `Protocol.UndefinedError`.
- **`Client.Local`, `BatchWriter`, and `ConnectionSupervisor` raised on malformed connections or non-keyword options.**
  `Client.Local` now validates `:profile`, `:org`, and `:database` in `live/2`, `supports?/2`,
  `stop/1`, and `init_connection/1`. `BatchWriter.start_link/1`, `BatchWriter.child_spec/1`, and
  `ConnectionSupervisor` guard against non-keyword `batch_writer:` options and boolean
  `:finch_name` values, and `Client.Local.SQLRewrite` drops the duplicate space after `SELECT ALL`.

## [0.1.50] - 2026-10-19

### Fixed
- **`database: false` fell back to the connection's default database.** `Client.HTTP` and
  `Client.Local` resolved `:database` with `Keyword.get(opts, :database) || ...`, so passing
  `database: false` on a connection with a configured `:database` silently used the connection's
  database instead of returning `{:error, %Error{reason: :invalid_database}}`. Only `nil` falls
  back to the connection's database now, and `Client.Local.query_influxql/3` validates
  `database:` even on `SHOW DATABASES` and before checking `format:`.
- **`format: false` fell back to `:json` on `Client.HTTP`, and `format: nil` was a 400 on
  `Client.Local`.** Both clients now default `:format` to `:json` only when `nil`, and refuse
  `format: false` as an unknown format (`400`).
- **An unencodable `:format` in `Client.HTTP` or `QueryParams.request_body/4` raised.** Passing
  a tuple, pid, improper list, or invalid UTF-8 binary as `format:` raised
  `Protocol.UndefinedError`, `ArgumentError`, or `Jason.EncodeError`. `Client.HTTP` now returns
  `{:error, %Error{reason: {:unencodable_body, ...}}}` and `QueryParams.request_body/4` converts
  only atoms with `Atom.to_string/1`.
- **`Client.Local.start/1` and `Point.new/3` replaced `false` with defaults via `||`.**
  `Client.Local.start(databases: false)` and `Client.Local.start(org: false)` now raise
  `ArgumentError`, and `Point.new("m", false)` or `Point.new("m", %{"v" => 1}, tags: false)`
  keeps `false` so `LineProtocol.encode/2` refuses the point with `{:error, {:invalid_point,
  point}}`.
- **Boolean `:name` and `:finch_name` values were accepted as process names.**
  `ConnectionSupervisor.start_link/1` now rejects `name: false` and `name: true` with
  `{:error, {:invalid_connection_name, ...}}`, and `Connection.finch_name/1` and
  `Client.HTTP.Request` ignore boolean atoms.

## [0.1.49] - 2026-10-19

### Fixed
- **`Client.Local` raised on a Flux float `sum()` or `mean()` past the float range.** Two
  `1.7e308` crashed the query. InfluxDB 2.7 adds the values in order, keeps an infinity once
  the running sum reaches it, and writes `+Inf` or `-Inf`, which the HTTP client reads as that
  text. The double now answers `"+Inf"` or `"-Inf"`.
- **`Client.Local` refused a Flux `_value` filter next to an unsigned field it does not
  reach.** `r._field == "n" and r._value > 0` was refused because the measurement also holds
  an unsigned `u`. 2.7 answers it, and so does the double now. A comparison that can reach
  the unsigned series is still refused.
- **A Flux tag named `table` or `result` was overwritten by the double.** 2.7 writes such a
  tag as a column of its own after the engine's columns, and the HTTP client keeps the later
  one. The double now does the same.
- **`Client.Local` took RFC3339 times Flux refuses.** `range(start: ...+0200)` and `...+02`
  were read through `DateTime.from_iso8601/1`. 2.7 refuses both, and the double now refuses
  them by name.
- **`Client.Local` raised on a Flux float literal past the float range.** A 400-digit
  `r._value > 1000…0.5` crashed the filter. 2.7 reads the literal as an infinity, which the
  BEAM has no float for, so the double now refuses the predicate by name.
- **`Client.Local` read `from(bucket: ...)` without its escapes.** `"a\\b"` named the bucket
  `a\\b`, where 2.7 reads `a\b`, as the double already did in filters and yields.
- **`add_connection/2` crashed on a config the client refused.** Under `Client.HTTP`, an
  unknown option such as `default_database:` raised `NimbleOptions.ValidationError` inside the
  connection supervisor's `init/1`. The caller got the exception wrapped with a stacktrace,
  and a crash report was logged. `Client.Local` did the same with its `ArgumentError`. Both are now `{:error, {reason, child}}` with
  nothing started, and `ConnectionSupervisor.start_link/1` returns `{:error, reason}`.
- **A `:token` that is not a string was printed in a failed start.** Only a string token was
  hidden in the child spec, and NimbleOptions printed a refused value in its error. A
  charlist token was in both. The token is now hidden whatever its type, and its error
  names no value.
- **Two connections could not start when their names derived the same process name.** The
  supervisor of a connection was `influx_elixir_conn_<name>`, and the pool of another
  `influx_elixir_<name>_finch`, so `:a_finch` and `:conn_a` collided. The supervisor is now
  `influx_elixir_<name>_supervisor`.
- **`LineProtocol.encode/2` wrote a measurement that the server renames.** InfluxDB 3 Core
  3.10.1 and InfluxDB 2.7 both strip a leading tab from a measurement, and 2.7 strips a
  leading NUL too: `"\tcpu"` was stored as `cpu`, with a 204. A measurement starting with a
  tab, or with NUL for `api_version: :v2`, is now `{:invalid_measurement, name}`.
- **`LineProtocol.encode/2` with `precision: :auto` wrote a `DateTime` near 1970 that the
  server misreads.** `auto` reads a number under 5e15 as seconds, milliseconds or
  microseconds, so `~U[1970-01-01 00:00:01Z]` was stored as 2001-09-09. Such a `DateTime` is
  now written in seconds when it is whole seconds, and is `{:invalid_timestamp, datetime}`
  otherwise.
- **`Client.Local` raised on an InfluxDB 2 write of a number too large for a float.**
  `m v=` and 400 digits crashed the write. InfluxDB 2.7 answers `invalid float`, and now
  the double does too.
- **`Client.Local` stamped an untimed line in nanoseconds whatever the precision.** Both
  engines cut the time of the write to the write's precision, so with `precision: :second` an
  untimed point has whole seconds. The double now does the same.
- **`Client.Local` cut its line-protocol error texts by grapheme.** InfluxDB 3 echoes the
  first 20 bytes of a line, backing off to the start of a character. It quotes 10 code
  points of the rest, and an `e` with a combining accent is two of them. The double now
  cuts the same way.
- **`Client.Local` stored an InfluxDB 3 line whose measurement starts with NUL.** Core
  ends a measurement at a NUL: `\0x v=1` is `Invalid measurement was provided`, and `x\0y v=1`
  wants a space after `x`. The double now answers both the same.
- **A Flux `dateTime` column was a `DateTime` only under a time name.** `ResponseParser`
  decoded `_time`, `_start`, `_stop` and `time`, so `map(fn: (r) => ({r with t: r._time}))`
  returned `t` as a string, though InfluxDB 2.7 types it `dateTime:RFC3339`. A `dateTime`
  column is now a `DateTime` whatever its name.
- **InfluxDB 3's `format: :csv` lost the `\r` of a value's `\r\n`.** The parser turned every
  `\r\n` in a CSV value into `\n`, which undoes InfluxDB 2's CSV writer. Core 3.10.1 sends
  a value's text as it is, so `"a\r\nb"` came back as `"a\nb"`. Only Flux CSV is rewritten
  now.
- **A JSONL body with a CRLF blank line was a parse error.** `ResponseParser.parse(body,
  :jsonl)` read the line's `\r` as JSON. It now skips a line of only whitespace, as the
  streaming path already did.
- **`Client.Local` printed a token expiry that InfluxDB 3 does not.** Core 3.10.1 gives
  `"expiry": null` for an expiry past `+262142-12-31T23:59:59.999Z`, the end of its calendar,
  and that covers every `expiry_secs` up to 2^64 - 1. It signs a year past 9999
  (`+10056-…`). The double now does both. It also accepts no integer past u64, which Core
  reads as a float and refuses.
- **`Client.Local` named a JSON value of the wrong type unlike InfluxDB 3.** This applied to
  `retention:` on a database and `expiry_secs:` on a token. The double now reads the value
  as the JSON the request carries, as Core 3.10.1 does:
  - a list is `invalid type: sequence` and a map is `invalid type: map`, refused at the
    byte before the value starts;
  - a float is printed as Rust prints one (`1e+20`, `1.8446744073709552e+19`);
  - an integer outside i64 and u64 is a float, and one past every float is `number out of
    range`;
  - an atom is the string it is sent as.

  A retention that no JSON can hold is now `{:unencodable_body, message}`, as `Client.HTTP`
  answers it.
- **`Client.Local` created a v2 bucket for `retention: false`.** It read `false` as no
  retention. InfluxDB 2.7 answers `everySeconds: false` with a 400, and the double now
  refuses it as it refuses any other value that is not an integer.
- **A streaming query called a caller's error a transport error.** Options that are not a
  keyword list, a parameter JSON cannot carry, unencodable text, and a keyword connection
  without a pool name were all raised as `StreamError` `kind: :transport`, on both clients.
  They are now `kind: :invalid_request`, with `reason` holding the error `query_sql/3`
  returns for the same call. `:transport` is left for Finch and Mint failures.
- **Flight read a decimal's float by rounding twice.** The unscaled integer was made a float
  and then divided, so a Decimal128 of 17 digits at scale 17, `0.12345678901234567`, came
  back as `0.12345678901234568`. HTTP prints the digits, which are read once. Flight now
  reads them the same way.
- **`create_bucket/3` on a v2 connection without an org used whichever org came first.**
  With `:org` empty and no `:org_id`, the lookup asked for the empty name, which InfluxDB 2.7
  answers with every org the token can read. No `orgID` is sent now, and the answer is the
  server's 400, `organization id must be provided`.
- **`delete_bucket/2` could not delete a bucket named with 16 hex digits.** Such a name was
  taken for an ID, so the delete was a 404. A name is now looked up first, and 16 hex digits
  are read as an ID only when no bucket has that name.

### Documentation
- **Flight's Float16.** The reader's type table showed `0.1` for Float16 and Float32 alike.
  A Float16 `0.1` is held as 0.0999755859375 and prints as `0.099975586`, over HTTP and
  Flight alike. The table now gives both.
- **`BatchWriter`'s request order.** The moduledoc said requests go in the order the
  batches were taken. A batch waiting out its retry delay is overtaken by an explicit
  `flush/2` or `write_sync/3`, and the moduledoc now says so.
- **The admin modules' answers.** `Admin.Databases` documents its answers: a create of a
  database that exists is `:ok`, a delete of a missing one is a 404, and `_internal` is a
  500. `Admin.Buckets.delete/2` documents its 404, and `:org_id` says that `Client.Local`
  ignores it. `TestHelper.setup_influx/1` says that bad options raise.
- **A killed connection supervisor.** `ConnectionSupervisor` said its writer writes its
  buffer when the supervisor is killed. Its children then stop together, and the writer can
  find the connection already released and lose the buffer. Only `remove_connection/1`
  stops them in order, and the moduledoc now says so.

## [0.1.48] - 2026-10-16

### Fixed
- **`Client.Local` printed a number in a DML `WHERE` the way Elixir does, not the engine.**
  A `WHERE` that is a bare number is answered with the number printed in the error, and the
  double wrote `1.5e-7` as `Float64(1.5e-7)`. InfluxDB 3 Core 3.10.1 prints
  `Float64(0.00000015)`, never with an exponent. The double now prints numbers as Core does.
  It also answers the numbers it used to refuse by name: a float of 1e15 or more, and an
  integer past 18 digits.
- **`Client.Local` accepted a `LIKE ... ESCAPE 'é'` in a DML statement.** InfluxDB 3 Core
  counts the escape's bytes, so a character of two bytes is not a single character to it:
  `Invalid escape character in LIKE expression`. The double now answers the same.
- **`Client.Local` typed an `UPDATE`'s arithmetic in quadratic time.** Every operator typed
  the whole chain beneath it again, so four times the terms cost ten times as much. Each
  operand is now typed once, on the way up.
- **`Client.Local` ignored an `ORDER BY` on a grouped column the select list leaves out.**
  `SELECT sum(n) AS s FROM main GROUP BY host ORDER BY host DESC` came back in ascending host
  order, and with a `LIMIT` it kept the wrong group. The rows are now sorted by the group's
  values, as InfluxDB 3 Core 3.10.1 sorts them.
- **`Client.Local`'s `SELECT DISTINCT time` merged times less than a microsecond apart.**
  Core keeps two rows for points at 1000 ns and 1500 ns. The double now tells them apart by
  their nanoseconds, though each row still prints whole microseconds.
- **`Client.Local` evaluated an `ORDER BY` expression at every comparison.** A sort by a
  single expression, such as `ORDER BY abs(n - 3000)`, now reads each row's key once: a
  fifth of the work over 6000 rows.

## [0.1.47] - 2026-10-15

### Fixed
- **`Client.Local` put the `;` after a bare statement word on the wrong line.** In a text of
  several statements, a statement word with nothing after it but a `;` (`SELECT 1;\nANALYZE;`)
  was answered with the `;` on line 1, at a column past the end of that line. InfluxDB 3 Core
  3.10.1 answers `Expected: identifier, found: ; at Line: 2, Column: 8`, and the double now
  does too.
- **`Client.Local` read a text of many statements in quadratic time.** Each statement was
  read after the whole text before it, blanked again. A statement is now read alone, from
  the line and column it starts at.

## [0.1.46] - 2026-10-14

### Fixed
- **The shipped usage rules said `Client.Local` ignores a database's retention.**
  `usage-rules/testing.md` said the double "stores no retention, so nothing expires in
  tests". The double applies it as InfluxDB 3 does:
  - a write is never refused for a point's age;
  - a query hides a 10-minute chunk of a table once its newest point is older than the
    retention period.

  The rule now says so, and how to write a point a test wants gone.

## [0.1.45] - 2026-10-13

### Fixed
- **The shipped usage rules described an older `Client.Local`.**
  - `usage-rules/query.md` said the double refuses InfluxQL's `GROUP BY time(...)` and
    `fill()`; it answers both, every `fill()` option included.
  - It also listed SQL `HAVING` as rejected; the double answers it.
  - `usage-rules/testing.md` sent CTEs and `median` to the integration tier, which the
    double runs.
  - `usage-rules.md` gave `point/3`'s arguments as measurement, tags, fields. It is
    `point(measurement, fields, tags: ..., timestamp: ...)`.
  - `usage-rules/write.md` said the batch writer discards every 4xx. It retries 408 and
    429 as well.

  The rules now list what the double refuses: joins other than `CROSS JOIN`, set
  operations, subqueries, window functions, and a `time` comparison inside an InfluxQL
  `OR`.

## [0.1.44] - 2026-10-12

### Fixed
- **Local's `SHOW TAG KEYS ... WHERE` costs a line in its condition** (design document
  `2026-10-11_review-of-influxql-show-cost.md`). Over a measurement with no tag, every
  `time` in the condition was checked against its neighbours by a walk of the token list,
  a square in the condition's length. Each token is now read in one pass. A chain of 500
  `time` comparisons cost 7.6 times one of 125; it now grows as the condition does.
- **Local's Flux engine, as InfluxDB 2.7** (design document `2026-10-10_review-of-local-flux.md`):
  - An integer or unsigned `sum()` wraps in 64 bits, and `mean()` divides the wrapped sum.
    They used to return the exact sum.
  - String literals read Flux's escapes, so `r.t == "a\\b"` matches the tag `a\b`, and
    `yield(name: "\"q\"")` names `"q"`. Other escapes and `${` interpolation are refused.
  - An argument given twice is the engine's 400, `duplicate keyword parameter specified`.
    An argument a stage does not take, a number with an exponent, an RFC3339 time without
    its `T`, and a result named by an expression are refused by name. They used to be read.
  - `-0` is not pushed to storage, as on the engine.
- **The Flight transport and the HTTP client** (design document
  `2026-10-10_review-of-flight-and-http.md`):
  - A decimal at a negative scale over Flight (`CAST(1234 AS DECIMAL(5,-2))`) is the integer
    HTTP gives, `1200`. The whole query used to fail with a decode error.
  - A decimal column of a width Arrow does not define is
    `{:unsupported_arrow_type, "Decimal<width>", column}`. A width of 0 used to read the
    body without end.
  - A Flight channel opened just as `:connect_timeout` ran out is closed. It used to stay
    open with no owner, and a result arriving late could be left in the caller's mailbox.
  - `accept_partial:` or `no_sync:` with a value that is not text is
    `{:error, {:invalid_value, key, value}}` from the HTTP client. It used to raise.
  - `execute_sql/3`, `list_databases/1` and `list_buckets/1` return an error for an answer of
    the wrong shape (an array holding something that is no object, a `buckets` that is no
    list). They used to raise, and `execute_sql/3` returned a body such as `true` as
    `{:ok, true}`.
- **Connections, the batch writer facade and query parameters** (design document
  `2026-10-10_review-of-connections.md`):
  - `finch_name: nil` starts the connection's own Finch pool, which the HTTP client then
    uses. It used to start none, so every request failed with no pool.
  - A connection's registration is made and released by the connection's supervisor alone.
    `add_connection/2` erased the name after a failed start and `remove_connection/1` after
    a removal, which could erase a connection another call had just started under the same
    name, and raised for a name that is not an atom. The release shuts down the connection
    it registered with the client that made it, even if the name was erased or the
    configured client changed in the meantime.
  - `flush/2`, `stats/2` and `write_batched/3` return `{:error, :no_batch_writer}` when the
    writer stops with the call still waiting in its mailbox. They used to exit the caller.
  - Two query parameters with one name (`[a: 1, a: 2]`, `%{:a => 1, "a" => 2}`) are
    `{:error, {:invalid_param, "a", :duplicate_key}}`. One of them used to be sent, picked
    by the order of the entries.
  - The line count of each write and batch is one scan that builds no list.
  - `LineProtocol`'s docs listed `=` and `"` among the characters a v2 measurement escapes;
    it escapes only spaces and commas, as the code does.
- **`Client.Local`'s buckets, writes and stopped connections** (design document
  `2026-10-10_review-of-local-store-and-writes.md`):
  - `create_bucket` answers `retention:` as InfluxDB 2.7 does. A negative value is its 422,
    `nil` is no expiry, and any other non-integer is refused by name. It used to be stored,
    and the next write raised.
  - Creating a bucket that exists is `:ok` and keeps the bucket's retention, as over HTTP.
    It used to overwrite the retention.
  - A write racing `delete_database` or `delete_bucket` no longer leaves points behind that
    a database later created under that name would show. On v3 the write creates the
    database again; on v2 it gets the bucket's 404.
  - Every operation on a stopped connection answers `Client.Local: the connection is
    stopped`. It used to raise an ETS `ArgumentError`. This also covers a connection whose
    starting process has exited.
  - A connection that `start/1` did not return, such as `Client.HTTP`'s keyword config, is
    refused by name (`Client.Local: the connection is not one Client.Local.start/1
    returned`). It used to raise a `FunctionClauseError`.
  - `start/1` raises `ArgumentError` for an `:org` that is not a string, as for its other
    options. It used to be stored, and `list_buckets` raised.
  - A large payload with an early bad line no longer copies every line into each parsing
    chunk.
  - A line refused on a partial v3 write types its fields in the line's order, up to the
    refused one, as Core does. It used to go in name order, so `m b=1,a=2.0` with `a` an
    integer left `b` untyped.
- **Query results, health and streams** (design document
  `2026-10-10_review-of-query-and-admin.md`):
  - `Client.query_result` includes the binary that `format: :parquet` returns, which its spec
    did not allow.
  - `Client.HTTP.health/1` returns a passing check for a 200 whose body is JSON but not an
    object (`true`, `"OK"`). It used to return the decoded value, not the map its spec promises.
  - A streamed SQL query splits only each new chunk into lines, so a long row sent in many
    chunks is no longer re-scanned once per chunk. A blank CRLF line between rows is skipped
    instead of raising a `:decode` `StreamError`.
  - The telemetry examples show the client module as `transport:`, as the events carry it.
- **`Client.Local.query_flux` answers as InfluxDB 2.7 does for filters on a key a row lacks, for
  every `yield`, and for string and boolean fields** (design document
  `2026-10-10_local-flux-pushdown-and-yields.md`; every rule below was read from 2.7.12):
  - `filter(fn: (r) => r.nosuch != "a")` returns every row when it is pushed to storage (the
    filters right after `range`, each pushed whole, split at their top-level `and`s: `==`/`!=`
    of any key, `_value` against a literal, `and`/`or` of such), where a key the series lacks is
    the empty string for `!=`; after `limit`, a selector, `yield`, or a filter that was not
    pushed whole it is Flux, where it is null and keeps nothing. The old rule, "a key the row
    lacks never matches", was true only for the second. Flux's `and`/`or` are no longer three-valued:
    the left side decides (`null or false` is false, `null and x` is false). A literal of another
    type than the key matches nothing in storage; in Flux it is an error, and so is a time
    column in a comparison, so these are refused by name (`Client.Local: comparing the string
    column h with a number ...`), as are ordering against a boolean, ordering `_value` against a
    string and a `_value` comparison on an unsigned field.
  - Every `yield` is a result of its own (its name in `"result"`, tables numbered from 0 in each),
    and a last stage that is not a `yield` is `_result`: `yield(name: "a") |> sum()` returns the
    rows before the sum as `a` and the sums as `_result`, where the double returned only the
    sums. InfluxDB sends the results in no fixed order; the double in pipeline order. A name used
    twice, or `_result` beside a last stage, is the engine's 400; a `yield` with no name is
    refused by name. `range` must be the first stage, else the engine's "cannot submit unbounded
    read".
  - `min()` and `max()` of a string or boolean field returned rows; InfluxDB answers a 500
    `panic: unsupported for aggregate max: *reads.stringMultiShardArrayCursor` (a positioned 400
    after `limit`, a selector or a Flux filter), so they are refused by name. `sum()` and `mean()`
    of one keep the engine's 400 `unsupported input type for sum aggregate: string` where storage
    reads them (`boolean` when both kinds are there) and are refused by name where the engine's
    error holds a position or depends on which series storage dropped. A selector or aggregate
    that Flux runs emits its tables sorted by group key (`_field`, then the tags), where storage
    reads the series order.
  - The part `:pushdown` of the Flux contract (17 tests) runs on `Client.Local` and on 2.7.
- **Two more raises on caller input**:
  - `InfluxElixir.ConnectionSupervisor.start_link/1` with a config that is not a keyword list
    holding an atom `:name` returns `{:error, {:invalid_options, config}}`.
  - `InfluxElixir.write/3` with a connection that is no connection (a host name, a number)
    returns `{:error, {:invalid_connection, term}}`, as the query functions do.
- **Review of 71e2b8c, second half: `BatchWriter`, the connection, `Client.HTTP`** (design
  document `2026-10-10_review-of-71e2b8c.md`, "Second half"):
  - `BatchWriter.write/3` and `write_sync/3` with a list of Points, iodata or `nil` raised a
    `FunctionClauseError` in the writer, which killed it and exited every caller. They take a
    Point, a list of Points, a binary or iodata; anything else is `{:error, {:invalid_payload,
    payload}}` and the writer keeps running. A Point is encoded in the caller.
  - The writer retried errors that can never succeed: a connection with no database retried
    `{:error, :no_database_specified}` `max_retries` times, as did `{:invalid_*, _}`,
    `{:unencodable_body, _}` and `{:invalid_options, _}`. One classifier decides, for the retry
    handler and the first attempt alike: a transport error (`{:connection_error, _}`,
    `:pool_timeout`, `:timeout`), a 5xx, 408 and 429 are retried; every other error is
    discarded at once. The backoff (`base * 2^attempt`) was uncapped; `:max_retry_delay_ms`
    (default 30 000) caps it before the jitter.
  - The writer made each HTTP request inside its own callback, so `stats/1` exited with
    `:timeout` against a slow server, `write/3` and `flush/2` queued behind the request, and a
    `write/2` that completed a `batch_size: 1` batch blocked its caller until the server
    answered. The requests are made by a monitored process (not linked), one at a time and in
    the order the batches were taken, and the writer handles the answer as a message.
    `flush/2` returns when the requests ahead of it, and its own first attempt, have finished;
    `write_sync/3` when its batch has been written or has failed for good; `terminate/2` waits
    for the request in flight, then writes the batches still to retry and the buffer as before.
    `stats/2` takes a timeout (default 5 s). The `:hibernate` after every timer tick, which
    forced a full garbage collection each interval, is gone.
  - `batch_size` and the backpressure bound (`10 * batch_size`) counted writes, not lines, so a
    write of many lines was one. They count lines.
  - A retry re-sent an untimed point, which the server stamps with its own clock: a server that
    committed a write that then timed out stored the retry again, at a later time. A Point
    without a `:timestamp` is stamped in the caller (see Changed).
  - A `BatchWriter` started with `connection: :name` crashed on its first flush
    (`Access.get(:name, :database)`). `Writer.write/3` resolves a registered connection's name;
    one that is not registered is `{:error, {:invalid_connection, name}}`.
  - `InfluxElixir.write(conn, %Point{})` was `{:error, {:invalid_body, %Point{}}}`. It takes a
    Point and a list of Points, encoded for the call's `:precision` and the connection's
    `api_version`.
  - `ConnectionSupervisor`: a client whose `init_connection/1` returned `{:error, reason}`
    raised a `MatchError` in the supervisor's init; `start_link/1` returns `{:error, reason}`.
    A supervisor that stopped (too many restarts, or any stop but `remove_connection/1`) left
    its name resolving to a dead connection and, for `Client.Local`, its store allocated: a
    first child, `Registration`, erases the name and releases the client's state whenever the
    supervisor stops. The call that reaches a connection in the moment before its pool has
    started is `{:error, {:connection_error, :no_pool}}`.
  - A failed connection start returned its whole config, `:token` included, in the error and
    printed it in the logs of the failure. The child spec and the supervisor's argument carry
    the token opaque (it prints as `#InfluxElixir.ConnectionSupervisor.Secret<...>`); the
    connection's own `:token` stays a binary. The connection's `BatchWriter` is started with the
    connection's name, so its child spec holds no config.
  - `Connection.finch_name/1` ignored a connection's `:finch_name`; it returns it.
  - `Writer.write/3` split every body into lines to count them for the telemetry metadata, with
    or without a handler. It counts newlines in the binary (`point_count` of a body with a
    blank line in the middle is one more than before, a trailing newline is still not a line).
- **Documentation**:
  - `Query.Flux` documents that `:org` defaults to the connection's.
  - `Query.SQLStream` documents `:timeout` and `:pool_timeout`.
  - `ConnectionSupervisor` no longer speaks of several writers per connection.
  - The README's link to the testing guide works on GitHub.
  - `Client.HTTP` and `Flight.Client` are listed in HexDocs' module groups.
- **Review of 71e2b8c: Flight types, line-protocol escapes, Flight timeouts, raises** (design
  document `2026-10-10_review-of-71e2b8c.md`; each verified against InfluxDB 3 Core 3.10.1 and
  InfluxDB 2.7.12):
  - Flight read every unsigned integer as signed (`UInt8` 200 was -56, `UInt64` 2^64-1 was -1):
    FlatBuffers leave out a field that holds its default, and `Int.is_signed` defaults to
    false. A `Float16` column was read as a double and dropped from the row; it is now read
    (subnormals too), and a Float16 or Float32 is the shortest decimal that reads back, as HTTP
    prints it (`0.1`, not `0.10000000149011612`). An infinity or a NaN is `nil` in the row (a
    present key), as HTTP's `null`; a `Date64` is a `DateTime`, as over HTTP. Six fixtures were
    captured from Core (`unsigned_ints`, `unsigned_casts`, `float16`, `float32`, `float_lists`,
    `dates`).
  - `LineProtocol.encode/2` takes `api_version: :v3 | :v2` (default `:v3`). InfluxDB 2.7 never
    turns `\\` into one backslash in a name, so a tag value `a\b` written for v3 was stored there as
    `a\\b`; with `:v2` a name's backslash is left as it is, and the characters 2.7 undoes are
    escaped per position. 2.7 cannot keep a measurement with a backslash before a comma, space,
    `=` or `"`, nor a field key with one before a comma, space or `=` (a `204` and no query returns
    the points, or a parse error): `:v2` refuses them as `{:invalid_measurement, name}` and
    `{:invalid_field_key, key}`. `BatchWriter` encodes a `Point` for its connection's
    `api_version`. New `Connection.api_version/1`.
  - `LineProtocol.encode/2` never raises: a term that is not a `Point`, or a list that is not
    proper, is `{:error, {:invalid_point, term}}`, bad options are `{:error, {:invalid_options,
    opts}}`; a point with `nil` tags has none, with `nil` fields is `:empty_fields`, and with
    tags or fields that are not maps is an invalid point. `Point.new/3` takes `nil` fields and
    `nil` tags as empty.
  - Flight `:timeout` is a wall-clock bound on the call and its whole stream, run in a monitored
    process: a peer that accepts and stays silent is `{:error, :timeout}` (it held the caller for
    5 s, or 60 s until the peer closed). The connection's `:timeout` reaches the Flight transport
    through `Client.HTTP.query_sql/3`. A failed Flight query is `{:error, %{status: http_status,
    body: message}}` as over HTTP (gRPC 3 is 400; the statuses 3 and 13 checked on Core, the rest
    the standard mapping; the differences are documented on `InfluxElixir.query_sql/3`). An empty
    token sends no `authorization` metadata, and the ticket is encoded once.
  - `Client.HTTP`: a Finch pool that is not running is `{:error, {:connection_error, :no_pool}}`
    (it raised `ArgumentError: unknown registry`; a streaming query raises the `StreamError` with
    that reason when enumerated), and a keyword connection with neither `:finch_name` nor `:name` is
    `{:error, {:connection_error, :no_pool_name}}` (it raised `KeyError`). A query parameter Jason
    cannot write (an improper list, a tuple map key) is `{:invalid_param, name, :unsupported_type}`.
    `InfluxElixir.query_sql/3`, `execute_sql/3`, `query_influxql/3` and `query_flux/3` with a
    connection that is neither a keyword list nor a map are `{:error, {:invalid_connection, term}}`
    (they raised in the telemetry span). `format: nil` is the default format on both query
    languages (InfluxQL sent `"format": ""` and got a 400; SQL sent none and failed to parse the
    answer).
  - `Client.Local` (`:v2`): undoing a backslash that precedes no escaped character copied the rest
    of the text each time (200,000 of them took 1.0 s on a tag value, now 40 ms).
- **`Client.Local` SQL and InfluxQL: fifth review of the differential fuzz** (design document
  `2026-10-09_sql-influxql-fuzz-fifth-review.md`; 20,688 statements compared with Core, none that
  matched before differs now):
  - SQL: the precedences of `||` (as `*`), `<<` and `>>` (as `^`), `&`, `|`, `^` and the regular
    expression operators (as `=`) are the parser's, in one table that the right operand of every
    operator and the low bound of a `BETWEEN` are read from (`'a' = 'b' || - - ... 1` refuses at 46
    signs as Core does, `1 BETWEEN 1 & 2 AND 3` reads); `CEIL`, `FLOOR`, `SUBSTRING`, `SUBSTR`,
    `OVERLAY`, `TRY_CAST`, `EXTRACT`, `POSITION` and `TRIM` are read, so that a nest in their
    arguments is the recursion error where Core gives it (it was skipped), and a syntax error in
    one is the parser's; the operand of an `INSERT`, `UPDATE` or `DELETE` is written without a pair
    of parentheses per sign (`UPDATE ... SET v = - - ... 1` refused at 25 signs, Core answers to 48);
    a text over 8 KB with a `/*` or a `$` is read whole, so that an unterminated comment after the
    window is the tokenizer's error; the pattern of a `LIKE` that goes on with a comparison, `IN`
    or `BETWEEN`, and `CEIL(x, <not a number>)`, are refused by name where they answered in
    another way than Core.
  - SQL: a run of blanks in a clause is read in linear time (`SELECT 1` + 32,000 blanks took 3.6 s,
    a `WHERE` with them 15.8 s).
  - InfluxQL: the quotient of two integers is an integer beside an unsigned number (`u + n / 1 = b`
    is `UInt64 = Boolean`, its value the float cut to an integer: 502 of 1,120 comparisons
    differed); across `AND`/`OR` the errors of building a comparison come first, then the first
    `UInt64 = Boolean`, then the first division that waited (`u + u / s = b OR u + u / s > 1`);
    `- + 'x'` is the unary error; `GROUP BY time(((1m)))` is refused by name (it was a parse error
    Core does not give).
  - InfluxQL: a select item nested or chained deeper than Core answers is refused by name, like a
    `WHERE` (Core dies on `abs(abs(...))` past 625, parentheses past 1,604, a sum past 800 terms,
    `n + (n + ...)` past 729, `-(-(...))` past 802 in the select list).
  - Refactors: one state map for a SQL read (`with_state/1`), the time comparand on `InfluxQLWalk`,
    `InfluxQLWalk.Opts` narrowed to `ctx`, `calls` and `state`, the kind `:false_constant`, the
    dead `InfluxQLDepth.budget/0` and `message/0` removed.
- **`Client.Local`: three more differences from Core found while covering this round's code**:
  - A chain ending at the bare `time` (`time > 5 < time`) is Core's 500 `expected Expr`.
  - A sign with no operand after a comparison (`n > - = 2`) is Core's `invalid conditional
    expression`.
  - SQL `ANY`, `ALL` and `SOME` after an operand are read as Core reads them, as an alias or a
    stray word. They were refused.
- **`Client.Local` InfluxQL: a condition nested or chained deeper than Core answers is refused by
  name** (design document `2026-10-09_influxql-fuzz-fourth-review.md`): InfluxDB 3 Core 3.10.1
  overflows its stack (the server dies) on `abs(abs(...))` past about 480 deep, `(v + (v + ...))`
  and `(ok = (ok = ...))` between 700 and 900, a sum of `v` past 820 terms, `-(-(...))` past 800 and
  groups that alternate (`ok = (v > 0 AND ok = ...)`) past 406; the double answered all of them,
  800 and 8,000 deep. `WHERE` is now read once before anything else, as a path whose nodes cost
  what the measured depths say (a call 20, a sign 6, an arithmetic operator 10, a comparison 7,
  `AND`/`OR` 7, a parenthesis 6), and one past 8,020 is `Client.Local: unsupported InfluxQL (a
  condition nested or chained deeper than 8020 units, ...)`, status 400: 400 calls or 400
  alternating groups, 802 added terms, 615 `(ok = ...)` groups and 1,146 `AND`s still answer as
  Core does (the statements the contract pins, 400 groups and 800 `abs(1)`, are among them).
- **`Client.Local` SQL: the parser's recursion limit** (design document
  `2026-10-09_influxql-fuzz-fourth-review.md`): Core's SQL parser stops at 50 levels of recursion;
  the double answered a statement nested 12,000 deep and was killed by 40 MB at 20,000. It now counts
  as the parser does (`SQLSyntax`): a statement is `SQL error: RecursionLimitExceeded (current limit:
  50)`, status 400, exactly where Core gives it: `(v + (v + ...))` of 24 operands answers, of 25
  refuses; `- - v` and `abs(abs(...))` answer to 47 levels; an operator that binds tighter after
  another climbs one level deeper (`(v + 2 * (...))`: 15 levels). 47 `NOT`s in a row end at the
  parser error Core gives (the limit is swallowed by the retry of `NOT` as a name). `CASE`, `CAST`,
  `NOT (...)` nested past 20, and subqueries past 22, are refused by name (the engine's time grows
  with their depth, and its answer past the limit was not probed), as is a statement the double
  does not parse (a call it skips, a shape of `INSERT`, `UPDATE`, `DELETE` it does not read whole)
  whose parentheses or prefix operators nest past 40. A long text is refused from its first 8 KB: a statement 20,000 deep is refused in
  milliseconds and little memory, in `query_sql`, `query_sql_stream`, `execute_sql` and `check_sql`.
  `INSERT`, `UPDATE` and `DELETE` are counted too (the values, the query, the `SET` values and the
  `WHERE`), at the depth Core gives: `INSERT ... VALUES (coalesce(..., 1))` answers `DML not
  supported` to 47 levels and refuses at 48, `UPDATE ... SET v = ...` and `DELETE ... WHERE ...`
  answer to 48 and refuse at 49 (`(v + (v + ...))`: 23 and 24 for an `INSERT`, 24 and 25 for the
  others). `UPDATE ... WHERE n div 1` now gives the parser's own error, as Core does.
- **`Client.Local` InfluxQL: fourth review of the differential fuzz** (design document
  `2026-10-09_influxql-fuzz-fourth-review.md`):
  - The errors of a comparison come in the order the planner builds them, calls and arithmetic
    alike: `u + b > abs(s)`, `(u + b) * abs(s) > 1`, `time + 1 > abs(s)` and `(u + 's') / abs(s) <
    1.5` are the coercion (they were the call's error), `(u + 's') + abs(s) * 2` the call.
  - A comparison with the bare time beside a bare operand is the error of the planner's split
    (`time > n AND b`: `found symbol 'n::integer', ...`, a boolean, a function, arithmetic of them,
    a chain `time > 0 < 1`), not a 500 `invalid expr stack`; what is not verified is refused by name.
  - An integer expression beside the quotient of an unsigned number and text (`n + (u / s) > 1`,
    `(u / s) < n`, `abs(n) / (u / s)`, `(1 + 2) + (u / s)`) is `cannot use + between an integer and
    unsigned, an explicit cast is required`; no null takes it away. A null does take away the error
    of a quotient across a comparison (`u / 1h > nosuch`, `u / b > nosuch`), `abs()` of a quotient
    included; of two such errors the engine's one is raised.
  - Arithmetic of the time that comes to a null (`n + b + time + 1 > b`) keeps no point (it was the
    SQL engine's coercion error).
  - An unsigned division by zero fails the stream in the order the engine reads the points (series
    by series, then by time), among the points the tags and times of the `WHERE` keep: it is refused
    where the zero is not last, and answered (`t = 'b' and n / u > 1`) where those comparisons leave
    it out.
  - Changed: `SQLExpr` reads an expression in time linear in its length (a statement nested 4,000
    deep took 638 ms, now 214); one walker and one typer for the arithmetic of a condition
    (`InfluxQLWalk`, `InfluxQLArithType`; `InfluxQLCalls` removed).
- **`Client.Local` InfluxQL: second review of the differential fuzz** (design document
  `2026-10-09_influxql-fuzz-second-review.md`):
  - Arithmetic with a column the measurement lacks is typed as Core types it, by the types of the
    two operands: `nosuch + 1h = ok`, `nosuch + time = ok`, `-nosuch + 'x' = ok`,
    `nosuch + ('x' + 'y') = ok`, `nosuch + nosuch2 + 'x' = ok` and the like keep the points `ok` is
    false for (they answered `[]`). The coercion errors of either side of a comparison are raised
    in the order written: `host + 'a' = nosuch` and `(w > 1) = host + s` are
    `Dictionary(Int32, Utf8) + Utf8`, the time beside a number or a string, an unsigned number
    beside text, two times (`Cannot get result type for temporal operation`). A null number beside
    an unsigned one is `UInt64 = Boolean` beside a boolean.
  - A comparison chained with another (`a = b = c`) is the first compared with the last, whatever
    the last is.
  - The retention policy of a three-part source is printed as Core prints it in the database
    mismatch and in the 404 (`rv23/"x y"`, `rv23/"select"`; a backslash, a double quote and a line
    feed escaped), and so is a reserved word in the name of a column (`"select"_k`). Reserved
    words and empty quoted names may qualify a source (`db.select.m`, `db."".m`, `rp.""`); the last
    part may not be reserved; `//` is a regular expression that matches every measurement.
  - A quoted time that ends in a line feed (`'2023-10-01\n'`, the `\n` escape) is "not a valid
    timestamp", as it is for Core, in every form (it read as the time).
  - `(time > 0) = ok` and the like are Core's `Timestamp(ns) > Int64` without the `type_coercion`
    wrapper the SQL engine words it with.
  - A name of more than three parts in the select list (`SELECT a.b.c.d FROM m`) is Core's parse
    error (the whole statement left unparsed; in the arguments of a call a `Failure` from the dot).
  - Integer arithmetic of constants wraps at 64 bits as Core's does (`n > 9223372036854775807 + 1`
    is `n >` the lowest integer); arithmetic with an unsigned constant is refused by name.
  - The unterminated string right after the comma of a source list is the lexer's error.
  - A column the measurement lacks beside the time in a condition in parentheses, and a duration
    beside such a condition, are refused by name (the first answered `[]`, the second leaked the
    SQL).
  - Memory and time: a condition in parentheses nested 400 deep needs 0.8M words, not 6M (800 deep:
    1.5M, not 20M); a sum of 3,000 calls takes 0.3 s, not 70 s; a list of more than 2,500 sources, a
    statement of more than 262,144 bytes, and more than 20,000 points repeated over all the
    measurements of a `FROM` are refused by name before they are read (a list of 100,000 sources
    killed a process capped at 5M words).
  - Refactors: the type of arithmetic is `InfluxQLFold`; `InfluxQLNested.classify/3` returns data
    that `InfluxQLWhere` renders; `Tokens.at_top_level/2`, `take_call/1`, `lacking/2` and
    `absent_columns/3` replace five depth walkers and five spellings of "a column the measurement
    lacks"; `InfluxQLError.refuse/1`, `InfluxQLSql.never/0` and
    `InfluxQLText.quoted_if_needed/1` are written once each.
  - Constants and signs:
    - A null divided by an integer is a null integer.
    - The difference of two timestamps is refused by name. It answered `[]`.
    - The lowest 64-bit integer behind signs is `Int64`; `- 9223372036854775808 tz('UTC')`
      raised.
    - Signs outside parentheses keep the literal's type: `-(9223372036854775808)` is
      `UInt64`, as in Core.
- **`Client.Local` InfluxQL: third review of the differential fuzz** (design document
  `2026-10-09_influxql-fuzz-third-review.md`):
  - An integer written past the signed range is an unsigned constant everywhere it is typed:
    `9223372036854775808 = (n > 1)`, `-(9223372036854775808) = ...`, `1 * 18446744073709551615 = ...`
    are `UInt64 = Boolean` and `t * 18446744073709551615 = ...` the coercion error (they answered
    `[]`). Behind a minus sign the lowest signed integer stays `Int64`.
  - Arithmetic with a column the measurement lacks that stands alone, or beside a bare operand of
    an `AND`, is typed by its operands: `nosuch * 'x' * u` is `Boolean * UInt64`, `-nosuch + u` the
    `Boolean AND UInt64` of a bare unsigned operand, `nosuch * 'x' + time` `Boolean + Timestamp(ns)`
    (they answered `[]`). `abs(nosuch + 'x')` is the planner's error for a boolean argument.
  - An unsigned number divided by a boolean, the time or a duration is the planner's comparison of
    that operand with `UInt64` at once (`u / b = 1`, `u / time`, `18446744073709551615 / b`), and
    text or the time divided by an unsigned number is the quotient too (`time / u = b`). The quotient
    of an unsigned number and text is null beside a null (`-nosuch + u / s = b`), null beside a float
    when the other side is no number, the outer operation's error beside text, and the error of the
    connective's second comparison wins over its division (`t / u = 1 OR t / u = b`).
  - `-(time) = b` is `Int64 * Timestamp(ns)`; the sum, product or quotient of two times is the plain
    temporal error, with no `type_coercion` wrapper; `-(nosuch + 'x')` is a null.
  - Only a comparison with the bare `time` on a side breaks the planner's stack beside a bare
    operand: `time * 2 > 1 AND b`, `n * time = 1 AND b` and `time + 1h > 0 AND n` are the coercion or
    comparison errors (they were `invalid expr stack`), `nosuch * time = 1 AND b` is `[]` and
    `nosuch * time * nosuch2 = 1 OR b` keeps the points `b` is true for. `time + 1h < now()` and
    `-(time) = now()` are "not implemented: now". A comparison with the time in arithmetic beside a
    bare operand that the SQL would raise on (`(time) > 0 AND n`) is refused by name (it answered
    `[]`).
  - An unsigned division by a zero the points make (`1 / u = 1`, `u / u = 1`, `n / u > 1`), which
    fails Core's stream half way over three points or more, is refused by name.
  - Time: `abs(abs(...(v)...)) > 0` nested 500 / 1,000 / 4,000 / 8,000 deep takes 0.17 / 0.05 / 0.23 /
    0.43 s (3.6 s, killed, killed, not finished); `(ok = (ok = ... (v > 1)))` 1,500 / 6,000 / 12,000
    deep takes 0.24 / 1.8 / 6.0 s (1.2 s, 44.9 s, killed).
  - Refactors: `InfluxQLFold` is the only typer of arithmetic and `Fold.walk/2` the one precedence
    walker (`InfluxQLWhereArith`'s evaluator, `InfluxQLTyped`'s constant folder and the calls'
    reader run handlers over it; 354 + 76 lines deleted); `InfluxQLCalls` reads the calls of a
    condition in one pass; the groups of a condition are read once; the dead `constant` flag, the
    seven clauses of `Fold.nulls/4` (now a table) and the list of nulls written twice are gone.
  - Coverage pass over the typer, the calls and the planner (design document
    `2026-10-09_influxql-fuzz-third-review.md`, "Coverage pass"): `abs()` with the wrong number of
    arguments names each by the type Core gives it (`abs(u, 1) = 1` is `abs(UInt64, Int64)`,
    `abs(nosuch, 1)` `Null`, `abs(1h, 1)` `Interval(MonthDayNano)`; they all read `Float64`), and the
    coercion error of an argument's arithmetic comes before the call's own (`abs(u + 's', 1) = 1`);
    `abs()` of a duration is the planner's error for a duration; a bare operand that is computed
    (`nosuch + 1`, `u + 's'`, `abs()`, `now()`, `abs(now())`) or that stands on a measurement that
    does not exist breaks the planner's stack beside a comparison of the time, as any other does
    (they answered rows, the call's error or "not implemented: now"); a parenthesis behind an
    operand in the arguments of a call (`abs(1 (2))`, `abs(1h (1))`, `abs(true (1))`) is the
    parser's failure at the parenthesis (it reached the SQL); `abs()` of a null as a bare operand
    (`abs(nosuch + 1)`, `abs(-s)`) is refused by name (it answered `[]`). The dead leftovers of the
    refactor are gone: the unsigned/boolean clash of `InfluxQLWhereArith` and `InfluxQLTyped`
    (`InfluxQLNested` raises it first), `Typed.mismatch/3`, the `:never` outcome and the catch-all of
    `Typed.decide/2`, `:huge` numbers (the lexer refuses them), the missing-argument machinery of the
    walker (the parser refuses those statements) and the defaults of `typer/2` and `standalone/4`.

### Added
- `InfluxElixir.write_batched/3`: buffers a Point, a list of Points or line protocol on a
  connection's `BatchWriter` (`sync: true` waits for the batch, `timeout:` bounds the call). The
  writer was unreachable from the public API: the facade had `flush/2` and `stats/1` only.
- `InfluxElixir.write/3` and `Writer.write/3` accept a `Point` and a list of Points.
- `BatchWriter` option `:max_retry_delay_ms` (default 30 000), `BatchWriter.stats/2` and
  `InfluxElixir.stats/2` with a timeout, and `BatchWriter.write/3` accepting iodata and Points.

### Changed
- A `Point` written through `BatchWriter` without a `:timestamp` is stamped with the time of the
  `write/3` call (a `DateTime`, written in the writer's `:precision`), where it used to be left
  for the server to stamp when the batch was sent. Points of one batch no longer share the
  server's time and are not stored a second time by a retry. Line protocol you encode yourself is
  sent as given.
- `BatchWriter`: `batch_size` and the backpressure bound count lines. A permanent error is
  discarded at the first attempt (see Fixed). Requests are made by a process of its own, so
  tests that write with `batch_size` reached and read at once must `flush/2` (or write with
  `write_sync/3`) first: a write that completes a batch returns before the request.
- The six manual emitters of `InfluxElixir.Telemetry` (`write_start/1`, `write_stop/2`,
  `write_exception/2`, `query_start/1`, `query_stop/2`, `query_exception/2`) are deprecated in the
  documentation: the library never calls them and `span_write/2` and `span_query/2` emit the
  same events, paired. They are not removed.
- `InfluxElixir.Config.base_url/1` is the one place the request URL is built (`Client.HTTP` had a private
  copy with its own defaults): a missing `:scheme` is `:https`, a missing `:port` is `8086`, and
  it no longer raises on a missing key.
- Internal: `Client.HTTP` is split into `Client.HTTP.Request` (shared request helpers),
  `Client.HTTP.Buckets` and `Client.HTTP.Stream` (all `@moduledoc false`; its public functions
  are unchanged), its seven JSON POSTs and two DELETEs share one function each, and
  `Client.Options` holds the option, iodata and database reads that six modules repeated.

## [0.1.43] - 2026-10-09

### Fixed
- **`Client.Local` InfluxQL: review of the differential fuzz** (design document
  `2026-10-09_influxql-fuzz-review.md`): a parenthesised condition beside arithmetic
  (`v > (w > 1) + 1`, `v > 1 + (w > 1)`, `-(w > 1)`) is the parse error Core gives (`Nom` at the
  operator, `Failure` after `+`/`-`); a comparison with a condition in parentheses, `true` or
  arithmetic of a missing column with text as an operand answers as Core does (`(w > 1) = ok`,
  `true = (w > 1)`, `'x' + v > (w > 1)`, chained comparisons) and its inner condition is typed;
  `FROM m, m.` is left over from the comma, qualified sources (`rp.m`, `db.rp.m`, `db..m`) name
  the database they run in (`FROM m..x` is Core's database-mismatch error), sources qualified
  differently are `can only perform queries on a single database`; a `tz()` zone other than
  `'UTC'` with a clause behind it is refused (Core looks the zone up first); a name that needs
  quoting is named with its `\` and `"` escaped (`"x\"y"_k`); equal select items are numbered
  past every name the list writes (`v, v, v, v_1` is `v, v_2, v_3`); a backslash in a quoted name
  or string is read as Core reads it (`\\`, `\n`) and any other escape is its `invalid escape
  sequence` error. Deeply nested parentheses are scanned in one pass (depth 1600 was killed at 5M
  words), and a measurement named in `FROM` many times over more than 100,000 points is refused by
  name. The FROM grammar, the blank skipper, the math function list, the clause ranks and the
  nested-condition rules are written once each.
- **`Client.Local` InfluxQL: constants in a comparison**:
  - A literal past what a float holds (`usage > 1 * <330 digits>.5`) raised. It is now
    refused by name; Core answers no rows.
  - Two comparisons answered differently from Core and are now refused by name:
    - a float field against an integer division (`usage > 85 / 2`), which Core divides
      as floats;
    - a duration beside a condition in parentheses.
- **`Client.Local` InfluxQL: a differential fuzz against Core 3.10.1** (design document
  `2026-10-09_influxql-differential-fuzz.md`): a text with no statement keyword, `SELECT` and
  `SHOW` glued to a character, junk after the sources and between clauses, the list of sources
  (`m-1`, `m, limit`, `m.`), a measurement named twice in `FROM` (its points twice), `ASC` and
  `DESC` and `::type` need a keyword boundary, `LIMIT ` with no number, `GROUP BY time<c>(1m)`,
  `|` and `^` with no operand, a parenthesised condition compared with a column (`v > (w > 1)`),
  `time` over a measurement that does not exist, an invalid time before a bare operand, a column
  the measurement lacks with `fill(number)`, and the name of arithmetic over a quoted name are
  answered as Core answers; the rest is refused by name. A `SELECT` list of 4000 items takes
  0.28 s, not 1.5 s (equal names were numbered in quadratic time).
- **The rest of the client never raises on what a caller passes**:
  - `Client.HTTP`: options that are not a keyword list are
    `{:error, {:invalid_options, opts}}`, a value a URL carries that is not text (a
    database, a precision, an org, a name to delete) is `{:error, {:invalid_value, key,
    value}}`, and a write body that is not iodata is `{:error, {:invalid_body, body}}`.
  - The facade, `Write.Writer` and `add_connection/2` read options that are not a keyword
    list without raising, and pass them to the client, which names them. `write/3` takes
    iodata everywhere.
  - `Local.query_sql_stream/3` refuses options that are not a keyword list (an improper
    list raised; `[1]` ran).
  - `Flight.Client.query/3`: a statement or database JSON cannot carry is
    `{:unencodable_body, _}`, and a token that is not a string is `{:invalid_token, _}`.
    A host that is not a host name is `{:invalid_host, _}`; a `"host:port"` is no longer
    called IPv6. `bounded_connect/2` runs unlinked, so an exit or a throw in the connect is
    `{:connect_failed, _}` too.
  - `Local.start/1`: `databases: nil` is none listed, and options that are not a keyword
    list raise its named `ArgumentError`.
  - A precision that is not UTF-8 is written with U+FFFD in Local's 400, as Core writes it.
- **`Client.Local` InfluxQL: every keyword glued to the next character, verified per keyword
  against Core 3.10.1**:
  - `GROUP BY"host"` and `GROUP BY*` answered rows; they are Core's 400s.
  - `LIMIT`, `OFFSET`, `SLIMIT`, `SOFFSET`, `WHERE`, `ORDER BY`, `AS` and `SHOW … ON` against
    any non-word character give Core's error at Core's position.
  - `SELECT /v/FROM m` and `/v/AS x` are answered. `/v/*` was read as a comment.
    `v::fieldFROM` gives Core's type error.
  - `fill'(…)` and `ORDER'` raised `CaseClauseError`; they are answered.
  - The glue character sets are defined once, in `InfluxQLText`.
  - Conditions are scanned in linear time. A WHERE of 8,000 `AND`s takes 1.8 s, not 4 s;
    4,000 nested parentheses take 0.09 s, not 0.7 s. This includes the SQL WHERE scan and
    conjunct split.
- **Every option that is not usable is a named error, never a raise**: `query_influxql` with
  a `:database` that is not a string raised `CaseClauseError` (a regression of the previous
  fix). Options that are not a keyword list, a `:precision` that is no word, a `:retention`
  or a v2 bucket name that is not UTF-8, and `:permissions` that are not a list now give a
  named error in `Client.Local` (`Client.HTTP` too, for `:permissions`). `Local.check_sql/1`
  of a non-string is a refusal. `Local.write/3` takes iodata, as `Client.HTTP` sends it.
  `Client.HTTP` returns `{:error, {:unencodable_body, _}}` for an improper list or a map key
  JSON cannot write (Jason raised). `Local.start/1` raises a named `ArgumentError` for
  database names that are not strings.
- **`Flight.Client` never ends the caller**: a bare IPv6 host (`::1`) still crashed it;
  any host with a colon is `{:error, {:ipv6_unsupported, host}}`, and a raise inside the
  connect is `{:error, {:connect_failed, message}}` instead of the linked task's crash.
- **`Flight.Reader`**: a null or struct field may cover the batch's rows when other fields
  carry data (a wide batch with a null column was refused); only a batch of such fields alone
  is bounded by cells.
- **`Client.Local` InfluxQL: keywords directly against the next character, as Core reads
  them**:
  - `WHERE(…)`, `WHERE+1 = 1`, `SELECT*FROM`, `SELECT(v)FROM`, `"v"FROM` and `FROM/re/` are
    answered (they were refused or gave a wrong `Nom` body). `SHOW … WHERE(…)` is `[]`, as
    Core gives.
  - `LIMIT(1)`, `LIMIT-1`, `GROUP BY(a)` and their kin give Core's `Nom` error from the
    keyword.
  - `tz(…)` inside a condition gives Core's "only valid function calls" error at its
    position.
  - A statement that starts with a quote or `/` gives Core's `Nom` at the first character.
  - A SHOW keyword against a quote gives Core's clause error, not "unterminated string
    literal". The lexer error stays only where Core reads a name, a regex or an expression.
    `SHOW MEASUREMENTS WITH MEASUREMENT = /x` raised `MatchError`; it gives Core's
    "unterminated regex literal".
  - Subqueries, a number glued to `FROM` and `WHERE` glued to a quote, `*`, `=` or `)` are
    refused by name.
  - A blank run is skipped once: 32,000 spaces tokenize in about 40 ms, not 1.4 s.
  - The `~q` blank rewrite tracks bracket classes (`[]\s]`). A construct it cannot rewrite
    (`\S` in a class, POSIX classes, `\Q…\E`, `\R`, `\h`, `\v`, `\p{Z}`, the `x` mode) now
    fails the compile. That caught `[\f\v]` in the blank check, where PCRE's `\v` also
    matches `\n` and `\r`.
- **`Client.Local` InfluxQL: one blank rule, keywords against odd characters, `tz` last**:
  InfluxQL blanks are a space, tab, CR or LF only; about 87 patterns also read `\v` and `\f`
  as blanks, so `SHOW TAG\vKEYS` and `SHOW\vMEASUREMENTS` gave another error than the
  engine's. A non-ASCII character right after `SELECT`, `FROM` or another clause keyword is
  the engine's leftover from that keyword (it was a clause error). `AND` or `OR` where an
  operand is wanted is a name, as the engine reads it. `tz('zone')` ends the statement, so
  what follows it is left over (it was the `SLIMIT` 405). `NOW()` is `now()` in any case, and
  a `(` after `now()` or a boolean is left over.
- **Values that are not text, and options that are not a keyword list, raised**:
  `Client.Local` raised on a statement, line protocol body, database, bucket or token name
  that is not a string (`nil`, a number, a map); each is now a 400 refusal by name
  (`query_sql_stream/3` raises `InfluxElixir.StreamError` with it). `Client.HTTP` raised
  `Protocol.UndefinedError` on SQL or a database JSON cannot encode (a tuple, a pid); it is
  `{:error, {:unencodable_body, message}}`. `InfluxElixir.Config.validate/1` of a list that
  is not a keyword list (`[1, 2]`, `[{"host", "x"}]`, an improper list) is a validation
  error.
- **`Flight.Reader` bounds each field by its own kind**: the bound for a batch of null-type
  columns counted rows, not cells, so 200 null columns of 8192 rows still went past 40 MB; a
  field with no buffers of its own (the null type, a struct) is now bounded by the batch's
  cells, and a field with data by its body. A field of a type the reader does not decode
  (run-end encoded) is that error, not a misleading row-count error.
- **`Flight.Client` and IPv6**: a bracketed IPv6 host (the form `Config` takes) made the gRPC
  client raise `CaseClauseError` and crash the caller; the gRPC client cannot connect to an
  IPv6 address at all (verified: Core answers on `[::1]` over HTTP), so `query/3` returns
  `{:error, {:ipv6_unsupported, host}}`. The HTTP transport works over IPv6.
- **`Client.Local` InfluxQL: glued connectives, bind parameters, Unicode blanks**: `AND#n`,
  `OR@` and other connectives glued to a character gave `invalid conditional expression`;
  they are the engine's `Nom` at the keyword. `$name` and `$1` are read as operands (their
  parse errors are the engine's) and a condition that reads one is refused by name. A
  Unicode blank (`WHERE n > 1<NBSP>`) was trimmed and the rows answered; blanks are ASCII
  only, in one place, as the engine reads them. Errors and refusals are ordered by where they
  stand in the text, and a call error no longer loses to a group failure keyed at the
  `WHERE`. A sign at the end of a condition (`(n > 1 +`, `time > now(`) is the engine's
  `Parsing Failure`.
- **Variance is Welford again**: the compensated two-pass variance of the previous fix
  matched the engine less often than Welford, the engine's own accumulator (31 of 60 small
  groups exact against 49). Equal values still have a variance of exactly zero.
- **A name that is not text raised**: a non-binary database (`database: :name`) raised in
  `Client.HTTP`, and a non-binary database, bucket or token name raised in `Client.Local`'s
  admin functions, since the UTF-8 checks of the previous fix matched only binaries. Such
  names take the path they took before.

## [0.1.42] - 2026-10-08

### Fixed
- **`Client.Local` InfluxQL: one order of parse errors, carriage returns, dotted names**: a
  stray quote or comment no longer wins over an earlier parse error (a lexer error stands only
  where the parser reaches the token), a `)` that closes nothing wins over a later bad token,
  `SELECT m. FROM m` is "expected field", a carriage return right after a keyword fails as it
  does on Core, non-ASCII letters and digits are no identifier or number characters, and
  `=~ /.*/` is answered again. Tokenizing is linear (parse reductions at 1,600 terms: 5.7M to
  1.4M). Refusals of select items name why.
- **`Client.Local` SQL: regex cost read once, IN pairs everywhere, the engine's rewrites,
  variance**: `s ~ '\x{4a}'` raised (a second reader of the pattern disagreed with the first);
  the cost of a pattern is now summed by the one reader (`SQLRegexCost`, with `SQLRegexGuard`
  beside it), 24% fewer reductions per check. An `IN` pair the engine folds to a constant is
  refused wherever a `NULL` operand shows it (an aggregate's argument, `GROUP BY`, a `HAVING`
  beside the aggregates it names, a comparison, a test, a cast, an `OR` of equalities), and
  `time`, never `NULL`, is not refused; `time IS [NOT] NULL` folds to a constant as the engine
  does (24 cases of unsigned negation are answered). Patterns the engine rewrites before it
  runs them are refused by name: an anchored literal beside `~*`, a literal backslash, `.*`.
  `format:` of invalid UTF-8 or a non-string is a refusal, not a `Jason.EncodeError`; a `WITH`
  over `length(s)` answers `3`, not `{:int, 32, 3}`; a refusal echoes the whole statement; the
  caret of `a{2,1}?` spans the `?`. The variance of ordinary floats is the corrected two-pass
  with compensated sums (51% fewer reductions; the true value, which the engine's merged
  partitions scatter around, where store-order Welford drifted 30 times further). Refusal
  reasons name the statement or the clause they are about.
- **`Client.HTTP` raised on text that is not UTF-8**: SQL, InfluxQL or Flux text, a database
  name, a bucket name or a token name that is not UTF-8 raised `Jason.EncodeError` out of
  `query_sql`, `execute_sql`, `query_influxql`, `query_flux`, `create_database`,
  `create_bucket` and `create_token`. Nothing is sent: they return `{:error,
  {:unencodable_body, message}}`, and `query_sql_stream` raises `InfluxElixir.StreamError`.
- **`Flight.Reader` allocated by a corrupt count**: a record batch's row count or field
  length, or a list column's offsets, were trusted as read, so one corrupt byte of a frame
  could build a column of billions of rows (36 of 1,950 corrupted frames went past 400 MB). A
  count the batch's body cannot hold is now `{:error, {:decode_error, _}}`, and list offsets
  are clamped to the child array. No valid frame decodes differently.
- **Connection options a request cannot use are refused up front**:
  `InfluxElixir.Config.validate/1` accepted a `:port` or `:flight_port` above 65535 and an
  empty `:host`, or one with a blank or control character; each failed later, at the first
  request, far from the option. They are now validation errors. A host that is a name, an IPv4 address, a bracketed IPv6 address or
  non-ASCII text is still accepted.
- **`ResponseParser.parse/2` raised on a body it could not read**: a CSV body that is not
  CSV (a proxy's HTML error page, a body cut off inside a quoted cell) raised
  `NimbleCSV.ParseError`, and a JSON array or JSONL line holding something other than an object
  raised `FunctionClauseError`, out of `query_sql`/`query_influxql`/`query_flux`. They are now
  `{:error, {:csv_parse_error, message}}` and `{:error, {:unexpected_json, value}}`; a streamed
  line that is not an object raises `InfluxElixir.StreamError` (`kind: :decode`) as a line
  that is not JSON already did.
- **`BatchWriter` dropped batches on 408 and 429**: every 4xx was discarded as the batch's own
  fault, including 408 (request timeout) and 429 (too many requests), which ask the client to
  try later. A batch refused while the server was busy was lost. Both are now retried like a
  5xx, with the same backoff and `:max_retries`; any other 4xx is still discarded.
- **Names and parameters that are not UTF-8**: `Local.create_token` raised on a token name
  that is not UTF-8, `delete_database` quoted the bytes into its 404, and `create_bucket`
  accepted such a name; every database, bucket and token name that is not UTF-8 is now refused
  by name. A query parameter whose name is not UTF-8 is `{:invalid_param, name,
  :unsupported_key}` for both clients (`Client.HTTP` could not have written it as JSON).
- **`Client.Local` SQL: IN pairs under NOT, regex the crate reads differently, float
  aggregates in store order**: `NOT (i IN (NULL) AND i IN (2))` and `NOT (i IN (0) AND
  i IN (1, 2))` kept three-valued logic where the engine folds the contradiction (256 rows for
  Core's 300); such pairs under `NOT`/`OR` are refused by name. `\v`, possessive quantifiers
  (`a++a`), `(?m)` or `\z` beside text with a newline, whitespace inside a counted repetition
  and huge nested repetitions are refused (they answered PCRE's matches); a non-ASCII escape
  is the engine's `unrecognized escape sequence`. The fixed scan order for float aggregates is
  gone: the engine's own float `sum` differs from run to run, and the order cost 2.5 times the
  work. `NULL = NULL` over a CTE, `OFFSET` on a one-row aggregate and `ORDER BY NULL` answer as
  the engine does; `LIKE ... ESCAPE '\'` and `LIKE 'w' || '%'` are answered again. A deep call
  nest in an `INSERT` was re-typed at every level (800 levels 28.6M to 9.7M reductions), and a
  long non-ASCII word is tokenized 5 times faster.
- **`Client.Local` InfluxQL: operators with no operand, `fill()` arguments, invalid UTF-8**:
  `WHERE f OR =~ /a/` and `(x AND )` answered `[]`; they are the engine's `invalid
  conditional expression` at the operator. A call's arguments in a `WHERE` are read as the
  engine reads them (`fill(+)` is its `Nom` failure, not the call error), the leftmost parse
  error wins across clauses, and `fill(-\f1)` is an invalid `FILL` option. InfluxQL and Flux
  text that is not valid UTF-8, and such a database name, raised `ArgumentError`; they are
  refused by name.
- **Tests: load-sensitive bounds, atoms, cost and clocks**: three tests failed under heavy load
  on Finch's 5-second pool start and checkout and a 30-second await; they no longer depend on
  either. The atom test covers Flux, line protocol, admin names and query parameters. Every
  cost test has a lower bound and pins the refusal it measures; batch-writer refutations stop
  the writer first; telemetry no longer brackets the wall clock.
- **`Client.Local` SQL: no raise on a stray character after a cast, pruning only by verified
  folds, unverified regex refused**: `n::int # a` raised `MatchError`; it is refused by name.
  `n IN (NULL, 1) AND n = 2` was counted as a one-element list and answered `[]` where the
  engine reports a negation error; lists are counted as written, `IN` lists nested one level
  right fold as the engine folds them, and NULL folds the double has not verified are refused
  by name. A regex construct the engine's crate reads differently from PCRE (`[a&&b]`,
  `(?>a)`, `\b{start}`, `\p{Greek}`, `\w` over non-ASCII text, ...) is refused by name; it
  answered PCRE's matches. `s ~ 'v' || '1'` took the text between the first and last quote
  as the pattern; it is refused. `INTERVAL '+N days'` and padded intervals are the engine's
  syntax error. A CTE no longer captures `iox.m`; a CTE's negation is pruned under an empty
  outer query. Float `sum`/`avg` and `var`/`stddev` were read in a scan order (tags, then
  time; withdrawn in the next review).
  `SELECT *` no longer counts the select list's columns over every row (+15% removed).
- **`Client.Local` InfluxQL: `fill()` behind or inside a condition, `GROUP BY` beside a
  `WHERE`, bare operands beside constants, the sign of a `fill()` number**: a `fill(` where an
  operand is wanted (`WHERE fill(1)`, `WHERE n > 1 AND fill(1)`) is Core's `invalid expression,
  the only valid function calls are ...` at the call (it answered all rows, and an
  `invalid conditional expression` at the connective); a `fill()` that follows a whole
  condition ends it, and what stands behind (`fill(2)`, `GROUP BY host`, `= 2`, any word) is
  left over from where it starts; an unclosed `fill(` is `invalid FILL option` at the end of
  the parenthesis, and of a `fill()` option and a later bad `LIMIT` / `ORDER BY` operand the
  leftmost is the error. `fill(- 1)` is minus one (a sign may stand apart from its digits).
  `WHERE c GROUP BY * LIMIT x` (and `/re/`) read the raw text of the clause it had blanked
  and answered a `Nom` error at the `GROUP`; it is the `LIMIT` error. A comparison of
  constants, and of a column the measurement lacks with a number, beside a bare operand no
  longer refuses the whole condition (Core answers `[]`; 616 of the 645 statements of the
  second corpus that 6e5b8fd had begun to refuse), a bare string beside the latter is
  refused by name (Core's `Cannot infer common argument type`), a string constant under
  `=~` / `!~` keeps no point, and `(true)` or a missing column beside a `time` comparison is
  the 500 `invalid expr stack`. `fill(n)` drops the rows no column holds a value in (`f + n`
  where one is missing), as Core does. The error of a clause is carried with its position
  (no more reading it back out of the body), and a second statement that does not parse is
  the error before the planner's `SLIMIT` 405. A 1 800-statement random corpus against Core:
  no wrong answer left that is not a refusal or Core's own clock.
- **`Client.Local` DML: linear tokenizing, no raise, refusals split by cause**: the SQL
  tokenizer read each word with a regex over the rest of the text (which validates all of it
  as UTF-8 each time), so an `UPDATE`, a `DELETE` or an `INSERT ... SELECT` of a chain of `n`
  words cost the square of `n` (1600 terms cost 7.3 times 400); it walks the word's bytes and
  costs 3.95 times. An arithmetic operator over two tags in an operand is the planner's
  `Cannot coerce arithmetic expression ...` again (it was refused by name; verified against
  Core in 2528 shapes), and a statement cut by a `;` inside a value the double cannot read
  (`INSERT INTO m (f) VALUES ((CASE WHEN n THEN 1 ; END))`) is refused by name instead of
  raising. The coarse refusals of a `WHERE` that is no boolean, of an unknown function and of
  two select items with one name say what they stopped at.
- **`Client.Local` INSERT / UPDATE / DELETE: planned in linear time, `ORDER BY` in
  calls, the names of an `INSERT ... SELECT`, one table resolver**: a chain of
  `||` was typed once for every prefix of it (100 terms: 279 ms in an `INSERT`,
  315 ms in an `UPDATE`; 400 terms: 5 s); it is typed once per link, and the
  text a chain is planned as nests no deeper than one pair of parentheses. An
  array or map literal in `VALUES` (`ARRAY[1,2]`, `[1,2][1]`, `{a: 1}`) is one
  cell and not a parse error, an `ORDER BY` inside a call
  (`first_value(n ORDER BY time)`, `count(* ORDER BY n)`) is read, and a `;`
  in the middle of a statement gives the parser's own error for the statement
  that stops short (`UPDATE m SET v = ; 1`, `INSERT INTO m (v) ; VALUES (1)`).
  The items of an `INSERT ... SELECT` are compared by name: two items with one
  name are the planner's `Projections require unique expression names ...`
  (literals, columns, aliases, operators, casts and the common calls are printed
  as the planner prints them, and an item whose name the double cannot print is
  refused by name), the errors of several items are the one error that holds
  them all (400 when each is the planner's own, else 500: `SELECT $0, host`,
  `SELECT CAST(1 AS UUID), CAST(2 AS UUID)`), `SELECT *` with no table is an
  error, a column of the table named as another item is ambiguous, an aggregate
  beside a column is refused, and the type and null-ness errors of an item come
  before the count of the items. A `CAST` to a timestamp, a `||` and a unary `+`
  find the type of their operand where they stand (a row of values that starts with
  anything but a name or a literal is the engine's `Only identifiers and literals are
  supported in tuples`, a type in the column list of a table alias that never closes is
  the parser's error at the type, a name the table lacks inside
  `CAST(v AS TIMESTAMP)` is found before the one beside it), the type of a cast
  is read before what it casts, a `TRY_CAST` types nothing it holds, an
  aggregate under a test is not typed, a placeholder has no type inside the
  operand of a `||`, a placeholder beside an operand that fails to type is
  refused, and a number above the largest `Int64` is a `UInt64`. `SQLTable`
  resolves the table of a statement and of a query (`locate/1`), lists the
  columns of the engine's own tables once (`engine_columns/2`) and words the
  not-found and compound-name errors once, so `SELECT * FROM system.nosuch` is
  the planner's `table 'public.system.nosuch' not found`. A single `INSERT` or
  `DELETE` is no longer tokenized and checked a second time before it is planned
  (an `INSERT` of 2000 rows: 108M reductions, 1.34 s, to 78M, 0.97 s). The contract asks the double for
  the system tables in either edition (`catalog_system/0`) and a real server only
  when it is a Core.
- **`Client.Local` InfluxQL: no atom from the text, the planner's order of
  errors, and the operands of `AND` / `OR`**: `SELECT v FROM m SLIMIT x` as the
  first statement of a VM raised `ArgumentError` (`String.to_existing_atom` on
  the clause word; the clause words are literals now, and `SOFFSET x` is worded
  as the `SLIMIT` clause as on Core); of two bad operands the leftmost is the
  error, and the first clause out of the engine's order is the parse error at its
  start (`... fill(null) SLIMIT 1 LIMIT 2 OFFSET 1`). The errors of rewriting
  the statement (a constant alone in parentheses, `n * (-3)`, `mixing aggregate
  and non-aggregate columns`, a transform of a field in a `GROUP BY time`) come
  before the `WHERE`'s, a select list that reads no field is empty whatever the
  `WHERE` holds (`SELECT count(host) ... WHERE host`), and the `WHERE`'s
  comparison that cannot be typed (`UInt64 >= Boolean`) comes before the select
  list's (`cannot use / between an integer and unsigned`). A field, constant or
  tag inside `AND`/`OR` is typed leaves first as the planner types it, for pairs,
  chains of three or more and groups (a pair with such an operand keeps no point;
  unsigned operands and two numbers are its `Cannot infer common argument type`
  error); `fill(n)` of a plain select fills the number columns a row lacks, of a
  selector over a string or boolean column is the engine's `no conversion`
  error; aggregates of a tag and of a boolean are the engine's coercion errors.
  The planner contract pins 432 statements of these (`InfluxQLDefectCases`).
- **`Client.Local` SQL: the order of the engine's errors, exact number folding,
  and refusals that say why**: the stages at which Core finds a query's errors
  (plan build, placeholders, the analyzer's `WHERE`, aggregate, `HAVING`, select
  and `ORDER BY`, then the optimizer and the physical plan) are one ordered table
  (`SQLStage`) in place of float ranks; an unbound `$n` is found after the
  select list's planner errors and before the analyzer's; a `HAVING`'s plan
  errors come before every `WHERE` coercion error; numbers fold pairwise with
  Core's exact types (`Int64` with `UInt64` is `Decimal128(20, 0)`, that with a
  `Float64` `Decimal128(35, 15)`), so `avg`/`sum`/`stddev` of `coalesce(tag, n)`
  answer as Core does; `IN`/`BETWEEN` with `NULL` operands, `HAVING NOT y`,
  `-3::text`, `first_value(1e3 ...)`, `BETWEEN` with `::` casts, a negation under
  a relation the optimizer proves empty and `count(DISTINCT ...)` names are Core's;
  a mid-statement `;` is the parser's error at the `;`, `DELETE FROM (` and
  `INSERT INTO t ;` are its errors, and `=>` is one token; `FROM main`, `SET
  TIME ZONE`, `?` and a `DELETE` of a subquery are refused by name. Typing a
  chain of N operators is linear again (`i+i+..` x 6400: 2.2 s to 0.63 s). The
  refusal tables pin each case's exact reason, and the ratchet compares it.
- **`Client.Local` SQL typed an expression in three ways and answered what
  Core refuses**: one table (`SQLExprType`) now decides every type, with an
  exact memo keyed by the node; `-(n < 1)`, `-coalesce(s, 'x')`, `-CASE ...`
  and a unary plus of a non-number are the `Negation only supports ...` 400;
  `abs(coalesce(n, 1)) + 's'` names `Int64`; a `HAVING` that reads a select
  alias types it (`abs(y)` of `max(s)` was an `ArgumentError`; `y + 1 > 1`
  answered `[]`) and binds its placeholders (`HAVING count(*) > $1` answered
  `[]`), which the planner meets in its own order; an `ORDER BY` name that is a
  select item's output is that item; the select list's coercion errors come
  after the planner's, the operands of a `||` fail as the planner's, and a
  `WHERE` that is one typed non-boolean expression is refused first, as on
  Core; `time IS [NOT] DISTINCT FROM '<timestamp>'` compares the instants and
  `IS DISTINCT FROM`'s right side is the rest of the expression; `COALESCE`,
  `NULLIF`, `GREATEST` and `LEAST` of a number and text are typed as the
  number; a leading `;` before `INSERT`/`UPDATE` no longer raises and `UPDATE`
  is read by an operand parser (aliases, case-sensitive targets, qualified
  field lists, `abs` of a non-number); `GRANT ROLE`, `DATABASE ROLE`, `TO
  SHARE`/`APPLICATION` are the engine's 405; `SELECT DISTINCT ... HAVING ...
  ORDER BY upper(host)` answers; a `HAVING` of 900 terms costs 24 M reductions
  (951 M).
- **`Client.Local` SQL: the random-expression regressions and the `UPDATE`
  modules' coverage**: a tag beside a number (`coalesce(host, 1)`) is
  `Dictionary(Int32, Int64)`, an `Int64` with a `UInt64` in `COALESCE`,
  `NULLIF`, `GREATEST` and `LEAST` a decimal computed as Core does, a `CASE` of
  text and a timestamp a timestamp; the errors of a predicate are found in the
  engine's order (the `AND`s, `OR`s, operators and calls left to right, the
  `NOT`, `IN`, `LIKE` and `CASE` coercions after them); `WHERE ok = s` and `WHERE
  u >= ok` (two columns, one a boolean) were answered `[]` and are the planning
  error; `NULL IN (true, 1)` is the error; `length(coalesce(s, 'a'))` is named as
  Core names it; `NOT 0` under `IS NULL` no longer raises; `INSERT ... VALUES`
  counts the rows against its column list; `UPDATE` reads a string as an alias,
  checks a `LIKE`'s escape and no longer words a trailing dot as a name. The
  `UPDATE`/`INSERT` modules are covered to 100% by contract cases with Core's
  answers.
- **`Client.Local` InfluxQL kept no point for an unsigned field beside text**
  (`u + s = 1`), where the engine's error is `Cannot coerce arithmetic
  expression UInt64 + Utf8`; `true / abs(time)` raised. Column names,
  `LIMIT`/`OFFSET` per column and the duplicate-name error now come from one
  projection plan in the engine's order: `time AS n, *` keeps the time,
  `usage AS host, top(n, host, 2)` names the tag `host_1`, and `top()` beside
  plain fields counts per column. A descending `top()`/`bottom()` tie goes
  to the later point, as on the engine.
- **`Client.Local` InfluxQL counted missing fields and compared mismatched
  kinds**: `count()` of a field the measurement lacks is omitted (it was a
  `0`), still taking its name
  (`count(nosuch), count(v)` is `count_1`); a comparison between kinds that do
  not compare (a number against a string, a boolean or a tag, strings and
  booleans in order, two tags, a regular expression against a number) keeps no
  point whatever the sides are (`abs(1) != 'x'`, `n / 0 = 'x'`, `(s) != 0`,
  `abs(n) < true`); an unsigned side against a boolean is the planner's
  `UInt64` 400; `abs()` words its errors as the planner does for a call that
  is the whole condition or part of one; `top()` and `bottom()` number the
  tag columns beside them as the engine does (`top(v, 1), host GROUP BY host`
  has `host` once; `top(v, host, 1) AS host_1 ... GROUP BY host` is the
  `Projections require unique expression names` 400), answer the points with
  no value after those that have one when a field is beside them, and answer
  the schema error for an aliased `time` or a field the measurement lacks;
  `(s)`, `+s`, `(b)` and `(host)` are the column; `*` beside a `time` column
  that takes a field's name numbers the later of the two; one typed
  arithmetic kernel serves the select list and the `WHERE`.
- **`Client.Local` InfluxQL aggregates of `time` read every point** (0.1.41).
  `max(time), count(s)` is the latest point that has an `s` (as are `first`,
  `last`, `min`, `mode` and `count(distinct(time))`, in a series, a bucket and
  beside plain columns or expressions); a series or bucket with no such point
  is not answered; `fill(0)` fills a time with the epoch; `count()` of a field
  no point holds is `0` beside another value, and `count(*)` lists every
  field of the measurement. Arithmetic with a time, a boolean or a string
  (`max(time) - min(time)`, `v + true`) is the engine's `incompatible
  operands` 400, and `abs(min(time))` answers nothing instead of a 500.
- **`Client.Local` InfluxQL `WHERE` answered strings, divisions and calls the
  engine does not**: `'a' + 'a' = 'aa'` and `s + s = 'xx'` concatenate, a
  string, boolean or tag under any other operator is null (`s + 1`, `-b`),
  `/ 0` is `0` (it closed the connection, or kept every point), `abs()` is
  computed and its misuse is the planner's 400, a sign before a string or
  boolean or a second one before a name is the parse error, a comment is
  echoed as written; every other function is refused by name (it answered
  `[]`).
- **`Client.Local` InfluxQL**: a regex with an unknown flag in `FROM`, the
  select list, `GROUP BY` or a function argument is the planner's 400 (it was
  the `WHERE` 500); `SELECT *, *` and `*` beside columns number their names;
  `top(v, host, 1) ... GROUP BY host` has `host_1`; `AS 1`, `mean((v))`,
  `mean(v + 1)` and `top(v, *::tag, 2)` are the engine's errors; `SELECT *
  ... GROUP BY /host/` has only the grouped tags; `SHOW TAG KEYS WHERE time
  != x` over a measurement with no tag is the time error; an aggregate
  stamped with a bound that is not a whole microsecond (`time >
  1700000000000000000`) answers the microsecond `Client.HTTP` reads from the
  engine.
- **`Client.Local` raised `ArithmeticError` on InfluxQL transforms** (0.1.41).
  `derivative(v, 0s)`, `elapsed(v, 0s)` and `moving_average(v, 0)` now give
  the engine's 400 ("duration argument must be positive", "moving_average
  window must be greater than 1"), and `moving_average(v, 1)` no longer
  answers. A float overflow in `cumulative_sum`, `derivative`, `difference`,
  `moving_average`, `integral`, `median` or `stddev` is a null, and integer
  `difference`/`moving_average` wrap as the engine does.
- **`Client.Local` InfluxQL returned no rows where the engine answers**
  (0.1.41): `count(/re/)`, `count(*::field)`, `mode(*)`, `mode(/re/)`,
  `elapsed(*)` and `elapsed` of a boolean field. An unknown function in a
  wildcard is now refused by name instead of answering `[]`.
- **`Client.Local` accepted InfluxQL the engine rejects** (0.1.41):
  `host = /re/`, a regex with flags, `percentile(/re/, n)`, `top` of a tag,
  a bare constant as a `SHOW … WHERE`; and refused a `SHOW TAG VALUES` `OR`
  on a missing column that 0.1.40 answered.
- **`Client.Local` SQL gave engine-shaped errors the engine does not give**
  (0.1.41) for `left()`/`right()`, a `HAVING` on an alias, a keyword alias,
  `1_000`/`1e`/`0b1`, `count(*`, `5 div 2`, `SELECT … INTO`, `USE`, and
  `SELECT 1; DELETE FROM`; these now answer or give the engine's own error.
  `selector_max(n, time) + 1`, `sum(NULL)`, `avg(NULL)` and an aggregate of
  a mistyped `CASE` give the engine's planning error, and an expression over
  `MIN(NULL)`/`MAX(NULL)` is refused by name.
- **Queries against a database with a retention were up to 7× slower**
  (0.1.41); they now cost about the same as any other database.
- **`Client.Local` InfluxQL dropped a `min(time)`/`max(time)` column**
  beside another aggregate, and `WHERE - host` was a planner error where the
  engine answers `[]` (a tag under arithmetic is null).
- **`Client.Local` SQL read `INTO` and `AS` used as column names as clauses**,
  resolved a qualified `HAVING`/`ORDER BY` name (`cpu.c`) as a select alias,
  answered `left(NULL, 1.5)` where the engine errors, and raised on
  `selector_max(...) || 'a'` and on some malformed InfluxQL select lists.
  Numbers such as `1L` and `0XFF` are read as the engine reads them (one
  definition of a number token now serves every SQL reader).
- **`Client.Local` printed a token created on a whole second as `….000Z`**;
  the engine prints `…Z` with no fraction (it is to the millisecond
  otherwise).
- **`Client.Local` SQL aggregate queries scanned every point** to list
  columns an `ORDER BY` might name, even with no `ORDER BY` (`count(*)` cost
  8.8×); they are back to their earlier cost.
- **`Client.Local` SQL raised on a selector under a text function**
  (`length(selector_first(s, time))`) and answered selector shapes the
  engine rejects (`selector_max(v, v)`, a selector in `CASE` or compared in
  `HAVING`); these are the engine's errors now. `selector_first(host, time)`
  returned no value for a tag.
- **`Client.Local` SQL refused `GRANT ALL`, `MERGE` and `NULL - time`**, which
  0.1.41 answered as the engine does, and answered `substr(NULL, 'a')`,
  `NULL || 1`, `host || n` and `count(distinct -1)` differently from the
  engine; statements the engine does not run (`CREATE SEQUENCE`, `DROP INDEX`,
  `create trigger t`) now carry its exact wording.
- **`Client.Local` SQL gave `||` the precedence of `+`**: `'a' || 1 + 2`
  answered `"a3"`; it binds like `*`, as on the engine, so that is the
  engine's coercion error. `SELECT DISTINCT … HAVING` ignored the `HAVING`.
- **`Client.Local` SQL read SQL words in `UPDATE` as columns**
  (`… SET n = CASE …` gave "No field named case"). `UPDATE`, `GRANT`,
  `REVOKE`, `DENY` and `DESC` now answer only the shapes verified against
  the engine and refuse the rest by name; `||`, `LIKE`, `IS DISTINCT FROM`
  and aggregates of a computed `NULL` follow the engine's typing.
- **`Client.Local` raised on a table name of about 4,100 characters** or a
  `LIKE` pattern past about 64,000, and an expression of hundreds of
  operators took seconds to type (900 terms: 5 s); these are refusals by name
  and a single typing pass. A `HAVING` naming a select alias several times
  read the table's columns once per name.
- **`mix test` chose the wrong tests** for an absolute or `./` path, a path
  outside `test/`, `--only=v2`, an `--include` of an integration tag
  without a path, and a path after a switch it did not know
  (`--no-compile test/x_test.exs` ran the whole suite), and an option's value
  that names a directory (`--exclude lib`) was taken for a path. The rule is
  now `mix/test_args.ex`, with its own test: known switches and their values
  are skipped, and every other argument is a path when it is one.
- **`Client.Local` InfluxQL: ties, unsigned booleans, conditions that are no
  boolean, the order of errors and quotient windows** (each verified against
  Core 3.10.1, pinned in `InfluxQLOrderCases`): `top(v, host, n)` and
  `bottom(v, host, n)` rank the points they chose by their own times, not by the
  times their series began at (`v = 9` at 5s of `b`, 6s of `c`, 8s of `a`:
  `top(v, host, 2)` is `b` and `c`; descending, `a` and `c`); an unsigned field
  or a number made of one against a boolean field, in either order and with any
  operator, is `Cannot infer common argument type for comparison operation
  UInt64 = Boolean` with no `type_coercion` prefix (it was `Int64`), a tag over
  an unsigned field (`host > u`) compares as text and keeps every point that has
  the unsigned value, and the error comes after the select list's and before
  the `LIMIT`'s; a condition that is a number made of an unsigned field (`-u`,
  `u + 1`, `abs(u)`) is `Boolean AND UInt64`, and with a `tz()` clause the
  planner's filter error (`Cannot create filter with non-boolean predicate
  'Int64(0)' returning Int64`, the arithmetic ones refused by name); a
  comparison of the `time` beside an operand that is no boolean, a boolean field
  included, is the 500 `invalid expr stack`; the operands of an expression that
  cannot be typed (`-f + time, -0.0`) are the error before the condition is
  split and before `field must contain at least one variable`, and the second
  `top()` is the error of the selectors that cannot be combined before a
  constant that follows it; `fill(none)` and `fill(linear)` of a grouping with
  nothing to aggregate are the fill error; `LIMIT` and `OFFSET` of a column that
  is a quotient (`sum(f) / count(f) ... GROUP BY time(1m)`) do not count the
  buckets where it is null.
- **Contract and unit tests of the double's own tests**: the cost test of a
  `HAVING` that names an alias compares the cost of one more reference over a
  table of 1500 and of 6000 rows (a re-read of the columns per reference costs
  3.6 times as much on the larger table; the correct code 0.8), the store-lock
  tests release or kill the holder only once the waiter is contending for the
  lock, the case-table test folds blanks beside operators and SQL comments into
  a statement's identity (not the regular expressions of InfluxQL), checks that
  a pin's spellings differ in what the pin says, and lists the SQL spellings
  still waiting to be taken out of the SQL tables, and the `mix test` switch
  list is checked against the switches `mix test` documents.

### Changed
- The integration one-liners pin `influxdb:3.10.1-core`, the version the
  exact engine bodies were verified against, and start it with
  `--wal-snapshot-size 100000`: Core 3.10.1 panics ("timestamp wraparound")
  when it snapshots a point near the largest timestamp, which the contracts
  write, and its writes then hang until restart. With a 10 ms WAL flush a
  suite reached that snapshot within one run.
- One server's integration suite is run with `mix test --only v3_core` (or
  `v2`); `--include integration` selects every server's.
- Contract case tables report every mismatch; tables that accept a refusal
  by name pin exactly which cases are refused, so a regression to "refused"
  fails naming the case. Line-protocol errors, including the 10,000-line
  chunk payloads, are pinned once, in a contract run on both engines.

## [0.1.41] - 2026-10-03

### Added
- **`Client.Local` InfluxQL: the functions and clauses dashboards send.**
  `GROUP BY *`, `/re/`, fields and `::type`, with the engine's parse errors at
  their positions (`GROUP BY time(`, `fill(previous`, a trailing comma, ...);
  `percentile`, `mode`, `top`, `bottom`, `integral`, `abs round floor ceil sqrt
  ln log pow`, the transforms `derivative`, `non_negative_derivative`,
  `difference`, `non_negative_difference`, `cumulative_sum`, `moving_average`
  and `elapsed` (of fields, and of aggregates in a `GROUP BY time`, with the
  engine's scan of the bucket before the range), `F(*)`, `F(/re/)`,
  `*::field`, `*::tag`, `/re/` columns, `FROM` with several names or `/re/`,
  `first`/`last`/`min`/`max` of booleans, `/* */` comments, `tz('UTC')`,
  `SLIMIT`/`SOFFSET` (the engine's 405) and `SHOW MEASUREMENTS | TAG KEYS |
  FIELD KEYS | TAG VALUES | RETENTION POLICIES` with `ON`, `FROM`, `WITH`,
  `WHERE`, `LIMIT` and `OFFSET`. A look-around or atomic group in a regular
  expression is the engine's 500. A Grafana-style corpus of 167 statements
  went from 62 refusals of what the engine answers to 4.
- `config :influx_elixir, :local_influxql_max_rows` (default 2,000,000) sets the
  most rows of a `GROUP BY time` series `Client.Local` will hold.
- **`Client.Local` SQL: the expressions dashboards send.** Aggregate
  arithmetic (`sum(n) / count(n)`, `max(x) - min(x)`), `HAVING`, `CASE`,
  `COALESCE`, `NULLIF`, `GREATEST`, `LEAST`, `lower`, `upper`, `length`,
  `substr`, `starts_with`, `sqrt`, `ln`, `log`, `pow` (in `WHERE` too),
  `IS [NOT] DISTINCT FROM`, `IS [NOT] TRUE`, an alias without `AS`, `SELECT`
  without `FROM`, `information_schema.tables`/`columns`/`schemata`,
  `SHOW TABLES`/`COLUMNS` and `iox.`/`public.iox.` table names, with the
  engine's names, types and errors. A 162-query dashboard corpus went from 93
  refusals of what the engine answers to 37; what stays refused is listed in
  the testing guide. Aggregates carry their result types, so `sum(n) + host`
  is the engine's coercion error; a `CASE` with a text `WHEN` compares as
  text; `n == 1`, `SELECT ALL`, `FETCH FIRST`, `OFFSET n ROWS`, backtick
  names, `FROM (t)` and `FROM a, b` are read as the engine reads them, and
  parser errors are positioned on the statement as written.
- **`Client.Local` InfluxQL `GROUP BY time(every[, offset])` with `fill()`.**
  Every bucket of the range is answered (buckets start at multiples of
  `every` from the epoch, shifted by `offset`; the range is the `WHERE`
  bounds, from the first point of the series to `now()` without them);
  `fill(null)`, `none`, `previous`, `linear` (an integer truncated toward
  zero) and a number cast to the column's type. `median`, `spread`, `stddev`
  and `count(distinct(f))` are answered, and arithmetic in the select list
  (`usage + 1`, `-n`, `sum(n) / count(n)`, `n::float`, `n::integer`), with the
  engine's column names, types and planning errors. `fill()` without a
  `GROUP BY`, `min`/`max` of strings and the engine's errors for `mean`,
  `sum`, `median`, `spread` and `stddev` of a string field are answered.
- Time comparisons: quoted times with an offset (`'… +0000'`, `+01:00`,
  `UTC`), compound durations (`1h30m`), and `+`/`-` of quoted times,
  durations, integers and `now()` (`time > '…Z' - 1h30m`, `now() - 1`,
  sub-second durations).

### Changed
- **`Client.Local`'s internals are organised by area.** `Client.Local` is the
  facade; the work is in modules under `client/local/` grouped as `sql/`,
  `influxql/`, `line_protocol/`, `flux/`, `store/`, `write/`, `admin/` and
  `shared/`. They are hidden from the HexDocs sidebar (`@moduledoc false`);
  the published modules are grouped by role. Duration units, 64-bit limits
  and column type names each have one definition, and the InfluxQL modules
  have no runtime cycles.
- **Test support.** One `InfluxElixir.TestServer` (a black-hole and a
  test-answered listener) and shared helpers for polling, telemetry and
  token shapes replace copies in several test files; tests that wrote
  untimed points now write timestamps and compare whole rows.
- **Test suite layout.** Each contract runs as per-part async modules
  (`test/influx_elixir/client/contract_local/<profile>/`,
  `test/integration/contract_<profile>/`): `mix test` takes 8-10 s instead
  of 27-41 s, and a plain `mix test` no longer compiles the integration
  modules (`INTEGRATION=1`, or an explicit `test/integration` path, includes
  them). The integration one-liners start Core with
  `--wal-flush-interval 10ms`, since a write is answered when the WAL
  flushes: the Core suite takes 18 s instead of 8½ minutes.

### Fixed
- **`Client.Local` discarded a v3 database's `retention:`.** On Core a
  database created with `retention_period: "1h"` accepts a point of any age
  (204, whatever `accept_partial` says) and hides expired data from SQL,
  InfluxQL and `SHOW TAG VALUES`, a 10-minute chunk of a table at a time: an
  expired point is shown for as long as the newest point of its chunk is.
  Tables and columns stay in the schema. `SHOW RETENTION POLICIES` prints the
  period (`1h0m0s`, `168h0m0s`, `30s`; `0s` for none). The double returned
  every row and always `0s`; it now keeps the period in whole seconds and
  applies all of this. A period of `"0"` (or under a second) is a retention of
  zero, not none: every point before now is hidden, as on Core. Creating a
  database that exists keeps its retention. Verified against Core;
  Enterprise's was not. See
  `docs/design/2026-10-03_local-database-retention.md`.
- **`Client.Local` InfluxQL found no rows for an `OR` naming a column the
  measurement lacks** (`host = 'a' OR zone = 'z'`); such a comparison is now
  false, as on the engine. Refusals no longer say "invalid statement" for
  statements the engine answers.
- **`Client.Local` SQL answered with error bodies the engine does not give**
  for qualified table names, `information_schema`, an empty `WHERE`, a
  trailing `ORDER BY`, a non-boolean `WHERE`, `LIKE` on `time` and
  `GROUP BY ()`; it now answers, or gives the engine's parser and planner
  errors.
- **The Hex package carried the wrong files.** `files:` sat outside
  `package()` in `mix.exs`, so Hex used its default list: 0.1.40 and earlier
  shipped `priv/plts/dialyzer.plt` and `.formatter.exs` and left out
  `usage-rules.md` and `usage-rules/`. The package now holds `lib/`, the
  README, LICENSE, CHANGELOG and the usage rules.
- **`Client.Local` InfluxQL refused `OR` with an unsigned field** (`u > 5 OR
  i < 0`, `h = 'c' OR u > 5`); the engine answers it. The comparisons that
  need the engine's unsigned rules are now a column of the point that the SQL
  reads, so `AND`, `OR` and parentheses combine them.
- **`Client.Local` InfluxQL regular expressions on string fields matched
  nothing.** `msg =~ /m/` and `msg !~ /m0/` now match string values; a
  backslash before a letter other than `d w s D S W p P x` is dropped, as the
  engine does (`\b` is `b`), and `\\/` no longer ends a regular expression.
- **0.1.40 shipped a stray script, `lib/influx_elixir/client/local/tmp_edit.exs`,
  in the package.** It is removed. It was never compiled or loaded.
- **`Client.Local` queries were 30-100% slower in 0.1.40 than in 0.1.39**
  at 100k points (`SELECT *`, numeric `WHERE`, every InfluxQL query). Each
  query scanned every point for column names an `ORDER BY` position might
  need, converted every result cell, and made a second pass for column
  types; InfluxQL lost its `SELECT *` fast path. They are back within 10%
  of 0.1.39.
- **`Client.Local` SQL runs what the engine's optimizer leaves.**
  - What the simplifier removes is never evaluated: `x AND false`,
    `x OR true`, absorption (`A AND (A OR B)`), `x = x` and `x IS NULL` of a
    constant, and comparisons with a `NULL` literal.
  - A `CAST` of an integer column to an integer type takes part in the
    empty-range check (`CAST(j AS INT) > 5 AND j < 3` is the engine's
    interval error), as does `col = lit AND 1/0 = 1`.
  - A decimal compared with a float past `1e20` is the optimizer's
    `Decimal128` error; an integer literal past `UInt64` compares as a
    double.
  - `AND`/`OR` whose right operand fails for a row the left one leaves out:
    the engine's outcome depends on how the table is stored (a fresh write
    runs the operand over the whole batch unless the left side keeps under a
    fifth of it; a persisted table runs the cheaper columns' conjuncts
    first), so the double answers only what is the same in both (a tag
    conjunct that leaves the failing rows out, in either order; a guard that
    keeps no row; a row that reaches the failure) and refuses the rest by
    name. A refusal of the double or a NaN in an operand a row does not
    reach is no failure: `total > 0 AND used / total > 0.5` answers.
  - Unsigned arithmetic, and an integer column's with a float constant, is
    not in the interval analysis (`u + 1 > 5 AND u < 3` is `[]`);
    `i / 0 = 1 AND i > 0` is the division's interval error and
    `i / 0 = 1 AND i < 5` closes the connection.
  - A literal on the left of `IS NULL`, `BETWEEN`, `IN`, `LIKE` is that
    constant; `(n + 1) > 5` and `(n) IS NULL` parse; `(SELECT ...)` is the
    query; statement parser errors print the engine's token (`X'1f'` for
    `0x1f`, `B'1'`, `1e5`, `@@x`) and a bare `UPDATE` or `GRANT` is
    `Expected: ..., found: EOF`.
- **Smaller `Client.Local` SQL fixes:** `ORDER BY a + 1` reads the output
  name `a`; `trunc(x, n)` wraps `n` to Int32 and `round(x, n)` past Int32
  closes the connection, as on the engine; `FOO bar` is the parser's
  `Expected: an SQL statement`; `COMMIT`, `SET`, `PREPARE` and `EXECUTE`
  are `Statement not supported`; `SELECT *, i` is refused by name.
- **InfluxQL in `Client.Local` follows the engine's planner.**
  - An unsigned field makes arithmetic unsigned, so it wraps (`-u < 0` is
    never true, `j > u` casts `j`); `SUM` wraps at its type's range, and a
    float `SUM` past the double range is `null` instead of raising.
  - `not` is a name; a column aliased `time` becomes `time_1`;
    `SELECT time FROM t` is empty; `TIME` is the time in any case.
  - `time = 'a'`, `GROUP BY time`, `WHERE time` and constant select items
    get the engine's planner errors.
  - Parentheses in `WHERE`, unclosed literals, `=~` without a regular
    expression and reserved words after `+`/`-` get the engine's positioned
    parse errors, after a `;` and in `SHOW TAG VALUES` too.
  - Two tags compared (`k = x`) are false for every row.

## [0.1.40] - 2026-10-02

### Fixed
- **`Client.Local` crashed on float overflow.** `f * 1e308 * 1e308`, a
  `sum` past the double range and the like raised `ArithmeticError`; they
  now answer `null` as the engine does, and an infinity compares as a
  number in `WHERE` and `ORDER BY`. A float divided by zero is no longer
  refused. An Int64 `sum` past the range wraps, as on the engine.
- **Unsigned (`UInt64`) fields in `Client.Local` SQL were treated as
  Int64.** `u / 2` gave `2` where the engine gives the decimal `2.5000`;
  `-u` answered where the engine refuses the negation; `u + n` wrapped at
  the wrong width. Unsigned columns now follow the engine's decimal and
  wrap rules.
- **More `Client.Local` SQL answers now match the engine:** `trunc`;
  `(v)` named `v`; an unaliased `1e400` named `Float64(inf)`; `ORDER BY`
  positions on `SELECT *` and their range errors; schema errors before a
  `time` type error; a `time` bound at the last nanosecond. A qualified
  reference to a column both sides of a `CROSS JOIN` have is refused by
  name instead of the engine's "ambiguous" error the engine does not give.
- **InfluxQL in `Client.Local` accepted reserved words.**
  `WHERE tag = 'a'`, `SELECT name`, `GROUP BY key` and the rest of the
  engine's keywords are its positioned parse errors; a failing statement
  after `;` gives that statement's own error; `LIMIT`/`OFFSET` past Int64
  are the engine's range errors; a boolean field compared with a number,
  and a negative number compared with an unsigned field, answer as the
  engine does.
- **A `Client.Local` lock taken again by its holder hung forever.** It now
  raises.
- **`CAST(x AS INTEGER)` in `Client.Local` was a 64-bit integer.** On the
  engine `INTEGER`/`INT` is Int32, `SMALLINT` Int16 and `TINYINT` Int8, so
  arithmetic on them wraps at that width and a constant that does not fit
  is the optimizer's 500. Local now does the same, unwraps a cast compared
  with an integer literal in `WHERE` as the engine's optimizer does, and
  folds a failing constant cast or a negated minimum into the engine's
  500 instead of closing the connection. `FLOAT`/`REAL` (Float32),
  unsigned and `DECIMAL` casts are refused by name.
- **`Client.Local` refused aggregates and expressions without `AS`.**
  `SELECT count(*) FROM t` now answers `[%{"count(*)" => n}]`, and every
  unaliased item is named as the engine names it (`avg(t.v)`,
  `sum(t.v * Int64(2))`, `Int64(1)`).
- **Empty ranges in `Client.Local` SQL returned `[]` where the engine
  fails.** A `time` range the top-level `AND` leaves empty is the engine's
  500 "provided filters on time column did not produce a valid set of
  boundaries"; an empty range on a numeric field is the engine's
  DataFusion internal error, in its three wordings. InfluxQL still answers
  `[]`, as the engine does.
- **More `Client.Local` SQL answers now match InfluxDB 3 Core:**
  - "Valid fields are" lists columns qualified by the table, with the
    select list first for `ORDER BY` and `GROUP BY`;
  - quoted names in the select list are columns;
  - integer literals past UInt64 are Float64, `1e400` is null, and
    `-(9223372036854775808)` is the engine's negation error;
  - `abs` of the Int64 minimum closes the connection, as on the engine;
  - an Int64 divided by a UInt64 parameter is a four-place decimal;
  - UTC aliases (`Zulu`, `UCT`, `Etc/GMT±N`), `EST`/`MST`/`HST` and the
    `:60` leap second are read in timestamps;
  - `NULL = time` matches nothing, and `"r""vt"` prints as `r"vt`.
- **InfluxQL in `Client.Local`:** `GROUP BY r, h` orders series by tag
  key, as the engine does; a doubled sign, an integer overflow, a lone
  `.` and a second statement after `;` give the engine's parse errors at
  its positions.
- **`Client.Local` locks backed off for seconds under contention.**
  Token creation and the database limit used `:global.trans`; 16
  concurrent creates took 4.4 s. They now use a lock key in the store
  that a waiter clears when its holder has died.

- **`Client.Local` slowed to a crawl under concurrent writes.** Eight
  writers of 2,500 lines to one series took 4.5 s, 32 took 20 s, and 50
  timed out at 60 s. A payload's points now go into the store as one
  batched insert, its series keys are claimed by one all-or-nothing
  `insert_new`, and the table has `write_concurrency`. The same writers
  now take 0.05 s, 0.2 s and 0.4 s. Duplicate merging and last-write-wins
  are unchanged.
- **Parsing a large payload no longer spawns an unbounded process.** The
  parse for 2,000 lines or more sized a process for the whole payload, which
  added about 1 GB for 200k lines (8.7 GB for eight at once), and it kept
  running after its caller died. Lines are now parsed 10k at a time, each
  chunk in a process that ends with the chunk: about 170 MB retained and
  380-470 MB at peak for 200k lines, and
  the speed is unchanged.
- **InfluxDB 2 reads of a field with mixed types stopped at the wrong
  group in `Client.Local`.** The engine reads the earliest group's type up
  to the first later group of another type and drops that group and every
  group after it, per measurement and field, across all tag sets. Local
  also returned later groups of the first type. Verified on 2.7.
- **`delete_bucket/2` on `Client.Local` left the bucket's points and
  per-group schema behind.** A bucket created again returned the old
  points, and a write of a new field type was refused with a 422.
- **`Client.Local` accepted a point older than a v2 bucket's retention.**
  2.7 drops it before any shard sees it and answers 422 `partial write:
  dropped N points outside retention policy of duration 2h0m0s - oldest
  point <series key> at <time> dropped because it violates a Retention
  Policy Lower Bound at <now - retention>, newest point ... dropped=N for
  database: <bucket id> for retention policy: autogen`. A failing shard
  group's message replaces it; the other points are written. A v3
  database's `retention:` is still not applied.
- **`Client.Local` SQL matches InfluxDB 3 in more corners.** Verified
  against Core.
  - A huge integer or Decimal param (beyond a double) is the engine's 400
    `number out of range`, not a crash. `params: nil` is accepted, and an
    unusable key or shape is `{:error, {:invalid_param, ...}}`.
  - Int64 arithmetic wraps as the engine's does (`MAX + 1` is `MIN`), and
    `MIN / -1` closes the connection.
  - `E'…'` strings take the engine's backslash escapes.
  - A double-quoted name is always a column. A name that needs its quotes
    is printed as the engine prints it in "No field named".
  - A `time` string Arrow cannot read is the optimizer's 500
    (`Error parsing timestamp from '…': …`), not a 400 about integers.
  - `time = NULL` and a nil `time` param match no rows.
  - `round` keeps the sign of a zero result (`round(-0.3)` is `-0.0`).
- **`Client.Local` InfluxQL.**
  - A series without the `GROUP BY` tag comes last, as on the engine.
  - A number with an exponent, a trailing dot or a hex prefix is the
    engine's parse error.
  - The parse error's position is right when a clause follows `WHERE`.
- **Contract tests no longer assume what the engines leave open.**
  - Row order without `ORDER BY` is not assumed.
  - When several InfluxDB 2 shard groups fail in one write, the engine
    reports one of them, and which one varies between identical writes.
    The contract accepts any of them, and the double reports the
    earliest.
- **HTTP timeout tests could flake under load.** Each wait is now well
  under the timeout a wrong precedence would apply, and well over the one
  under test.
- **`Client.Local` read SQL text its tokenizer would refuse, and ignored
  what the engine ignores.** Verified against Core 3.10.
  - An unterminated `'...'`, `"..."`, `/* ... */` or `$$...$$` is the
    engine's `SQL error: TokenizerError(...)` 400 naming the line and
    column, not an answer.
  - `-- ...` and `/* ... */` (which nest) are comments: a quote inside one
    no longer re-pairs the quotes and drops a `WHERE`.
  - A trailing `;` is accepted, empty statements are nothing, and two
    statements are the engine's 405.
  - `$$...$$` and `$tag$...$tag$` are string literals; `$a$b` is the
    tokenizer's error, as on the engine.
  - A literal that starts with a combining mark was compared as nothing.
  - Identifiers in any script (`"fé"`, `é AS é2`, `count("é")`) are
    columns; only ASCII letters fold to lower case.
- **Parameters are bound, not substituted into the text.** A placeholder
  is a value wherever a value may stand (comparands, `IN` and `BETWEEN`
  items, `LIKE` and regex patterns, expression operands, `LIMIT`,
  `OFFSET`), typed as the engine types the request's JSON: a non-negative
  integer is a `UInt64` (`"time" > $a` with `0` is the engine's type
  error, and an error body no longer carries a private-use character).
  A key spelled `"$a"` no longer binds `$a`, as on the engine.
- **`Client.Local` answers a boolean compared with another type as the
  engine does** (`v = $p` with `true` against an integer column,
  `v IN (1, true)`, `v BETWEEN 1 AND true`), and reports the planner's
  first error in the engine's order: the select list's calls, operators
  and aggregates, then `WHERE`, then `ORDER BY`, a negation last.
- **A parameter that is a JSON object or array** is the engine's 400 from
  `Client.Local`, with the column where its parser stops; a `Decimal` that
  is NaN or an infinity (which has no JSON number) and a value with no JSON
  form are `{:error, {:invalid_param, name, reason}}` from both clients
  instead of invalid JSON or a raise.
- **`Client.Local` line protocol now splits lines the way both engines
  do.** Verified against Core and 2.7.
  - A `"` in a measurement, tag key or tag value is an ordinary byte. It
    used to join the line to the next, losing that line or rejecting the
    write; it now opens a string only as a field value. Lines are split
    with the engines' own `scanLine` rules.
  - A quoted measurement keeps its quotes (`"m"` is the table `"m"`).
  - Each engine's escape rules apply to measurements, tag keys and
    values, and field keys. InfluxDB 2 never collapses `\\`.
  - On InfluxDB 3, an error's `line_number` counts only the lines that
    are not blank or comments, as on the engine.
  - On InfluxDB 2:
    - field types are per shard group;
    - a partial write is reported by one failing group: the engine's
      choice among several varies between identical writes (usually the
      earliest), and the double always reports the earliest;
    - a measurement the engine accepts but never returns is accepted
      and never returned.
  - Refused by name rather than answered differently:
    - an infinite float (`1e999`), which InfluxDB 3 stores as infinity;
    - a repeated tag key, which InfluxDB 3 accepts and then fails every
      query on.
- **Flux in `Client.Local` orders rows by nanosecond.** `first()` and
  `last()` were swapped for points less than a microsecond apart.
  `sort()` and `group()` are refused by name.
- **InfluxDB 2 writes in `Client.Local` were quadratic in shard groups.**
  40k points in 40k hourly groups took 8.6 s; they now take about 0.2 s.

### Changed
- **`Client.Local`'s SQL executor is split into focused modules**
  (`SQLNumber`, `SQLCast`, `SQLEval`, `SQLAggregate`, `SQLCondition`,
  `SQLSort`, `SQLRow`, `SQLTyping`, `SQLPlan`, `SQLSchema`, `SQLGrouping`,
  `SQLJoin`, `SQLRange`, `SQLFold`, with shared `SQLLimits` and
  `SQLPredicates`); `SQLExecutor` keeps the pipeline.
- **Tests compare whole results.** About 150 partial map patterns, which
  ignore extra keys, became exact comparisons; numeric `==` became `===`
  outside the contract modules too; the batch writer's backpressure test
  is driven by a listener the test controls instead of the clock.
- **`Client.Local` store API trimmed.** `Store.measurement?/3`,
  `Store.store_point/3` and `InfluxQL.where_sql/2` are removed and
  `Store.put_database/2` is private; `SQLExecutor.run/2` is
  `run_influxql/2`.
- **Tests compare rows strictly.** `%{"v" => 1} == %{"v" => 1.0}` is true
  in Elixir, so contract assertions now use `===`; unique names carry the
  wall clock so runs on a persistent server never collide; real-server
  cleanup runs in `after`; concurrency tests start their tasks on a
  barrier.
- **`Client.Local`'s SQL parser is split into focused modules:**
  `SQLParser` (entry), `SQLLexer`, `SQLMask`, `SQLLiteral`, `SQLTime`,
  `SQLExpr`, `SQLSelect`, `SQLWhere`, `SQLClauses`, `SQLLimit` and
  `SQLBind`. `sql_parser.ex` drops from 3,027 lines to 694. InfluxQL and
  the line protocol share its quote masking and float rendering.
- **Contract coverage.**
  - Every contract quote keeps its source location, so a failure points
    at the contract line.
  - Tests where Local deliberately differs are tagged
    `:local_divergence`.
  - The SQL contracts also run on the `:v3_enterprise` profile.
  - Test databases and buckets on real servers have unique names and are
    cleaned up.
- **For tests: a parameter key written as `"$name"` no longer binds.**
  InfluxDB 3 reads a parameter's key without the `$`, and a `"$name"`
  key binds nothing there, so a query that passed against `Client.Local`
  failed in production. Write `params: %{name: value}` or
  `%{"name" => value}`.
- **`Client.Local` parses line protocol 3 to 4 times faster.** For
  100k-line payloads:
  - bare lines: 332 → about 130 ms;
  - three tags and four fields: 1752 → about 540 ms.

  A large payload is parsed 10k lines at a time, each chunk in a
  short-lived process, so the caller's heap is left alone.
- **Tests.**
  - Fidelity tests that repeated the contract suite are gone, so each
    fact is pinned once and runs against Local and the real engines.
  - Tests on internal functions are driven through the public API
    instead.
  - The optional-dependency check walks each file's syntax tree.
  - `test/support` compiles without warnings.

## [0.1.39] - 2026-10-01

### Fixed
- **The library failed to compile in a project without `decimal`.** It
  is an optional dependency, but the SQL parser matched `%Decimal{}`,
  which needs the struct at compile time
  (`Decimal.__struct__/1 is undefined`). It now matches
  `%{__struct__: Decimal}`, and a test keeps optional structs out of
  `lib/`.
- **A `Decimal` query parameter was compared as text over HTTP.** Jason
  encodes a Decimal as a JSON string, so `amount >= $p` with
  `Decimal.new("1000.00")` kept 500.0 (`"500.0" >= "1000.00"`), while
  `Client.Local` compared numbers. `Client.HTTP` now sends Decimal
  parameters as JSON numbers, and both clients compare numbers.
- **`Client.Local` gave wrong answers to SQL that InfluxDB 3 answers
  differently.** Each case was verified against Core 3.10.
  - **Quoting and parameters.**
    - `''` inside a literal (`'O''Brien'`) and in `LIKE` patterns was
      not read as a quote.
    - A string parameter containing a quote was injected into the
      query text (`"zzz' OR v > 0 OR name = 'q"` returned every row).
    - Literals containing a comma, an operator or a keyword
      (`IN ('Smith, John')`, `s = 'a>b'`, `'note limit 5'`) were refused
      or cut short.
    - `LIKE`/`ILIKE` matched bytes, not characters.
  - **Nulls and three-valued logic.**
    - `NOT IN (1, NULL)` and `BETWEEN … AND NULL` returned rows.
    - `first_value` dropped a `false` value.
    - Ordered aggregates sorted a null ordering value first.
  - **Grouping and ordering.**
    - `GROUP BY time` returned one row.
    - `DATE_BIN` put negative timestamps in the bucket after.
    - A `DATE_BIN` in the select list that did not match the `GROUP BY`
      was answered with the wrong buckets.
  - **Comparisons.**
    - A float compared with a string literal was rendered as `5.0e3`
      instead of `5000.0`, which gave wrong rows.
    - `WHERE 1 = 1` and `WHERE true` were a schema error or refused.
  - **Plan-time type errors.**
    - Aggregates over strings, booleans, tags or `time` crashed or
      answered (`median(s)` was `"y"`).
    - Arithmetic over a string answered nulls.
    - Each is now the engine's planning error, with the same wording,
      even when no row matches.
  - **Errors in the engine's words** (the double now uses them):
    - bare-integer `time` comparisons;
    - `AVG(time)` and the other `time` aggregates;
    - `DISTINCT … ORDER BY`;
    - negative or non-numeric `LIMIT`/`OFFSET`;
    - `FIRST()`/`LAST()`;
    - `LIKE` over a number;
    - CROSS JOIN ambiguity;
    - ungrouped projections;
    - unknown `format:` values (with the column position);
    - boolean casts;
    - a CTE column named `time`;
    - integer division by zero, which closes the connection.
  - **Crashes, now answered or refused by name:**
    - `DATE_BIN` with a zero interval;
    - `round` with a huge scale;
    - a CTE `time` column holding strings.
  - **Refused by name.** A float divided by zero is infinity on the
    engine, which compares as a number (`WHERE v / 0.0 > 1` keeps every
    row). Elixir cannot hold it, so the double refuses by name instead
    of returning no rows.
  - **Transport error shape.** A `CAST` that cannot be performed now
    returns `%Mint.TransportError{reason: :closed}`, as over HTTP, not
    a bare `:closed`.
- **`Client.Local` line protocol, InfluxQL and Flux now match the
  engines**, verified against Core and 2.7.
  - **Line protocol.**
    - Text after the timestamp (`m v=1 100 200`) is refused, as are
      `v=.5` and `v=5.`, with the engine's messages.
    - InfluxDB 2's parse errors are now its own words (`invalid field
      format`, `missing field value`, `invalid number`, …), and every
      bad line is reported.
  - **InfluxQL.**
    - A literal containing `into` or `fill(` is no longer refused.
    - `time > 0s` and bare-integer nanosecond times are answered.
    - An aggregate's `time` is the `WHERE` lower bound.
    - `LIMIT` and `OFFSET` count per field.
  - **Flux.**
    - A `range` far in the future wraps as the engine's does instead of
      crashing.
    - `start >= stop` is the engine's 400.
  - **Buckets.** `list_buckets` maps carry `type`, `orgID` and shard
    group durations.
- **`Client.Local` concurrency.** A token deleted while it was being
  created could reappear, and concurrent first writes could exceed
  `:v3_core`'s 5-database limit. Both now happen under a lock.

### Changed
- **`Client.Local` InfluxQL `SELECT` is about twice as fast** at 100k
  points. Redundant passes and sorts are gone, `SHOW MEASUREMENTS` reads
  the column index, and a Flux filter on `_measurement` reads only those
  measurements.
- **Tests.** About 55 `local_test.exs` tests that duplicated the contract
  suite or could not fail are gone. Others now assert exact results:
  - error bodies taken from the real servers;
  - `ORDER BY` checked on data written out of order;
  - `DISTINCT` checked with real duplicates.

  New contract modules for the SQL parser, the SQL executor, and
  InfluxQL/Flux/line protocol run against Local and the real engines.

## [0.1.38] - 2026-10-01

### Added
- **`Client.Local` evaluates `abs`, `round`, `floor` and `ceil` in SQL**
  (issue #25), wherever an expression stands: `WHERE`, the select list,
  `ORDER BY`, and an aggregate's argument. `WHERE abs(amount) >=
  $threshold` was refused by name, and before 0.1.37 it was read as a
  column named `abs(amount)`, which returned no rows. The double matches
  InfluxDB 3, verified against Core:
  - `round` rounds half away from zero and takes an optional scale.
  - `round`, `floor` and `ceil` return floats; `abs` keeps the argument's
    type.
  - A null argument gives null.
  - A wrong argument type or count is the planner's error, even when no
    row reaches the call. Its wording depends on the clause the call is
    in.
  - `floor` or `ceil` with a scale is the engine's 405.
- A `WHERE` operand may be an expression in `IS [NOT] NULL` and
  `[NOT] IN (...)` too.

### Changed
- **Breaking: tokens are created and deleted by name, on the endpoints
  InfluxDB 3 serves.** `create_token(conn, description, opts)` and
  `delete_token(conn, id)` called `/api/v3/configure/token` and
  `/api/v3/configure/token/{id}`, which neither Core nor Enterprise
  serves. They never worked against a server.
  - `create_token(conn, name, opts)` makes an admin token, on Core and
    Enterprise.
  - With `permissions: ["db:db1:read,write", ...]` (the CLI's
    `--permission` form) it makes an Enterprise resource token.
  - `expiry_secs:` sets an expiry.
  - The result carries `id`, `name`, `token`, `hash`, `created_at` and
    `expiry`.
  - `delete_token(conn, name)` deletes by name.
  - `Client.Local` answers as the server does, on `:v3_core` too:
    - a taken name is a 409;
    - an unknown name is a 404;
    - deleting `_admin` is a 405;
    - a bad `expiry_secs` is the 400 with its column.

  The admin token path is verified against Core. The resource token's
  request is the one the Enterprise CLI sends; its response is not
  verified, because Enterprise needs a license.

### Fixed
- **`Client.Local` read a literal on the left of a comparison as a column
  name.** `WHERE 1 < f` was the engine's "No field named 1" schema error,
  for a query the engine answers. The comparison is now turned around.

## [0.1.37] - 2026-10-01

### Added
- **`Client.Local` answers more of InfluxQL, as InfluxDB 3 does.** These
  constructs were refused by name and are now answered, verified against
  Core:
  - regular expressions (`tag =~ /re/`, `!~`);
  - relative time (`time > now() - 30m`);
  - double-quoted identifiers;
  - `SHOW TAG VALUES [FROM m] WITH KEY = | != | =~ | !~ | IN (...)
    [WHERE ...]`, with the engine's row per missing key and its default
    24-hour window.

  Arithmetic in the select list, several measurements in `FROM`,
  sub-second durations, and `LIMIT`/`OFFSET` on `SHOW TAG VALUES` are
  still refused by name.
- **`Client.Local` SQL has the regular-expression operators** `~`, `!~`,
  `~*` and `!~*`, with DataFusion's semantics (verified): unanchored, a
  null is unknown, a non-string column is the engine's planning error,
  and an invalid pattern is its 500.

### Fixed
- **`Client.Local` answered some InfluxQL `WHERE` clauses wrongly.** It
  ran InfluxQL's `WHERE` with SQL's null rules, but InfluxQL reads a tag
  a point lacks as the empty string. Verified against Core:
  - `host != 'h1'` dropped points without `host`; the engine keeps them.
  - `host = ''` found nothing; the engine finds those points.
  - `host > 'h0'` compared strings; ordering a tag is always false in
    InfluxQL.
  - `NOT`, which InfluxQL does not have, was answered; the engine
    refuses it as a parse error.
- **Untimed lines of one write became separate points in `Client.Local`.**
  Both engines give every line of a write that has no timestamp the same
  time, the request's, so lines of one series are one point, with fields
  merged and the last write winning. The double stamped each line
  separately and kept them as separate rows. Tests that wrote several
  untimed points of one series and counted rows now write timestamps.
- **`BatchWriter` stopped flushing on its timer after any other flush.**
  A flush at `batch_size`, an explicit `flush/2`, or a `write_sync/3`
  cancelled the interval timer, and nothing restarted it. Points written
  afterwards sat in the buffer until the next full batch or shutdown.
  Every flush now restarts the interval.
- **Killing one connection's supervisor took every connection down.**
  The restart found the killed supervisor's Finch pool and writer still
  registered, failed with `:already_started`, and the repeated failures
  stopped `InfluxElixir.Supervisor`. The restart now waits for those
  names to be released.
- **`query_sql(..., format: :csv)` lost rows of a one-column result.**
  InfluxDB 3 writes a null or empty one-column row as `""`. The parser
  took that for a table separator, dropped the row and read the next one
  as a header. InfluxDB 3's CSV is now parsed as the single table it is.
  `ResponseParser.parse/2` takes `:flux_csv` for InfluxDB 2's annotated
  CSV, which `query_flux` uses.
- **`gzip: true` on a write sent an uncompressed body under a gzip
  header.** The server refused it with `error decoding gzip stream`.
  `Writer` now compresses whenever `gzip: true` is given, and never when
  `gzip: false` is.
- **`execute_sql` over HTTP dropped `params:`.** A `$name` placeholder
  was the server's 400 `No value found for placeholder`.
  `Client.Local` bound it, so tests passed.
- **`database: nil` over HTTP overrode the connection's default
  database** and failed with `:no_database_specified`. `Client.Local` and
  the telemetry metadata already treated it as no database given.
- **HTTP admin calls returned a bare `Jason.DecodeError`** for a body
  that is not JSON. They now return `{:json_parse_error, reason}`, as
  queries do. `list_databases` returns `{:unexpected_response, body}` for
  JSON that is not a list, instead of raising.
- **`Client.Local` read a write body by its bytes, not by `gzip:`.**
  InfluxDB decompresses exactly when it is told to. Verified against
  InfluxDB 3 Core and 2.7:
  - A gzip body without `gzip: true` was stored by the double and refused
    by the server.
  - A plain body with `gzip: true` was stored by the double and refused
    by the server.
  - InfluxDB 3 refuses a body that is not UTF-8. The double stored it.

  The double now does all three as the engines do, with the engines' own
  error bodies. InfluxDB 3's database retention error now carries the
  server's `at line 1 column N` suffix.
- The `Admin.*` moduledocs claimed a telemetry span that admin calls do
  not emit. `Config` called `:token` required, but it is optional.

### Changed
- **Line protocol encoding is about 6x faster.** 10,000 tagged points
  now take 30 ms instead of 191 ms. The encoder no longer runs four
  string replacements on every name: it scans each name once and escapes
  only when needed, and it builds lines as iodata. The output is
  unchanged.

## [0.1.36] - 2026-09-30

### Fixed
- **`Client.Local` accepted line-protocol whitespace that InfluxDB
  refuses, and refused some it accepts.** Each case was verified against
  InfluxDB 3 Core and 2.7:
  - A line holding only a no-break space, `\v`, `\f` or `\r` was skipped
    as blank. Both servers refuse it; only spaces and tabs make a line
    blank.
  - CRLF line endings. InfluxDB 3 answers
    ``Could not parse entire line. Found trailing content: `\r` ``, and
    echoes the line without its `\r`.
    The double now gives that exact answer; it used to answer `Unable to
    parse timestamp value`.
  - InfluxDB 2 refuses a `\r` after a number, but stores a string field
    that a `\r` follows, closing quote included (`s="x"\r` is `x"`). The
    `:v2` profile used to refuse it.
  - A tab or `\r` after an invalid field value fails that field
    (`No fields were provided`, or trailing content for a later field),
    as on InfluxDB 3.

### Changed
- **`Client.Local` writes are about 40% faster.** A 100k-line write went
  from about 2.25 s to about 1.3 s. Three changes:
  - Leading whitespace and blank lines are now checked byte by byte,
    where a regex and a full-line trim ran on every line.
  - Each column's type is confirmed once per write, instead of costing
    two ETS calls per column per point.
  - The table-exists lookup that only a `time` column needs no longer
    runs for every point.
- **`Client.Local` multi-key `ORDER BY` is 25–35% faster.** Each row's
  sort-key values are now read once, not on every comparison. At 100k
  points, `ORDER BY host, time DESC` went from 375 to about 270 ms and
  `SELECT DISTINCT ON (host) ... ORDER BY host, time DESC` from 572 to
  about 395 ms (medians of 7 runs). A single-key sort such as `ORDER BY
  time` still sorts in place, which is faster when the key is a field
  read. Ordering is unchanged, including full ties in write order, which
  a new test pins; the testing guide notes that the server's order for
  ties is arbitrary.

### Fixed
- **`Query.*` and `Admin.*` behaved differently from the facade.**
  `Query.SQL`, `Query.SQLStream`, `Query.InfluxQL`, `Query.Flux` and the
  `Admin.*` modules called the client directly. So:
  - a connection name raised `FunctionClauseError` (for example
    `Query.SQL.query(:my_conn, sql)` or `Admin.Databases.list(:my_conn)`),
    where `InfluxElixir.query_sql(:my_conn, sql)` worked;
  - queries made through them emitted no telemetry span.

  They now call the facade functions, so the two entry points behave
  identically.

### Changed
- **Contract tests assert exact results.** Fifteen contract tests
  checked only `rows != []` before inspecting `hd(rows)`, or summed values
  across buckets. One tag-escaping test accepted either of two answers.
  They now assert the exact rows the engine returns, verified on
  InfluxDB 3 Core and 2.7:
  - the four 2-minute `AVG` buckets (10.0, 25.0, 45.0, 60.0);
  - the single hourly `SUM`, `COUNT` and `MIN`/`MAX` row;
  - `"us,east"` for an escaped comma in a tag;
  - all five streamed values.

  Their fixtures now check their own writes, so a failed write can't
  surface later as a wrong answer. The telemetry error test pins the
  query error it expects.

## [0.1.35] - 2026-09-29

### Fixed
- **`Client.Local` accepted any `retention:` for a v3 database.**
  InfluxDB 3 takes a duration string and refuses anything else with 400
  `serde json error: ... expected a duration`. That includes
  `retention: 3600`, seconds as a v2 bucket takes them, so such a call
  passed in tests and failed in production. The double now applies the
  engine's grammar, verified on 53 values against Core: one or more
  `<number><unit>` parts, a fraction allowed, case-sensitive units, or a
  bare `"0"`. It still stores no retention, so nothing expires.
- **`health/1` on `Client.Local` answered `"version" => "local"` on
  every profile.** InfluxDB 3's `/health` is a plain `OK`, which
  `Client.HTTP` reports as `%{"status" => "pass"}`. The double now
  answers that shape on the v3 profiles, and InfluxDB 2's JSON shape on
  `:v2`. The contract asserts each exactly instead of
  `status in ["pass", "ok"]`.
- **`delete_bucket/2` could delete another org's bucket.** The lookup
  from a bucket name to its ID did not name the connection's org. When
  two orgs had a bucket of the same name, it took the first match: on
  InfluxDB 2.7 a `dev-influx` connection deleted the other org's bucket
  and left its own. The lookup and `list_buckets/1` are now scoped to
  the connection's `:org`. A 404 for the org itself is passed through as
  the server's answer, not reported as "bucket not found".
- **`list_buckets/1` returned at most 20 buckets.** InfluxDB 2 pages the
  list, and only the first page was read, so an org with more buckets
  silently lost the rest. Every page is now read, 100 at a time.
- **Names with `&`, `+`, `#` or `=` went to the wrong place.** Query
  values were built with `URI.encode/1`, which leaves those characters
  alone. A write to bucket `a&b` went to bucket `a` (into its data, if
  such a bucket existed), `c+d` went to `c d`, and `e#f` went to `e`.
  Query values are now form-encoded and path segments strictly encoded,
  for org, bucket and database names, precision, and bucket and token
  IDs. A v3 `db/rp` name such as `name/autogen` writes, queries and drops
  as before.

### Changed
- **The testing guide explains how to pin production's column types
  (#24).** Each `Client.Local` store starts with an empty schema, so a
  test's first write to a measurement decides its column types. A writer
  that sends the wrong type therefore defines the column in its own test
  but is refused in production. The guide now says so, with a `setup`
  recipe that seeds one point with production's types. The double already
  refuses a conflicting type as InfluxDB 3 does, re-verified on every
  profile and on v0.1.33.

## [0.1.34] - 2026-09-28

### Fixed
- **`BatchWriter` options were not validated.** Each of these was
  reproduced:
  - `batch_size: 0` started a writer that refused every write as
    `{:error, :buffer_full}`.
  - A misspelt key such as `flush_interval:` was silently ignored and its
    default used.
  - `batch_size: "10"` started, then crashed the writer on its first
    write.

  `start_link/1` now validates with NimbleOptions and returns
  `{:error, %NimbleOptions.ValidationError{}}` naming the option. Through
  a connection's `batch_writer:` config, that fails
  `add_connection/2` (or application start). The moduledoc's option list
  is generated from the same schema, so it cannot drift from what is
  accepted.
- **A connection that failed to start stayed registered.**
  `ConnectionSupervisor` registers the connection and initialises the
  client before starting its children. When a child failed,
  `add_connection/2` returned the error but the name still resolved to a
  connection that was not running, and `Client.Local`'s store stayed
  allocated. Both are now released, so a corrected retry under the same
  name starts. A name that is already running keeps its registration.

## [0.1.33] - 2026-09-28

### Added
- **`Client.Local` runs `SELECT DISTINCT ON (...)` (#23).** The double
  refused every `DISTINCT ON` query. InfluxDB 3 (DataFusion) supports it,
  and it is the idiomatic "latest row per key" query
  (`... ORDER BY k, time DESC`). A consumer that rescued the refusal got
  "no rows" from its tests instead of exercising the read path. The
  double now keeps the first row per distinct key after `ORDER BY`,
  before `LIMIT` and `OFFSET`, over plain or projected columns or `*`. It
  follows the engine's rules, verified against InfluxDB 3 Core:
  - `ORDER BY` must start with the `ON` columns, in order (400);
  - `ORDER BY` resolves against the table, not select aliases (500);
  - aggregates and `GROUP BY` are refused (405);
  - an empty `ON ()` is a 400;
  - a missing key column is the null key.

  An expression in `ON`, such as `DATE_BIN(...)`, is refused by name.
- **Writes can be all-or-nothing, and acknowledged before persistence.**
  InfluxDB 3's `accept_partial=false` and `no_sync=true` write parameters
  had no way through the client; `write/3` now takes `accept_partial:`
  and `no_sync:` (v3 only) and `Client.HTTP` sends them. `Client.Local`
  models both as verified: with `accept_partial: false` the first bad line
  in line order rejects the payload with the engine's single-line
  `"line protocol parsing error"` body and stores nothing, not even
  schema; `no_sync` is accepted; a flag that is not a boolean is the
  engine's 400.

### Changed
- **Breaking (tests): `Client.Local` follows SQL's identifier rules.**
  DataFusion folds every unquoted identifier to lower case: columns,
  tables, aliases and CTE names. Only a double-quoted identifier is
  exact, and `"..."` is never a string. The double compared names
  case-sensitively and read `"..."` as a string literal, so it disagreed
  with the server both ways:
  - `SELECT Host` on a tag `Host` passed against the double, but the
    server answers `No field named host`.
  - `SELECT K` failed against the double, but the server reads `k`.
  - `v AS V` answered `"V"` instead of `"v"`.
  - `WHERE k = "a"` matched the string `a` instead of comparing with a
    column.
  - `SELECT "Host"` and `AS "Mixed Case"` were refused.

  The new `Client.Local.SQLIdentifiers` applies the rules before parsing,
  verified against InfluxDB 3 Core. InfluxQL identifiers stay
  case-sensitive, as on the server. `Client.Local:` error messages now
  echo the query with its identifiers folded.
- **Breaking (tests): `Client.Local` has no implicit `"default"`
  database.** With neither `:database` nor `:databases` configured, the
  double wrote to and queried a `"default"` database, and listed it. The
  server has no such database. `Client.HTTP` returns
  `{:error, :no_database_specified}` for the same call, so code that
  forgot `database:` passed its tests and failed in production. The
  double now answers exactly as HTTP does:
  - `write/3`, `query_sql/3` and `execute_sql/3` return
    `{:error, :no_database_specified}`.
  - `query_sql_stream/3` raises `StreamError` of kind `:no_database`.
  - `query_influxql/3` returns the engine's 400 (`must specify a 'db'
    parameter...`); `SHOW DATABASES` still works.

  Without `:database`, the first of `:databases` is now the default, as
  it already was in `Client.HTTP`. The Local connection map no longer
  carries `:databases`, a snapshot taken at start that went stale on
  every create and delete. Use `list_databases/1`.
- **`Client.Local`'s ETS storage is its own module,
  `Client.Local.Store`.** The key layout, the atomic
  insert rules, the duplicate-merge fast path and the deletion bookkeeping
  were spread through `local.ex` as raw `:ets` patterns (40 call sites);
  they now live in one 300-line module with a small API, and `local.ex`
  (1,583 → 1,430 lines) holds no `:ets` call. Behaviour is unchanged.

### Fixed
- **A `Point`'s `DateTime` timestamp only worked at nanosecond
  precision.** The encoder always wrote nanoseconds, so a `BatchWriter`
  with `write_opts: [precision: :second]` (or `:millisecond`,
  `:microsecond`) had every point refused by InfluxDB 3 with
  `timestamp, 1790596800123456000, out of range for precision: Second`.
  `LineProtocol.encode/2` now takes `precision:` and writes a `DateTime`
  in that unit, truncated toward the past. `BatchWriter` encodes with its
  own `write_opts` precision. An integer timestamp is still taken as
  given, since it is already in the caller's unit.
- **`Client.Local` accepted timestamps no server stores, and then crashed
  on the query.** A timestamp is refused once scaled past a signed 64-bit
  count of nanoseconds, in each version's words (verified on Core and
  2.7):
  - InfluxDB 3 answers `timestamp, N, out of range for precision: Unit`,
    and `Unable to parse timestamp value` for anything past 64 bits.
  - InfluxDB 2 answers `time outside range -9223372036854775806 -
    9223372036854775806`, a range that excludes both int64 ends, and a
    `strconv.ParseInt` error past 64 bits.

  The double used to store the scaled value, and a later `SELECT` raised
  converting it to a `DateTime`. A test fixture that built timestamps
  past int64 by string concatenation relied on this and was fixed.
- **`LineProtocol.encode/1` produced lines no server accepts, or one both
  drop silently.** Each case was verified on InfluxDB 3 Core and 2.7:
  - **An integer outside 64 bits.** Both reject the line.
  - **A name ending in a backslash.** Both reject it, even though the
    encoder escaped the backslash.
  - **A measurement starting with `#`.** It is a comment line to both, so
    inside a batch it vanished while the other lines were stored.
    Escaping it as `\#` stores the backslash.

  These are now refused with the existing `{:invalid_field_value, ...}`,
  `{:invalid_measurement, ...}`, `{:invalid_tag_key, ...}`,
  `{:invalid_tag_value, ...}` and `{:invalid_field_key, ...}` errors.
  `BatchWriter.write/3` returns the error to the caller.
- **`Client.Local` accepted tabs in line protocol that InfluxDB 3
  refuses.** InfluxDB 3 ends a name or value at an unescaped tab, but it
  separates sections only with spaces. So a tab in a measurement, tag,
  field key or after a value refuses the line, with a message that depends
  on where the tab stands. The double now gives each of those answers, as
  verified on InfluxDB 3 Core. A leading tab is whitespace, as on the
  engine; the double had kept it as part of the measurement name. A tab
  inside a quoted string is fine. InfluxDB 2 stores tabs, and so does the
  `:v2` profile.
- **`query_sql_stream/3` could starve its connection pool.** A stream
  runs its request in a producer process that holds a pool connection.
  There were two ways to lose it:
  - If the consuming process was killed mid-stream (`:kill`, a brutal
    task shutdown), the producer waited forever for an acknowledgement,
    holding the connection. On a small pool, every later request was a
    `:pool_timeout`.
  - If the consumer stopped early (`Enum.take/2`), cleanup killed the
    producer. Finch's pool drops the connection of an owner that dies
    without serving the requests already waiting for it, so a request
    queued at that moment timed out.

  Both were reproduced on InfluxDB 3 Core with a one-connection pool. The
  producer now monitors its consumer, and it ends the request with
  `Finch.stream_while/5`'s `{:halt, _}` instead of dying, which checks
  the connection back in. Early-stop cleanup asks the producer to cancel,
  and kills it only if it has not stopped within a second (a server gone
  silent). Two integration tests fail against the previous client.
- **`Flight.Client.query/3` closes its gRPC channel when decoding
  raises.** The channel was closed on every return path but not on a
  raise; the call now uses `try/after`.
- **Enterprise `DELETE` in `Client.Local` ignored SQL's identifier
  rules.** It is now read like a `SELECT`: unquoted names fold to lower
  case, and quoted ones are exact. Before, `DELETE FROM "Cpu"` looked for
  a measurement literally named `"Cpu"`, quotes included, and its
  `WHERE` compared names case-sensitively.
- **A `Client.Local` table ended with its last point.** A table exists
  once its columns are in the catalog, as on the engine, so a `SELECT`
  after an Enterprise `DELETE` of every row answers `[]`. Before, it was
  a "table not found" error.
- **Tests that proved little were tightened.** Contract tests now check
  the engine's full error body for malformed line protocol and a
  created token's fields, where they used to check only for a
  non-empty body and a map. Two tests that duplicated stronger ones
  were removed. The runtime `add_connection/2` test now writes and
  queries through the name, and checks the name is gone after
  `remove_connection/1`.
- **`Client.Local` ignored InfluxDB 3's database rules.** Each of the
  following was verified against Core:
  - **Names.** A name must start with an ASCII letter or digit and
    contain only letters, digits, `_`, `-` and at most one `/` (the
    `<db>/<rp>` form). The double accepted any name. It now returns the
    engine's 400, with the engine's message, in the engine's order. This
    applies to `create_database/3`, to a write that creates a database,
    and to `start/1`, which raises.
  - **Database limit.** Core holds at most 5 databases; the `:v3_core`
    profile now returns the engine's 422 for a sixth.
  - **Missing database.** A query against a database that does not
    exist is the engine's 404,
    `{"error":"query error: database not found: <name>"}`. That covers
    SQL of any kind, even unparseable, and InfluxQL after parsing. The
    double used to answer a table error, or rows for `SELECT 1`.
  - **`_internal`.** `list_databases/1` and `SHOW DATABASES` include
    the engine's own `_internal`, and dropping it is the engine's 500.
- **InfluxQL with `format: :csv` in `Client.Local` aggregated strings.**
  The inner SQL query inherited `format:`, so InfluxQL saw CSV strings
  before rendering them again. The format now applies once, to the
  InfluxQL result.
- **Stale module examples.** Three module examples no longer worked:
  `Write.Writer` wrote with no database, `Admin.Tokens` used the
  `:v3_core` profile (tokens are Enterprise-only), and `Admin.Buckets`
  used `:v3_core` (buckets are v2). All three now run as written.
- **A stopping `BatchWriter` lost its buffer.** Its `terminate/2` flushed
  the buffer, but the writer did not trap exits. When a supervisor stopped
  it (application shutdown, `remove_connection/1`), the exit signal killed
  it before `terminate/2` could run, so every buffered line was lost. The
  tests used `GenServer.stop/1`, which runs `terminate/2` regardless, so
  they never caught it. The writer now traps exits. On shutdown it
  writes any batch still being retried, then the buffer, once each and in
  the order they were written. It answers any `write_sync/3` caller
  waiting on those writes. The new `:shutdown` option sets how long the
  supervisor waits (default `5_000`).
- **An invalid `Point` crashed the `BatchWriter`.** The point was encoded
  inside the writer with `encode!`, so a point with no fields killed the
  process along with every other caller's buffered lines. `write/3` and
  `write_sync/3` now encode in the caller and return `{:error, reason}`,
  as `LineProtocol.encode/1` does.
- **Backpressure lifted while a retry chain was still in flight.** An
  explicit `flush/2` or `write_sync/3` during a retry chain starts a
  second chain, but the writer tracked only one. The first chain to end
  cleared the marker, so writes flushed into new chains instead of being
  held to the `10 × batch_size` bound. Each chain now keeps its own batch
  and `write_sync/3` caller until it ends.
- **`Client.Local` ignored `format:`.** Over HTTP, `format: :csv` returns
  every value as a string (`"1.5"`, `"true"`), but the double returned
  typed values. A test of CSV handling could pass against the double and
  fail in production. The double also returned rows for `:parquet`
  instead of a binary, and rows for an unknown format where the engine
  answers 400. The new `Client.Local.Format` answers as `Client.HTTP`
  does, verified against InfluxDB 3 Core:
  - Floats render as the engine's CSV does: `1e15` is
    `"1000000000000000.0"`, `1e16` is `"1e16"`, `1.5e-5` is
    `"0.000015"` and `1e-6` is `"1e-6"`. Integers and booleans render
    as the engine's strings too.
  - A nested value gives the same connection error as the server's
    aborted body.
  - `:parquet` is refused by name.
  - `:xml` is the engine's 400.
  - `:pretty` and `:json_lines` are `{:unsupported_format, f}`.

  The same applies to `query_influxql/3`. `query_sql_stream/3` ignores
  `format:` on both clients.
- **An empty CSV cell was a `nil` key.** A null column is absent from a
  JSON row, but `ResponseParser` put an empty CSV cell into the row as
  `nil`. An empty cell is either a null or an empty string; CSV cannot
  tell them apart (verified on InfluxDB 3's CSV and on a v2 Flux
  `pivot`). Empty cells are now left out, so `refute Map.has_key?/2`
  holds for every format.
- **Flux (HTTP) returned a newline inside a string as `\r\n`.** InfluxDB
  2's CSV writer (Go's `csv.Writer` in CRLF mode) rewrites every `\n` in a
  quoted value as `\r\n` and drops a bare `\r` (verified), so a stored
  `s="l1\nl2"` read back as `"l1\r\nl2"` over `Client.HTTP` while
  `Client.Local` returned `"l1\nl2"`. `ResponseParser` undoes the rewrite;
  both clients now return the value as stored (unless it contained a `\r`
  of its own, which the server has already dropped).
- **`transport: :flight` silently dropped every column of a type the
  reader did not know.** Verified on InfluxDB 3: `selector_*` without a
  subscript (a Struct), `array_agg` (a List), `time - LAG(time)` (a
  Duration), `concat`/`upper` results (Utf8View), `CAST(... AS DATE)`,
  `DECIMAL` and `BYTEA`, and literal lists and structs all came back as
  empty rows over Flight while HTTP returned them. The reader now walks
  Arrow's field nodes, buffers and variadic buffer counts depth-first and
  decodes each of these to exactly what HTTP returns; types it still does
  not decode (Interval, Time, Map, Union, ...) are an error naming the
  type and column instead of a vanished column. Tested against 13
  recorded engine responses in `test/fixtures/flight` and live.
- **Timestamps inside structs and lists were strings over HTTP.**
  `ResponseParser` now coerces nested values, so
  `selector_last(v, time)` is `%{"time" => %DateTime{}, "value" => v}` on
  HTTP, Flight and `Client.Local`, which now also accepts a selector
  without `['value' | 'time']` and returns that struct, as the engine does.
- **`Client.Local` refused a line with repeated spaces between its
  sections** (`m    v=1i   1`) as "No fields were provided"; InfluxDB 3
  accepts it (verified), and so does the double now.
- **A schema error's `original_line` was the raw line.** InfluxDB 3
  reports the line as it parsed it — single spaces, `v=2.0` as `v=2`,
  `1e3` as `1000`, strings unquoted (verified); the double renders it the
  same way. Parse errors still show the raw line, as on the engine.
- **`Client.Local` read three clocks.** Untimed points and Flux `now()`
  used `System.system_time/1`, SQL `now()` used `System.os_time/1`; the
  two differ by microseconds, so a point a test stamped with one clock
  could fall after `now()` read from the other and drop out of
  `range(start: -1h)`. The double now has one clock (`Store.now_ns/0`,
  the later of the two), and Flux's exclusive `stop` defaults to a
  nanosecond after it, so a point written a moment ago is always in range,
  as on a real server.

## [0.1.32] - 2026-09-25

### Changed
- **`Client.Local` reads and writes are two to four times faster.** Every
  read merged duplicate points (same measurement, tags and time), about
  three quarters of a query's cost at 100k points, although most
  measurements never hold a duplicate. A write now records each series
  and time with an atomic `insert_new`; a second write of the same key
  marks the measurement, and reads merge only marked measurements. The
  line-protocol parser skips its escape-aware scans and unescaping when a
  token has no quote or backslash, and slices bytes instead of graphemes.
  Measured: a 50k-point write 1,962 → 697 ms, 200 small writes 40 → 16 ms,
  `COUNT` over 50k points 88 → 19 ms. Results are unchanged.

### Fixed
- **`Client.Local.execute_sql/3` accepted statements InfluxDB 3 refuses.**
  Every statement but `DELETE` returned `{:ok, %{"rows_affected" => 0}}`,
  and `DELETE` on `:v3_core` returned a bare `:delete_not_supported`.
  Verified against Core: `DELETE`, `INSERT`, `UPDATE` are 400 `Error
  during planning: DML not supported: Delete | Insert Into | Update`;
  `CREATE TABLE | VIEW | DATABASE` and `DROP TABLE | VIEW` are 400 `... DDL
  not supported: CreateMemoryTable | CreateView | CreateCatalog |
  DropTable | DropView`; anything else (`ALTER`, `TRUNCATE`) is 405 `This
  feature is not implemented: Unsupported SQL statement: <sql>`; a
  `SELECT` returns rows. The double now answers each of these as the
  engine does (its `:v3_enterprise` `DELETE` is unchanged), and
  `query_sql/3` gives a non-query the same answer, since the engine serves
  both from one endpoint. The contract test that should have caught this
  asserted `{:error, _}` and `is_map(result)`; it and the other contract
  tests accepting any error now assert the engine's status and body.
- **`Client.HTTP.execute_sql/3` returned `SELECT` rows as raw JSON** with
  string timestamps; they are now typed like `query_sql/3` rows. The
  facade, `Query.SQL.execute/3` and the usage rules advertised
  `execute_sql` for "DELETE, INSERT INTO ... SELECT", which Core refuses;
  they now say what it accepts. The `execute_sql` callback returns
  `{:ok, map() | [map()]}`.
- **`Client.Local` got NULL wrong in `WHERE`, `ORDER BY` and `DISTINCT`.**
  Verified against InfluxDB 3: `WHERE NOT (rack = '1')`, `rack NOT IN (...)`
  and `v NOT BETWEEN ...` returned rows where the column was null (the
  double's logic was two-valued); `ORDER BY` put a null first for strings,
  last for numbers and between `false` and `true` (term order) where the
  engine puts nulls last ascending and first descending, so a `GROUP BY`
  of a tag with missing values was mis-ordered too; `SELECT DISTINCT`
  dropped the all-null combination the engine returns as `%{}`. The
  evaluator now uses three-valued logic, sorting honours DataFusion's null
  placement and `NULLS FIRST` / `NULLS LAST`, and `DISTINCT` keeps the null
  row.
- **`LIKE 'al\%%'` matched nothing in `Client.Local`.** The backslash
  escape was read as a literal backslash; it now makes the next character
  literal, as on the engine.
- **`Client.Local` refused valid SQL:** a boolean column as a predicate
  (`WHERE b`, `NOT b`), the `%` operator and unary minus (`-n`). All three
  now work as on the engine (`%` takes the dividend's sign and works on
  floats); a non-boolean bare column is the engine's planning error.
  `HAVING` is still refused by name.
- **`Client.Local` misparsed escaped backslashes.** A string field value
  ending in an escaped backslash (`s="ends\\",v=1i`) swallowed the next
  field and failed the line; InfluxDB 3 stores `ends\`. A measurement, tag
  key, tag value or field key ending in a backslash (`m\\,t=a`) was stored
  under a garbled name or refused with the wrong message; InfluxDB 3
  refuses it with "Measurements, tag keys and values, and field keys may
  not end with a backslash". Both verified. Under the `:v2` profile a
  measurement keeps `\\,` as InfluxDB 2 does (verified), and tag and field
  names ending in a backslash are refused as it refuses them.
- **No release since 0.1.21 had a CHANGELOG heading (#22).** The publish
  job bumped the version and published without touching `CHANGELOG.md`,
  so 0.1.22 through 0.1.31 were all released with their entries under
  `[Unreleased]` and a consumer could not tell which version changed what.
  Every entry is now under the release that first shipped it, worked out
  from the `[Unreleased]` block at each release tag (all 71 entries
  placed, their text unchanged). The publish job now writes
  `## [x.y.z] - date` under `[Unreleased]` before publishing, fails the
  release if the heading is missing, and commits it with the bump; a test
  fails CI if the version in `mix.exs` has no heading or the headings are
  out of order.

## [0.1.31] - 2026-09-24

### Fixed
- **`query_sql_stream/3` over HTTP returned timestamps as strings.** Each
  streamed JSONL row was only `Jason.decode`d, so `time` (and every
  `DATE_BIN` alias or `MAX(time)`) was `"2023-11-14T22:13:20"` while
  `query_sql/3` and `Client.Local`'s stream returned a `DateTime`; code
  that switched to streaming for a large result broke. Streamed rows now
  get the same coercion; verified identical to `query_sql/3` on
  InfluxDB 3.
- **`Client.Local` refused `GROUP BY` and `ORDER BY` references DataFusion
  accepts.** `GROUP BY bucket` (a select alias — the usual form after
  `DATE_BIN(...) AS bucket`), `GROUP BY 1, 2`, `ORDER BY 2 DESC` were all
  "No field named" schema errors, and `GROUP BY DATE_BIN(...), host` —
  one row per bucket per host — was refused although the guide said it
  was supported. Positions and aliases are now resolved to the select
  items they name, `DATE_BIN` combines with grouping columns, and a
  position outside the select list is the engine's planning error; 14 of
  14 comparison queries match InfluxDB 3.
- **`Client.Local` skipped every Flux stage it did not understand.** The
  double matched a few regexes anywhere in the query and ignored the rest,
  so `|> mean()`, `last()`, `limit()`, `count()`, `aggregateWindow()`,
  `pivot()` and `group()` all returned the raw rows; `or` behaved like
  `and`; `!=`, `not`, `r._value > 2.0` and `range(stop:)` were ignored; a
  query without `range()` or on a missing bucket returned rows or `[]`.
  Verified against InfluxDB 2.7, the new `Client.Local.Flux` runs the
  pipeline in order — `range`, `filter` with a real expression grammar
  and three-valued logic, `first`/`last`/`min`/`max`, `mean`/`sum`/`count`,
  `limit`, `yield` — numbers tables in the engine's series order, adds
  `_start`/`_stop`, and answers 24 of 24 comparison queries identically.
  Any other stage is a 400 naming it; no `range()` is the engine's
  unbounded-read 400; a missing bucket is its 404; `mean()` over strings is
  its 400. Two tests that asserted the old behaviour (all rows without
  `range()`, `[]` for a missing bucket) now assert the engine's answers.
- **`Client.Local` answered InfluxQL `SELECT` as SQL.** Verified against
  InfluxDB 3 over 50 statements, 28 of which differed: rows lacked
  `"iox::measurement"`, a projection lost `time`, `MEAN`/`COUNT` were
  refused, aggregates were not named `mean`/`count`/`sum`, a lone selector
  did not return its point's time, `LIMIT` did not apply per `GROUP BY`
  series, an unknown column or measurement was an error instead of
  `{:ok, []}`, `SHOW FIELD KEYS` and bare `SHOW TAG KEYS` were
  unsupported, and `SHOW DATABASES` lacked `"deleted"`. The new
  `Client.Local.InfluxQL` module answers all 50 identically;
  `GROUP BY time(...)`, regular expressions, `fill()` and other
  constructs it does not model are refused by name.
- **`Client.Local` compared `time` at microsecond precision in SQL.**
  `ORDER BY time` sorted the projected `DateTime`, so points less than a
  microsecond apart came back in insertion order, and a literal such as
  `'…:20.0000002Z'` lost its last three digits. The engine uses the
  nanoseconds (verified); so does the double now, on every `ORDER BY time`
  form (`*`, a projection, an alias of `time`) and in every time literal.
- **`transport: :flight` returned null columns as `nil` keys.** Over
  HTTP, InfluxDB 3 leaves a null column out of the row, and the library
  documents that a null column is absent, not `nil`. The Flight reader
  put every schema column in every row, so the same query gave different
  maps per transport, and code matching on `Map.has_key?/2` or comparing
  rows broke when switching. Verified on 25,000 rows mixing tags, integer,
  unsigned, float, string and boolean fields and nulls across several
  record batches: the rows differed only in `nil` keys, and now they are
  identical. The reader's null tests asserted `row["v"] == nil`, which
  passes whether the key is absent or `nil`; they now assert the key is
  absent.

## [0.1.30] - 2026-09-23

### Changed
- `Flight.Client` builds its `DoGet` ticket through `build_ticket/2`
  instead of a second inline copy of the JSON. Admin tests assert what a
  call does (the bucket is listed with its rule, the database is gone)
  rather than `:ok` alone.
- `Connection.get/1` reads `:persistent_term` with a default instead of
  rescuing `ArgumentError`.
- `Writer` tests assert what a write does — every point of a gzipped
  payload is stored, `precision:` changes the stored time, `:client`
  selects the client — instead of `{:ok, :written}` alone.
- `ResponseParser` tests every string cell for InfluxDB 3's zone-less
  timestamp shape before deciding whether to decode it; a one-clause binary
  pattern now screens out strings that cannot match before the regex runs
  (about 14 ns instead of 340 ns per ordinary string cell). Results are
  unchanged.
- `BatchWriter` tests cover a chain that exhausts more than one retry
  (errors are counted per chain, not per attempt) and `max_retries: 0`
  against a transport error.

### Fixed
- **`Admin.Databases` and `Admin.Buckets` documented options that did not
  exist.** The docs named `:retention_period` and `:retention_seconds`;
  `Client.HTTP` reads `:retention`, so a consumer following the docs got
  the option silently ignored. The docs now name `:retention` and its
  verified format: a duration string such as `"30d"` for InfluxDB 3 (an
  integer is a 400), seconds for InfluxDB 2 (1–3599 is a 500 `retention
  policy duration must be at least 1h0m0s`; `0` is no expiry).
- **`Client.Local.delete_bucket/2` returned `:ok` for a missing bucket**,
  claiming to match "the idempotent delete semantics of the v2 API".
  InfluxDB 2 answers 404 (verified) and `Client.HTTP` reports it as
  `{:error, %{status: 404, body: "bucket not found: <name>"}}`; the double
  now does the same. `create_bucket/3` keeps `:retention`, refuses 1–3599
  seconds as the engine does, and `list_buckets/1` lists each bucket's
  `"retentionRules"` in the engine's shape. `delete_database/2`'s 404 body
  is the engine's `the requested resource was not found: <name>`, and a v2
  write to a missing bucket answers the engine's JSON 404 (`bucket "<name>"
  not found`) instead of a plain "database not found".
- **`Client.Local` kept duplicate points as separate rows.** InfluxDB 3
  and 2.7 both treat a measurement's points with the same tag set and
  timestamp as one point — fields merge, the later write wins per field,
  the last of two such lines in a payload wins (verified) — and the double
  returned one row per write, so a fixture that rewrote a point saw two
  rows and doubled its aggregates. Points are still stored as written, one
  ETS insert each, and are merged on every read; `DELETE` removes the
  merged point and counts it once.
- **`Client.Local` crashed on precision spellings the engine accepts.**
  `HTTP.write/3` passes `precision:` to InfluxDB 3 verbatim, which takes
  `ns | n | nanosecond | us | u | microsecond | ms | millisecond | s |
  second | auto` (verified), and maps the long names onto InfluxDB 2's
  `ns | us | ms | s`. The double accepted only the four long atoms and
  raised `FunctionClauseError` on `:ms`, `"ms"`, `"nanosecond"` or
  `:auto`, so a write that works in production crashed in tests. It now
  accepts what each profile's server accepts, implements `auto` at the
  engine's thresholds (|ts| below 5e9 seconds, 5e12 milliseconds, 5e15
  microseconds, else nanoseconds; verified), and answers an unknown
  precision with the server's 400 body (`serde error: unknown variant …`
  on v3, `invalid precision; valid precision units are ns, us, ms, and s`
  on v2).
- **`ConnectionSupervisor` started a Finch pool the connection never used.**
  With `:finch_name` pointing at an existing pool, a second idle pool was
  still started per connection, and the batch writer restarted with it
  under `rest_for_one`. No per-connection pool is started when
  `:finch_name` is set.
- `Connection.fetch!/1` raised `:persistent_term`'s bare `ArgumentError`
  for an unknown name; it now names the missing connection and says how
  to register one.
- The manual telemetry emitters `write_stop/2`, `write_exception/2`,
  `query_stop/2` and `query_exception/2` emitted `%{duration}` only, while
  the spans (and the documented events) carry `monotonic_time` too. They
  now emit the same measurements. `write_stop/2`'s docs mentioned a
  `compressed_bytes` metadata key that nothing emits (removed from the
  event docs on 2026-09-11); the leftover is gone.
- **`LineProtocol.encode/1` emitted lines no server accepts.** An empty tag
  value (`host=`), an empty tag key or field key, the reserved tag key
  `time`, and a newline in a measurement, tag key, tag value or field key
  all encoded without complaint and failed at the server — and a newline
  splits the line, so `tags: %{"host" => "a\nb"}` stored a bogus
  measurement `b` on InfluxDB 3 (verified). A non-string tag value or an
  unsupported field value (`nil`, an atom) crashed the encoder with a
  `FunctionClauseError`. Each is now a tagged error from `encode/1`
  (`{:invalid_tag_value, key, value}`, `{:reserved_tag_key, "time"}`,
  `{:invalid_field_value, key, value}`, …); see "Validation" in the
  moduledoc.
- **`Client.Local` worded a `time` field on a new table as a column-type
  conflict.** InfluxDB 3 says `'time' is a reserved column` for a tag or a
  field on a table that does not exist yet, and reports the column-type
  conflict with `iox::column_type::timestamp` only on an existing table.
  The double now does the same (the check moved from the parser into the
  store, which knows whether the table exists).

## [0.1.29] - 2026-09-22

### Fixed
- **`Client.Local`'s `:v2` profile applied InfluxDB 3's write rules.**
  Verified against InfluxDB 2.7, which differs on nearly every point: a
  field type conflict is HTTP 422 (`"unprocessable entity"`, message ending
  in `dropped=N`) with the other lines stored; a line that fails to parse
  rejects the whole payload with HTTP 400 (`"code":"invalid"`, `unable to
  parse '<line>': ...`) and nothing is stored; `time` as a field is dropped
  silently and as a tag is a 400; a tag and a field may share a name; an
  empty payload is accepted. The double now applies those rules under
  `:v2` and InfluxDB 3's under `:v3_core` / `:v3_enterprise`.

## [0.1.28] - 2026-09-22

### Fixed
- **`Client.Local` refused `LIMIT n OFFSET m`, which InfluxDB 3 runs (#21).**
  Verified against the engine: `OFFSET` skips rows before `LIMIT` takes
  them, in either order, on plain, projected, grouped and `DISTINCT` rows;
  `OFFSET 0` is a no-op, an offset past the end is an empty result, a
  negative offset is "OFFSET must be >=0" and a bare word is a schema
  error. All of that is now mirrored, so a paginated read can be tested
  against the double instead of re-implementing the offset in Elixir.

## [0.1.27] - 2026-09-18

### Fixed
- **`Client.Local` accepted writes InfluxDB 3 rejects, and rejected one it
  accepts.** Verified against the engine: a field written as an integer and
  later as a float (or tag then field, string then float, boolean then
  integer) is refused line by line with "invalid column type for column
  'v', expected iox::column_type::field::integer, got
  iox::column_type::field::float"; `time` as a tag or field, a key used as
  both tag and field on one line, an integer outside int64 and an empty
  payload are refused; a rejected line drops only itself — the other lines
  are stored and the response is the partial-write JSON with one entry per
  bad line. The double accepted all of those (and stored every line), and
  refused a newline inside a quoted string value, which the engine keeps.
  It now keeps a per-measurement column schema (`{:column, database,
  measurement, column}`, fixed atomically by the first writer), applies a
  payload line by line, returns the engine's body, and drops the schema
  with the data when the database is deleted. Unsigned integers (`7u`) are
  accepted.
- **`Client.Local.delete_database/2` kept the deleted database's points**,
  so a re-created database was not empty. The points and schema go with it.

## [0.1.26] - 2026-09-17

### Changed
- **SQL execution split out of `Client.Local`.** The 900-line executor —
  CTEs, joins, the `WHERE` evaluator, aggregates, casts, ordering, schema
  checks — is `Client.Local.SQLExecutor`, pure over the points
  it is handed through a fetch function; `Client.Local` keeps storage,
  profiles and the InfluxQL and Flux paths. Public behaviour is unchanged.
- `Client.Local` checks a query's column references against the first
  row before scanning every row's columns; the scan now runs only when a
  name is missing there, which is also when the error message needs the
  full list. Per-query fixed cost at 10k points drops from about 20 ms to
  under 5 ms; results are unchanged.
- **`Client.Local.SQLParser` cuts a SELECT into its parts in one place.**
  Eight regexes each found "the table after FROM" for their own dispatcher
  (star, column list, aggregate, DISTINCT, the clause check, the alias
  stripper, two helpers); `split_select/1` now does it once and the
  dispatchers work from its parts. No behaviour change; 71 lines fewer.

### Fixed
- **`Client.Local` read a bare word inside `IN (...)` as a string.**
  `host IN (a, b)` compared against `"a"` and `"b"`; on the engine the
  items are column references (`v IN (1, other)` works, `host IN (a, b)`
  is a schema error). Items are now parsed like every other comparand.
- **`Client.Local` refused a constant in a select list.** `0.0 AS volume`
  (the #17 candle query's placeholder volume) was "unsupported column
  expression" in an aggregate and a schema error in a projection; the
  engine returns the constant on every row. Supported with an alias in
  every query shape; an unaliased constant is refused with the reason.
- **`DELETE ... WHERE a OR b` crashed `Client.Local`** (`:v3_enterprise`)
  with a `FunctionClauseError`: the delete path still folded predicates
  with the helper from before `WHERE` became a boolean expression. It now
  evaluates the same expression tree `SELECT` does.
- **`CAST(col AS INTEGER)` in `WHERE` was rejected by 0.1.24 (#20) — and
  silently matched nothing in 0.1.23.** The report is right that 0.1.24
  refuses the orderbook depth query with `Client.Local: unsupported WHERE
  clause: CAST(level AS INTEGER)`. It was never a working query on the
  double: 0.1.23 read `CAST(level AS INTEGER)` as a column named that and
  returned no rows for it, so tests passing against 0.1.23 were passing on
  an empty result. `CAST` (and DataFusion's `col::TYPE` shorthand) now works
  wherever an expression is allowed — `WHERE`, `BETWEEN`, `LIKE`, projections,
  aggregates, arithmetic and `ORDER BY` — with the engine's semantics,
  verified against InfluxDB 3 Core: `INTEGER` / `INT` / `BIGINT`, `DOUBLE` /
  `FLOAT`, `VARCHAR` / `STRING` / `TEXT`; text converts only when the whole
  string is a number, a float truncates to an integer, a number renders to
  text. A cast that cannot be performed (`'abc'` to `INTEGER`, `time` to
  `INTEGER`) makes InfluxDB 3 Core drop the connection mid-response, which
  `Client.HTTP` reports as `{:error, {:connection_error, %Mint.TransportError{
  reason: :closed}}}`; the double reports `{:error, {:connection_error,
  :closed}}`.
- **`ORDER BY` ignored every term after the first in `Client.Local`.**
  `ORDER BY symbol DESC, level` sorted by `symbol` only. All terms apply,
  each with its own direction, and a term may be an expression
  (`ORDER BY CAST(level AS INTEGER) DESC`) on raw and projected rows.

## [0.1.25] - 2026-09-15

### Fixed
- **`Client.Local` ignored `GROUP BY` on a plain projection and `ORDER BY`
  on column-grouped aggregates, and sampled a row for an ungrouped
  column.** `SELECT host FROM p GROUP BY host` returned every row; `SELECT
  host, SUM(v) AS t FROM p GROUP BY host ORDER BY t DESC` came back in map
  order; `SELECT host, MAX(v) FROM p` (no `GROUP BY`) picked the first
  row's host. The engine returns one row per group, honours the ordering,
  and fails planning for the ungrouped column ("must appear in the GROUP BY
  clause or must be part of an aggregate function"); the double now does
  all three.
- **`Client.Local` answered queries that name a column no row has.**
  `SELECT nosuch`, `MAX(nosuch)`, `WHERE nosuch = 1`, `GROUP BY nosuch`,
  `ORDER BY nosuch` and `DISTINCT nosuch` are all the same 500 schema error
  on InfluxDB 3 ("No field named nosuch"); the double returned rows without
  the column, no rows, or unsorted rows depending on the clause. Every
  column reference in a query is now checked against the rows' columns
  (the check added for `WHERE` expressions in 0.1.24 generalised), and an
  output alias remains a valid `ORDER BY` target.

## [0.1.24] - 2026-09-15

### Fixed
- **An unbound `$placeholder` matched nothing in `Client.Local`**; the
  engine fails planning ("No value found for placeholder with name $host").
  The double now returns that error, so a missing binding cannot pass a
  test as an empty result.
- **`Client.Local` refused `median()` and `CROSS JOIN`, which InfluxDB 3
  runs (#19).** Verified against InfluxDB 3 Core: `median` returns the
  middle value, or for an even count the mean of the two middle values in
  the column's type (two integers average with integer division: the median
  of 1 and 4 is 2), null over no rows, and is rejected over `time`;
  `FROM w CROSS JOIN ref` pairs every row with every row of `ref`. Both are
  supported, so the median-screened candle query in the issue now runs on
  the double with the same rows as the server. A column present on both
  sides of the join is refused as ambiguous, as the engine refuses the
  unqualified reference.
- **`Client.Local` compared a bare word in `WHERE` as a string.**
  `price <= med * 3` compared `price` with the text `"med * 3"` and
  `host = prod` with `"prod"` — both silently wrong. Either side of a
  comparison may now be an arithmetic expression over columns, a bare word
  is a column reference, and a column no row has is the engine's schema
  error ("No field named prod"), which is what production returns for a
  forgotten pair of quotes.
- A `nil` param rendered as the word `nil` in `Client.Local`; it now renders
  as `NULL`, which never matches, as the JSON `null` Jason sends over HTTP
  never matches.

## [0.1.23] - 2026-09-15

### Fixed
- **`Client.Local` returned wrong rows for `OR`, `NOT`, parentheses and
  `<>` in `WHERE`, and for `LIMIT 0`.** The clause splitter only knew `AND`:
  `v > 3 OR v < 2` was read as one predicate against the string
  `"3 OR v < 2"`, `NOT host = 'a'` and `v <> 1.0` matched nothing, and
  `LIMIT 0` returned every row where the engine returns none. `WHERE` is now
  parsed as a boolean expression — `AND` binding tighter than `OR`, `NOT`,
  parentheses, string literals opaque — and `<>`, `[NOT] BETWEEN ... AND
  ...` (including `time`) and `[NOT] LIKE` / `ILIKE` are supported with the
  engine's semantics (`LIKE` case-sensitive, `_` one character, `LIKE` over a
  numeric column reproduces the engine's planning error). `LIMIT 0` returns
  no rows; a negative or non-numeric `LIMIT` is rejected as the engine
  rejects it. A malformed expression is rejected, never truncated.
- **`Client.Local` compared a string tag against a bare number by Erlang
  term order**, so `rack > 3` matched every tag. The engine keeps the column
  as text and renders the literal (`rack = 2` matches `"2"`; `rack > 3`
  does not match `"10"`); the double now does the same.
- **`Flight.Reader` walked empty FlatBuffer vectors at bogus indices.**
  `for i <- 0..(count - 1)` with `count == 0` is the descending range
  `[0, -1]` in Elixir, so a schema with no fields or a record batch with an
  empty buffers vector was read twice at invalid positions instead of not
  at all. The ranges now carry an explicit `//1` step, as the other
  comprehensions in the module already did.
- **`Client.Local` refused projected arithmetic and CTEs InfluxDB 3 runs
  (#18).** Verified against InfluxDB 3 Core: `SELECT (bid + ask) / 2 AS mid,
  time FROM q` and `WITH w AS (SELECT bid, time FROM q) SELECT
  DATE_BIN(INTERVAL '1 minute', w.time) AS time, MAX(w.bid) AS hi FROM w
  GROUP BY DATE_BIN(INTERVAL '1 minute', w.time)` both return rows on the
  server and were `Client.Local:` 400s. The double now supports an arithmetic
  expression as a projected column (with an alias; `ORDER BY` may name it),
  non-recursive `WITH` CTEs executed in order (a later CTE or the final
  `SELECT` reads an earlier one), table aliases (`FROM q AS w`, `FROM q w`)
  and `alias.column` qualifiers in every clause.
- **`Client.Local` silently ignored everything after the table name.**
  `SELECT * FROM w CROSS JOIN q` answered from `w` alone, `... UNION SELECT
  ...` took `UNION` as a table alias, and `WHERE x IN (SELECT ...)` compared
  against the string `"SELECT ..."`. Joins, set operations, subqueries,
  `HAVING`, `OFFSET` and window functions are now rejected by name
  (`Client.Local: unsupported SQL construct JOIN`). Keywords are matched
  by the shape only a clause can have (`OFFSET 1`, `OVER (`) and string
  literals are ignored, so a column named `offset` or `over` and a value
  such as `'select from join'` — both fine on the engine — still work.
- `Client.Local` returned `"time" => nil` for a row without a timestamp (a
  CTE that did not project `time`); the column is omitted, as everywhere
  else.

## [0.1.22] - 2026-09-14

### Changed
- `BatchWriter` tests no longer inspect GenServer state to check that
  configuration was stored; scheduling and jitter are asserted through the
  observable flush instead.
- **`Client.Local` split into three modules.** The 2,470-line module now owns
  storage, capability checks and query execution (1,450 lines); the SQL parser
  is `Client.Local.SQLParser` and the line-protocol parser is
  `Client.Local.LineProtocolParser`, both pure. Public behaviour
  is unchanged; the contract suites prove it.
- `Client.Local.query_influxql/3` matches each `SHOW` pattern once.
- Removed the unused internal `InfluxElixir.InfluxCase` case template from
  `test/support/` (never shipped; no test used it).
- `Client.Local`'s line-protocol splitters accumulate tokens in binaries
  (runtime-optimised append) instead of one list cell per byte plus a
  reverse and join, cutting allocations on every write to the double.

### Fixed
- **`Client.Local` accepted `time` comparands InfluxDB rejects, and silently
  matched nothing for ones it accepts.** Verified against InfluxDB 3 Core:
  a bare integer (`time > 1700000000`) or integer param fails planning on
  the server ("Cannot infer common argument type for comparison operation
  Timestamp(ns) > Int64") and an unparseable string fails execution, while
  the double returned `{:ok, []}` for both; `now() - INTERVAL '2 minutes'`
  runs on the server but was compared as the literal string, so it too
  returned `{:ok, []}`. The parser now accepts exactly the engine's forms —
  quoted ISO-8601 datetimes (zoned, zone-less, fractional), quoted dates,
  `now()` offset by `INTERVAL` terms, evaluated at query time — and rejects
  the rest with a `Client.Local:` 400 that names the engine's rule.
- **`DateTime` params rendered as `~U[...]` in `Client.Local`.** Jason sends
  them as ISO-8601 strings over HTTP; the double now renders `DateTime`,
  `NaiveDateTime` and `Date` params the same way.
- **`SELECT DISTINCT ... ORDER BY` was ignored by `Client.Local`**: rows came
  back ascending whatever the direction. `ORDER BY` on a selected column is
  honoured; on any other column it is rejected with DataFusion's own
  message.
- **`MAX(time)` / `MIN(time)` returned an empty row from `Client.Local`**
  (the timestamp is not a field, so the aggregate saw only nulls). They now
  return the `DateTime`, as the engine does; `AVG(time)`, `SUM(time)`, the
  statistics over `time` and arithmetic on `time` are rejected as DataFusion
  rejects them.
- **`Client.Local` refused `COUNT(DISTINCT col)` and `WHERE col IS [NOT]
  NULL`**, both ordinary SQL the engine runs. Both are supported.
- **HTTP JSON left aliased timestamp columns as strings** — see the entry
  above for #16/#17; this sweep's contract tests cover `MAX(time)` too.
- **`BatchWriter` documented a backpressure it could never apply.** The
  buffer emptied on every flush, so `{:error, :buffer_full}` was
  unreachable and the tests that "proved" it forged the GenServer state.
  Automatic flushes now wait for an in-flight retry chain instead of
  opening a new chain per batch against a failing server, the buffer is
  bounded at `10 * batch_size` while a chain is in flight, and the deferred
  buffer is flushed when the chain ends. A `write_sync/3` caller is answered
  by its own chain's result (the caller's reference travels with the chain;
  before, a later chain could answer it).
- `BatchWriter` tests no longer inject `:retry` messages or read GenServer
  state: retries are exercised through a closed port (unit) and through a
  Finch pool checkout timeout that resolves before the backoff fires
  (integration, against the real server).
- **`Client.Local` rejected valid InfluxDB 3 SQL (#16, #17).** Verified
  against InfluxDB 3 Core: `STDDEV` / `STDDEV_SAMP` / `STDDEV_POP` /
  `VAR` / `VAR_SAMP` / `VAR_POP`, arithmetic inside an aggregate
  (`SUM(value * value)`, `AVG(bid + ask)`, integer operands dividing as
  integers), `selector_first|last|min|max(field, time)['value' | 'time']`,
  `SELECT DISTINCT a, b`, and `ORDER BY` a projected alias (`ORDER BY bucket
  DESC`) all work on the server and were all `Client.Local:` 400s in the
  double. All are now supported with the values the engine returns; `VARIANCE`
  stays rejected because DataFusion has no such function.
- **`Client.Local` returned `nil` columns the real engine omits.** InfluxDB 3
  leaves a null column out of the JSON row entirely (an empty group carries
  only `COUNT: 0`; a sample statistic over one row has no key). The double now
  omits them too, so `refute Map.has_key?(row, "avg")` means the same thing
  on both.
- **HTTP JSON responses left timestamp columns other than `time` as strings.**
  A `DATE_BIN(...) AS bucket` alias or `selector_*(...)['time']` came back as
  `"2023-11-14T22:12:00"` over HTTP but as a `DateTime` over Flight and from
  `Client.Local`. `Query.ResponseParser` now decodes InfluxDB 3's zone-less
  timestamp rendering under any column name (zoned RFC3339 strings are still
  decoded only under `time` / `_time` / `_start` / `_stop`).
- `mix docs` warned that the README's `LICENSE` link had no target; the
  licence is now an ExDoc extra.

### Added
- `InfluxElixir.Client.Local.check_sql/1` — parse a query without running it
  and get the same `Client.Local:` error `query_sql/3` would, so a test can
  `flunk/1` with the reason instead of being silently excluded.
- Testing guide: "Checking a Query Before Running It" and "Running Against a
  Real InfluxDB" (the integration tier, `INFLUX_V3_CORE_HOST` / `_PORT`,
  Docker one-liners), and the new aggregate, selector and null-omission
  semantics with the values recorded from the engine.
- `CLAUDE.md` described a `/docs` layout (`architecture/`, `api/`,
  `development/`, per-directory READMEs, a design template) that did not exist.
  The READMEs and template now exist, `docs/design/README.md` indexes every
  design document and carries the real-engine Docker one-liners, and
  `CLAUDE.md` describes the actual layout.
- **The shipped usage rules made false claims.** They told consumers to
  start a Finch pool themselves (the supervisor starts one per connection),
  that booleans encode as `t`/`f` (they are `true`/`false`), to pass params as
  a keyword list (a map), and that write errors carry `:retryable` /
  `:non_retryable` atoms (no such atoms exist; errors are `%{status, body}` or
  `{:connection_error, reason}`). All three rule files rewritten against the
  current code.
- **`Client.HTTP` raised on keyword-list `params:`.** Jason cannot encode the
  tuples, so `params: [tag: "v"]` crashed the HTTP client while `Client.Local`
  accepted it — exactly the shape the old usage rules recommended. Both clients
  now accept a map or a keyword list; the contract suite proves it against the
  real engine.
- **`Client.Local` lost concurrent writes to the same database** (#15). Points
  were stored as one list per measurement and every write read the list,
  prepended and wrote it back, so parallel writers overwrote each other's
  inserts while all reported `{:ok, :written}` (159 of 480 survived in the
  report). The ETS layout is now one object per point, database, bucket and
  token, so every mutation is a single atomic insert or delete. The same
  change removes the quadratic copy on bulk writes: 20,000 lines took 63 s
  and now take well under a second. Points scan in insertion order.
- The testing guide's "Key Differences" still listed `first`/`last` as
  supported aggregates and omitted `DISTINCT`, `GROUP BY <columns>`,
  `COUNT(*)` and `$param` substitution; corrected to the current parser.
- **README usage example could not work.** It placed `{InfluxElixir, ...}` in
  a supervision tree (the facade has no `child_spec/1`; the library is an OTP
  application configured via `config :influx_elixir, :connections`), put a
  scheme in `host:` and used the nonexistent `default_database:` key, which
  HTTP config validation now rejects at startup. Rewritten with a working
  configuration, a write/query example, the v2 options and the shipped test
  helper.
- **`InfluxElixir.TestHelper` now ships in the package.** It was documented
  (CLAUDE.md, usage rules, the original design) as a helper for consuming
  applications' test suites, but lived under `test/support/`, which is only
  compiled in this repository's test environment — no consumer ever received
  it. It is now under `lib/`. The usage rules also named a nonexistent
  `setup_local/1`; the function is `setup_influx/1`, which passes its options
  straight to `Client.Local.start/1`. Covered by its own test module.
- `InfluxElixir.Admin.Health` documented an atom-keyed `%{status: "pass"}`
  result; both clients return string keys (`%{"status" => "pass"}`), as the
  2026-03-13 integration plan already required.

## [0.1.21] - 2026-09-11

### Added
- **Telemetry is actually emitted.** `InfluxElixir.Telemetry` documented
  `[:influx_elixir, :write | :query, ...]` events, but nothing in the library
  called it. `Write.Writer.write/3` (hence `InfluxElixir.write/3` and every
  `BatchWriter` flush) now emits the write span with `database`, `bytes` and
  `point_count`; `InfluxElixir.query_sql/3`, `execute_sql/3`, `query_influxql/3`
  and `query_flux/3` emit the query span with `database`, `transport` (the client
  module) and, for list results, `row_count`. `:stop` metadata carries
  `result: :ok | :error`.
- `BatchWriter` and `Write.Writer` accept a `:client` option to write with a
  specific client module instead of the configured one.
- `InfluxElixir.Config` knows `:timeout`, `:batch_writer` and `:finch_name`.

### Fixed
- **`Client.HTTP` never set Finch's `pool_timeout`** (#14), so every request
  waited at most Finch's default 5 s to check a connection out of the pool no
  matter how generous `:timeout` was, and against a slow multi-node endpoint
  failed with a transport `:timeout` at five seconds. A `:pool_timeout` option
  now resolves like `:timeout` (per-call opt → connection → 5_000) and is passed
  on every request, including the streaming query. Verified against InfluxDB 3
  Core with a size-1 pool held by a sleeping stream — which also showed that
  Finch **raises** on a checkout timeout rather than returning an error, so the
  exception used to escape `query_sql/3`. It is now
  `{:error, {:connection_error, :pool_timeout}}`, and the streaming query
  raises `InfluxElixir.StreamError` with `reason: :pool_timeout`.
- **Flight and HTTP now return the same `time` values.** `Flight.Reader`
  decoded Timestamp columns to raw integers while the HTTP path yields
  `DateTime`; the reader now reads the Arrow `TimeUnit` and converts.
  `Query.ResponseParser` also treated InfluxDB 3's zone-less JSON timestamps
  (`"2023-11-14T22:13:20.123456789"`) as opaque strings because
  `DateTime.from_iso8601/1` rejects them; they are now parsed as UTC. Verified
  against InfluxDB 3 Core: identical rows on both transports.
- **`transport: :flight` was documented but ignored** by the facade,
  `Query.SQL` and the usage rules; every query went over HTTP.
  `Client.HTTP.query_sql/3` now dispatches to `Flight.Client` when
  `transport: :flight` is given, using the connection's host/token, the resolved
  database, and `flight_port` (opt, connection, or 443). `params:` are rejected
  over Flight instead of being dropped. Verified against InfluxDB 3 Core's
  Flight endpoint.
- **`BatchWriter` retried 4xx responses.** The discard clause matched
  `{:error, {:http_error, status}}`, a shape no client produces, so a rejected
  batch (bad line protocol, unknown database) was retried with backoff until
  `max_retries` ran out. It now matches the clients' `%{status: 4xx}` and drops
  the batch on the first response. The retry path is covered by a real
  transport error against a closed port.
- **`ConnectionSupervisor` handed the batch writer the raw config instead of
  the initialised connection**, so a `batch_writer:` under `Client.Local`
  crashed on its first flush. Covered by a supervisor-level test.
- **`ConnectionSupervisor` validates HTTP connection config.** A typo such as
  `default_database:` (which the facade and application docs themselves used)
  was silently ignored; with `Client.HTTP` it now fails at startup with a
  `NimbleOptions.ValidationError`. `Client.Local` configs are not validated.

### Changed
- **`time` is a `DateTime` on every client and transport.** `Client.Local`
  returned `time` and `DATE_BIN` buckets as ISO 8601 strings, while the HTTP
  path (once its zone-less parsing was fixed, see below) and Flight return
  `DateTime`. All three now return `DateTime` with microsecond precision, so
  the contract suite asserts one instant across Local, HTTP and Flight. Code
  that compared Local's `time` to a string must use a `DateTime` (six-digit
  sigil or `DateTime.compare/2`).
- `InfluxElixir.write/3` goes through `Write.Writer`, so payloads over 1 KB
  are gzipped like `BatchWriter` flushes already were.
- `Flight.Reader` decodes fixed-width columns with binary comprehensions
  (one pass, no per-element slicing) instead of indexed `binary_part/3`.
- **`Client.Local.query_flux/3` returns the long row shape real Flux returns**:
  one row per field with `_field`/`_value`, `_measurement`, `_time` (a
  `DateTime`), the tags, `result` and a per-series `table` index, ordered by
  table then time. `filter(fn: (r) => r._field == "...")` is honoured. The old
  wide rows (`%{"_measurement", "<field>" => v, "time"}`) could not exercise
  consumer Flux handling; verified against InfluxDB 2.7.
- **`Client.HTTP.query_flux/3` requests `#datatype` annotations** so CSV cells
  come back typed (`double`, `long`, `unsignedLong`, `boolean`, RFC3339 →
  `DateTime`) instead of as strings.
- `Query.ResponseParser.coerce_types/1` also converts `_time`, `_start` and
  `_stop`. `parse/2` returns `{:error, {:unexpected_json, term}}` for a JSON
  scalar body instead of raising `CaseClauseError`.

### Added
- `api_version: :v2 | :v3` connection option (`InfluxElixir.Config`). Required
  for InfluxDB 2.x: a v2 server answers `200` to the v3 write path **without
  storing anything**, so writes silently vanished and malformed line protocol
  or an unknown bucket reported success. With `:v2` the client uses
  `POST /api/v2/write?org=&bucket=&precision=ns|us|ms|s`.

### Fixed
- **`Client.HTTP.create_bucket/3` works against real InfluxDB v2.** It sent
  `"orgID": ""`, which v2 rejects (`id must have a length of 16 bytes`). The org
  ID is now resolved from the connection's `:org` name (`org_id:` overrides).
  Creating a bucket that already exists is treated as success, matching
  `Client.Local`.
- **`Client.HTTP.delete_bucket/2` accepts a bucket name.** v2 deletes by ID;
  the name is resolved via `GET /api/v2/buckets?name=`, so the same call works
  against `Client.Local`. A 16-hex argument is used as an ID directly.
- **Flux CSV parsing uses NimbleCSV.** The hand-rolled splitter left `\r` on
  every last cell and header, turned the blank line between tables into a row
  and the next table's header into data, and broke quoted cells containing
  commas. All were observed against InfluxDB 2.7.
- **`LineProtocol` floats no longer lose precision.** `{:decimals, 17}`
  formatting wrote `1.0e-20` as `0.0`; the shortest round-trip form is used
  (`1.0e-20`, `2.5e-7`), which InfluxDB 3 Core accepts and reads back exactly.
- **`Telemetry.write_start/1` and `query_start/1` emit wall-clock
  `system_time`.** They emitted `System.monotonic_time/0` under that key, an
  arbitrary offset that is useless as a timestamp. A `monotonic_time`
  measurement is emitted alongside, matching `:telemetry.span/3`.
- **`Flight.Client.query/3` closes the gRPC channel when `DoGet` fails**; it
  was only disconnected on success.
- **`Client.Local.stop/1` no longer races the owner process's ETS cleanup.**
  Called from an `on_exit` after the test process had exited, the
  `:ets.info/1` guard could pass and `:ets.delete/1` then raise
  `ArgumentError`, failing the test intermittently.
- **`Flight.Reader` row assembly is linear in the batch's row count.** Cells
  were read with `Enum.at/2` on the column lists for every row, which made
  decoding a record batch quadratic; columns are now tuples read with `elem/2`.

### Changed
- `Client.HTTP` routes every request through one `request/7` helper that maps
  the status to `{:ok, response}` / `{:error, %{status, body}}` /
  `{:error, {:connection_error, reason}}`, replacing fourteen copies of the same
  three-clause `case`. No behavioural change.

## [0.1.20] - 2026-09-10

### Changed
- **`Client.Local` ordered aggregates now use the InfluxDB v3 SQL spelling**
  (#13). `first_value(field ORDER BY col [ASC|DESC])` and
  `last_value(field ORDER BY col [ASC|DESC])` are parsed and executed, including
  `GROUP BY <columns>` for "latest value per group" queries. The InfluxQL-style
  `FIRST(field, time)` / `LAST(field, time)` the double previously accepted are
  **rejected**: InfluxDB v3 fails planning on them (`Invalid function 'last'`),
  so accepting them let a query pass tests and 400 in production. The rejection
  names the v3 spelling. `first_value`/`last_value` without an inner `ORDER BY`
  are also rejected — DataFusion returns an arbitrary group member in that case,
  which the double cannot reproduce. Verified against a live InfluxDB 3 Core;
  the shared contract suite now passes against the real engine (it previously
  failed on the two `FIRST`/`LAST` tests).
- **`Client.Local` parser rejections are prefixed `Client.Local:`** so an
  `unsupported column expression` error reads as a limitation of the test double
  rather than of InfluxDB. Plain aggregates (`AVG`, `SUM`, `COUNT`, `MIN`,
  `MAX`) now reject a second argument, as the real engine does.
- **`Client.Local` reports a missing table the way the real engine does.**
  `query_sql/3` on an unknown measurement returned
  `{:error, {:table_not_found, name}}` while `Client.HTTP` returns
  `{:error, %{status: 400, body: "Error during planning: table ... not found"}}`,
  and the streaming path mapped it to a 404. Both now produce the 400 planning
  error, so consumer code that matches `%{status: 400}` can be exercised against
  the double. Code matching the old tuple must be updated.

### Fixed
- **`BatchWriter` now honours its `:database` option.** The value was stored in
  state and never forwarded to the write, so every flush landed in the
  connection's default database. It is now the write target unless
  `:write_opts` names a `:database` explicitly.
- **`Client.Local` (`:v2` profile) accepts writes to buckets created with
  `create_bucket/3`.** Writes only checked the `databases:` seeded at start, so a
  bucket created through the API returned `404 database not found`.
- **`Client.Local` no longer re-types quoted string literals** (#12). A bound
  string param or quoted literal such as `'08338636'` was parsed back through
  `Integer.parse`, dropping the leading zero and changing the type, so
  `WHERE repcode = $rc` / `IN ($rc)` over zero-padded identifiers never matched
  while real InfluxDB v3 matched correctly. Quoted literals are now strings;
  only bare literals are typed. Comparing a string literal against a numeric
  field compares the field's text rendering, which is what DataFusion does
  (`amount >= '1000.00'` is lexical and matches `500.0` on the real engine
  too), so that footgun now fails in tests the same way it fails in production.
- **Linear-time accumulation in `Client.Local` WHERE parsing and
  `Flight.Reader` batch decoding.** Both appended with `++` inside a reduce,
  which is quadratic in the number of clauses / record batches.
- **`Client.Local` param substitution is whole-placeholder and single-pass.**
  `$h` was previously replaced inside `$hmin`, and a substituted string value
  containing another placeholder's name could be re-substituted.

## [0.1.19] - 2026-07-08

### Fixed
- **`InfluxElixir.Client.Local.query_sql_stream/3` now mirrors the HTTP client's
  error semantics** (#11). `Client.Local` is the documented drop-in test double for
  `Client.HTTP`, but it still returned an empty stream on a query error or an
  unsupported operation while `Client.HTTP` raised — so consumer code that rescues
  `InfluxElixir.StreamError` (to avoid treating an outage as "no data") could not be
  exercised against the test double. It now raises `InfluxElixir.StreamError` on
  enumeration for both cases, matching `Client.HTTP`.

### Added
- Tests covering the Local `:http_status`/`:unsupported` stream-error paths and
  lazy (deferred) raising.

## [0.1.18] - 2026-07-08

### Fixed
- **`query_sql_stream/3` (HTTP transport) now truly streams and no longer swallows
  errors** (#10). Previously it used `Finch.request/3`, which buffered the entire
  response body and eagerly decoded every JSONL line before yielding — giving zero
  memory benefit over `query_sql/3` — and it halted to an empty list on non-2xx
  statuses, transport errors, and unresolved databases, so every failure class
  looked like "zero rows". It now consumes the response with `Finch.stream/5`,
  decoding JSONL line-by-line with back-pressure (constant memory), and raises an
  `InfluxElixir.StreamError` on a missing database, a non-success HTTP status, or a
  transport error when the stream is enumerated.

### Added
- `InfluxElixir.StreamError` exception, raised while consuming a streaming query
  that cannot produce rows. Carries a `:kind` (`:no_database | :http_status |
  :transport | :decode | :unsupported`) plus `:status`/`:body`/`:reason` context.
  `InfluxElixir.StreamError.stream/1` builds an `Enumerable.t()` that defers the
  raise to enumeration, shared by both client implementations.
- Tests covering the HTTP `:no_database`/`:transport` paths (real Finch pool, no
  mocking) and `StreamError` message construction.

## [0.1.17] - 2026-06-30

### Changed
- **Loosened `decimal` constraint to `~> 2.0 or ~> 3.0`** (#9). Unblocks downstream
  apps from upgrading past `decimal 2.4.1` (EEF-CVE-2026-32686) and from picking up
  `ecto ~> 3.14 → ash ~> 3.29` chains. Surface used (`Decimal.to_string/2`,
  `%Decimal{}` pattern) is stable across 2 → 3.
- **Loosened `grpc` constraint to `~> 0.11 or ~> 1.0`** (#9). Unblocks downstream
  apps from upgrading past `grpc 0.11.5` (5 CVEs including EEF-CVE-2026-48853).
- **Defaulted the Flight client to the Mint gRPC adapter** so the library doesn't
  pull in `:gun`, which became `optional` in `grpc 1.0`. Mint is already available
  via `finch`.
- `InfluxElixir.Supervisor` now skips adding `GRPC.Client.Supervisor` as a child
  when `grpc 1.0+` is present (1.0 auto-starts it via its own `Application`).

### Fixed
- `LocalClient` now supports `COUNT(*)` as a scalar and DATE_BIN-bucketed aggregate.
- `LocalClient` WHERE-clause parser now returns a 400 error for unrecognised
  clauses (e.g. `LIKE`) instead of silently matching all rows.

### Added
- Regression tests for `COUNT(*)`, explicit column-list `SELECT`, `IN` operator
  narrowing, write-timestamp preservation, and silent WHERE drop.

## Earlier releases

- Initial project setup with module stubs
- CI pipeline with quality checks and auto-publish to Hex.pm
