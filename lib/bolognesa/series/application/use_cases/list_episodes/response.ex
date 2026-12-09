defmodule Bolognesa.Series.Application.UseCases.ListEpisodes.Response do
  @moduledoc "Public episode page result."
  alias Bolognesa.Series.Application.Ports.Readers.SeriesReader
  alias Bolognesa.Series.Application.UseCases.ListEpisodes.Item, as: EpisodeListItem
  alias Bolognesa.Series.Domain.ReadModels.EntryStatus
  alias Bolognesa.Series.Domain.ReadModels.Episode
  alias Bolognesa.Series.Domain.ReadModels.EpisodeVersion
  alias Bolognesa.Series.Domain.ReadModels.Season
  alias Bolognesa.Series.Domain.ReadModels.Series
  alias Bolognesa.Series.Domain.ValueObjects.Entry

  @type t :: %__MODULE__{
          season: Season.t(),
          series: Series.t(),
          items: [EpisodeListItem.t()],
          total: non_neg_integer(),
          page_size: SeriesReader.page_size()
        }

  defstruct [:season, :series, :items, :total, :page_size]

  @spec from_domain(
          {Season.t(), Series.t(),
           [{Episode.t(), pos_integer() | nil, EpisodeVersion.count(), EpisodeVersion.count()}],
           Episode.count(), SeriesReader.page_size()},
          [EntryStatus.t()]
        ) :: t()
  def from_domain({season, series, rows, total, page_size}, watched) do
    watched = Map.new(watched, &{EntryStatus.entry(&1), {&1.last_watched_at, &1.play_count}})

    %__MODULE__{
      season: season,
      series: series,
      items:
        Enum.map(rows, fn {episode, part, _, _} = row ->
          entry = %Entry{episode_id: episode.id, part_number: part}
          {at, count} = Map.get(watched, entry, {nil, 0})
          EpisodeListItem.from_domain(row, at, count)
        end),
      total: total,
      page_size: page_size
    }
  end
end
