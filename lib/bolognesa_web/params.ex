defmodule BolognesaWeb.Params do
  @moduledoc """
  Parses integer web parameters such as IDs and page numbers.

  Each function returns `nil` for missing, malformed, or out-of-range input so
  callers can choose their own fallback.
  """

  alias Bolognesa.ReadQuery

  # Largest integer a browser represents exactly; ids from JSON or events stay below it.
  @max_safe_integer 9_007_199_254_740_991

  @doc "Parses a positive integer such as an ID."
  @spec positive_integer(term()) :: pos_integer() | nil
  def positive_integer(value) do
    case parse(value) do
      int when is_integer(int) and int > 0 -> int
      _ -> nil
    end
  end

  @doc "Parses a positive integer into a lookup result, `:not_found` when it is not one."
  @spec fetch_positive(term()) :: {:ok, pos_integer()} | {:error, :not_found}
  def fetch_positive(value) do
    case positive_integer(value) do
      nil -> {:error, :not_found}
      id -> {:ok, id}
    end
  end

  @doc "Guard for an integer id a browser can represent exactly."
  defguard is_safe_id(value)
           when is_integer(value) and value > 0 and value <= @max_safe_integer

  @doc "Highest accepted page number."
  @spec max_page() :: pos_integer()
  def max_page, do: ReadQuery.max_page()

  @doc "Parses an integer within `range`."
  @spec integer(term(), Range.t()) :: integer() | nil
  def integer(value, range) do
    int = parse(value)
    if is_integer(int) and int in range, do: int
  end

  @doc "Parses a catalog page number, falling back to the first page."
  @spec page(term()) :: pos_integer()
  def page(value), do: integer(value, 1..max_page()) || 1

  defp parse(value) when is_binary(value) do
    case Integer.parse(value) do
      {int, ""} -> int
      _ -> nil
    end
  end

  defp parse(_value), do: nil
end
