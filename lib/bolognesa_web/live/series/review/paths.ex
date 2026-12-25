defmodule BolognesaWeb.Series.Review.Paths do
  @moduledoc "URLs of the series review screen, keeping the queue across links."
  use BolognesaWeb, :verified_routes

  @spec review(:review | :other, pos_integer(), pos_integer() | nil) :: String.t()
  def review(queue, page, file_id \\ nil) do
    params =
      [queue: if(queue == :other, do: "other"), page: page, file_id: file_id]
      |> Enum.reject(fn {_key, value} -> is_nil(value) end)

    ~p"/series/review?#{params}"
  end
end
