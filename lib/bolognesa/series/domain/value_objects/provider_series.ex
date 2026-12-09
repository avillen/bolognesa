defmodule Bolognesa.Series.Domain.ValueObjects.ProviderSeries do
  @moduledoc "Provider metadata for a series, validated before it enters the catalog."
  alias Bolognesa.Series.Domain.ValueObjects.SeriesCandidate

  @type t :: %__MODULE__{
          provider_id: pos_integer(),
          title: String.t(),
          year: integer() | nil,
          overview: String.t() | nil,
          poster_path: String.t() | nil,
          backdrop_path: String.t() | nil
        }

  defstruct [:provider_id, :title, :year, :overview, :poster_path, :backdrop_path]

  @spec new(map()) :: {:ok, t()} | {:error, :invalid_response}
  def new(attrs) do
    case SeriesCandidate.new(attrs) do
      {:ok, candidate} ->
        {:ok,
         %__MODULE__{
           provider_id: candidate.provider_id,
           title: candidate.title,
           year: candidate.year,
           poster_path: candidate.poster_path,
           backdrop_path: SeriesCandidate.image_path(Map.get(attrs, :backdrop_path)),
           overview: optional_overview(Map.get(attrs, :overview))
         }}

      _ ->
        {:error, :invalid_response}
    end
  end

  defp optional_overview(value) when is_binary(value),
    do: if(String.valid?(value) and byte_size(value) <= 2000, do: value, else: nil)

  defp optional_overview(_), do: nil
end
