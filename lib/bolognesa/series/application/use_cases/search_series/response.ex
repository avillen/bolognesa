defmodule Bolognesa.Series.Application.UseCases.SearchSeries.Response do
  @moduledoc "Public series page result."
  alias Bolognesa.Series.Application.Ports.Readers.SeriesReader
  alias Bolognesa.Series.Application.UseCases.SearchSeries.Item, as: SeriesListItem
  alias Bolognesa.Series.Domain.ReadModels.Episode
  alias Bolognesa.Series.Domain.ReadModels.Series

  @type t :: %__MODULE__{
          items: [SeriesListItem.t()],
          total: Series.count(),
          page_size: SeriesReader.page_size()
        }

  defstruct [:items, :total, :page_size]

  @spec from_domain(
          {[{Series.t(), Episode.count(), Episode.count()}], Series.count(),
           SeriesReader.page_size()}
        ) :: t()
  def from_domain({rows, total, page_size}) do
    %__MODULE__{
      items: Enum.map(rows, &SeriesListItem.from_domain/1),
      total: total,
      page_size: page_size
    }
  end
end
