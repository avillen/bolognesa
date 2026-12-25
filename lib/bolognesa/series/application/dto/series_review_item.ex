defmodule Bolognesa.Series.Application.Dto.SeriesReviewItem do
  @moduledoc "Public series file review row."
  alias Bolognesa.Series.Domain.Entities.Identification
  alias Bolognesa.Series.Domain.ReadModels.ReviewEpisode
  alias Bolognesa.Series.Domain.ReadModels.ReviewSeriesFile
  alias Bolognesa.Series.Domain.ValueObjects.EpisodeSuggestion

  @type t :: %__MODULE__{
          file_id: pos_integer(),
          filename: binary(),
          availability: ReviewSeriesFile.availability(),
          state: Identification.state(),
          failure_reason: String.t() | nil,
          series_title: String.t() | nil,
          season_number: non_neg_integer() | nil,
          episode_numbers: [pos_integer()],
          manual?: boolean(),
          reviewable?: boolean(),
          suggestion: EpisodeSuggestion.t() | nil
        }

  defstruct [
    :file_id,
    :filename,
    :availability,
    :state,
    :failure_reason,
    :series_title,
    :season_number,
    :suggestion,
    episode_numbers: [],
    manual?: false,
    reviewable?: false
  ]

  @spec from_domain({ReviewSeriesFile.t(), [ReviewEpisode.t()]}) :: t()
  def from_domain({file, episodes}) do
    reference = List.first(episodes)

    %__MODULE__{
      file_id: file.id,
      filename: Path.basename(file.relative_path),
      availability: file.availability,
      state: file.identification.state,
      failure_reason: file.identification.failure_reason,
      series_title: if(reference, do: reference.series_title, else: nil),
      season_number: if(reference, do: reference.season_number, else: nil),
      episode_numbers: Enum.map(episodes, & &1.number),
      manual?: file.identification.origin == :manual,
      reviewable?: reviewable?(file),
      suggestion: EpisodeSuggestion.from_path(file.relative_path)
    }
  end

  # Mirrors the reader's review queue: what an administrator can resolve now.
  defp reviewable?(%{availability: availability, identification: decision}) do
    availability == :available and decision.state not in [:pending, :manual_unidentified] and
      (decision.state in [:unmatched, :failed] or decision.needs_review?)
  end
end
