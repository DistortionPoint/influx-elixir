defmodule InfluxElixir.Client.Local.InfluxQLNames do
  @moduledoc false
  # The names the engine gives the columns of a select list (verified).
  #
  # A name taken twice becomes `name_1`, then `name_2`, in the order of the
  # list, skipping a name already taken (`i AS i_1, i, i` is `i_1, i, i_2`) and one that a later
  # item writes (`i, i, i AS i_1` is `i, i_2, i_1`: every item's written name is reserved before
  # the repeated ones are numbered, an item the measurement lacks included, `v, v, v, v_1` is
  # `v, v_2, v_3`).
  # That is the whole of the select list alone: the time that leads the answer,
  # the dimensions of the `GROUP BY` and the tags `top()` chooses by number a
  # name again and make the planning error of two columns with one name, which
  # is the projection plan's (`InfluxQLProjection`). A `time` column that is
  # selected takes the place of the leading one (and its alias names it); a
  # second one is a column of its own.

  alias InfluxElixir.Client.Local.{InfluxQLExpr, InfluxQLLiteral}

  @type item :: InfluxElixir.Client.Local.InfluxQL.item()

  @doc """
  The items with the names the engine gives them, or the refusal of a list
  the double does not name as the engine does.
  """
  @spec resolve([item()]) :: {:ok, [item()]} | {:error, binary()}
  def resolve(items) do
    # a list with a constant in it is the engine's planning error, whatever its names; a `*`
    # that is written out beside other columns names them all once it is (`InfluxQLWild`)
    if Enum.any?(items, &InfluxQLLiteral.literal_item?/1) or star_written_out?(items),
      do: {:ok, items},
      else: resolve_names(items)
  end

  @doc """
  Whether a `*` of the list is written out as columns: beside another `*`, or beside a column or a
  wildcard (alone, or beside an aggregate, it is left to the rows).
  """
  @spec star_written_out?([item()]) :: boolean()
  def star_written_out?(items) do
    stars = Enum.count(items, &(&1 == :star))

    stars > 1 or
      (stars == 1 and
         Enum.any?(items, fn
           {:column, _column, _name} = item -> not time_item?(item)
           {:wild_column, _target} -> true
           _item -> false
         end))
  end

  @spec resolve_names([item()]) :: {:ok, [item()]} | {:error, binary()}
  defp resolve_names(items) do
    explicit_time? = Enum.any?(items, &time_item?/1)

    reserved =
      for item <- items, name = item_name(item), name != nil, into: %{}, do: {name, true}

    {named, _taken} =
      Enum.map_reduce(items, new_taken(), fn item, taken ->
        case item_name(item) do
          nil ->
            {item, taken}

          name ->
            {unique, taken} = take(name, taken, reserved)
            {rename(item, unique), taken}
        end
      end)

    check(named, explicit_time?)
  end

  @doc "Whether a column name is `time` (in any case)."
  @spec time_name?(binary()) :: boolean()
  def time_name?(name) when is_binary(name),
    do: byte_size(name) == 4 and String.downcase(name) == "time"

  @doc "Normalises any spelling of `time` (`TIME`, `Time`) to `\"time\"`, leaving other names as written."
  @spec normalize_time(binary()) :: binary()
  def normalize_time(name) when is_binary(name),
    do: if(time_name?(name), do: "time", else: name)

  @doc "Whether an item is the `time` column (in any case)."
  @spec time_item?(item()) :: boolean()
  def time_item?({:column, column, _name}), do: time_name?(column)
  def time_item?(_item), do: false

  # The name the time column leads the answer with.
  @spec time_name([item()]) :: binary()
  defp time_name(items) do
    case Enum.find(items, &time_item?/1) do
      {:column, _column, name} -> name
      nil -> "time"
    end
  end

  @doc "The name an item is given, `nil` for what is named only once the rows are known."
  @spec item_name(item()) :: binary() | nil
  def item_name({:column, _column, name}), do: name
  def item_name({:aggregate, _fun, :star, _alias}), do: nil
  def item_name({:aggregate, fun, _arg, alias}), do: alias || InfluxQLExpr.function_name(fun)
  def item_name({:expr, ast, alias}), do: alias || InfluxQLExpr.name(ast)
  def item_name({:multi, kind, _field, _tags, _limit, alias}), do: alias || kind
  def item_name(_item), do: nil

  @doc "Replaces the output name or alias of an item with `name`."
  @spec rename(item(), binary()) :: item()
  def rename({:column, column, _name}, name), do: {:column, column, name}
  def rename({:aggregate, fun, arg, _alias}, name), do: {:aggregate, fun, arg, name}
  def rename({:expr, ast, _alias}, name), do: {:expr, ast, name}

  def rename({:multi, kind, field, tags, limit, _alias}, name),
    do: {:multi, kind, field, tags, limit, name}

  @doc "The name `name` becomes among those `taken`: itself, else `name_1`, `name_2`..."
  @spec unique(binary(), taken()) :: {binary(), taken()}
  def unique(name, taken), do: take(name, taken, %{})

  @typedoc "The names taken so far, each with the last number it was made unique with."
  @type taken :: %{binary() => non_neg_integer()}

  @doc "No name taken."
  @spec new_taken() :: taken()
  def new_taken, do: %{}

  @spec take(binary(), taken(), %{binary() => true}) :: {binary(), taken()}
  defp take(name, taken, reserved) do
    case taken do
      %{^name => last} -> numbered(name, last + 1, taken, reserved)
      _free -> {name, Map.put(taken, name, 0)}
    end
  end

  # The name taken again resumes counting where it stopped, so that a list of n equal names is
  # numbered in n steps and not n squared.
  defp numbered(base, count, taken, reserved) do
    candidate = "#{base}_#{count}"

    if Map.has_key?(taken, candidate) or Map.has_key?(reserved, candidate),
      do: numbered(base, count + 1, taken, reserved),
      else: {candidate, taken |> Map.put(base, count) |> Map.put(candidate, 0)}
  end

  # What may stand beside a `*`: other columns and wildcards, which are written out beside it
  # (see `InfluxQLWild`), and the time.
  defp star_companion?(:star), do: true
  defp star_companion?({:column, _column, _name}), do: true
  defp star_companion?({:wild_column, _target}), do: true
  defp star_companion?({:expr, {:ref, name}, _alias}), do: time_name?(name)
  defp star_companion?(_item), do: false

  @spec check([item()], boolean()) :: {:ok, [item()]} | {:error, binary()}
  defp check(items, explicit_time?) do
    cond do
      :star in items and Enum.any?(items, &(not star_companion?(&1))) ->
        {:error, "unsupported InfluxQL (* beside other select items)"}

      explicit_time? and time_name(items) != "time" and
          Enum.any?(items, &match?({:aggregate, _fun, _arg, _alias}, &1)) ->
        {:error, "unsupported InfluxQL (a renamed time column beside an aggregate)"}

      true ->
        {:ok, items}
    end
  end
end
