defmodule Bolognesa.Movies.Application.Dto.MovieReviewItem do
  @moduledoc "Identification and file details shown in the review list."

  alias Bolognesa.Movies.Domain.Entities.Identification
  alias Bolognesa.Movies.Domain.ReadModels.ReviewMovie
  alias Bolognesa.Movies.Domain.ReadModels.ReviewMovieFile
  alias Bolognesa.Movies.Domain.ValueObjects.TitleHint

  @type t :: %__MODULE__{
          file_id: pos_integer(),
          state: Identification.state(),
          failure_reason: binary() | nil,
          availability: ReviewMovieFile.availability(),
          filename: String.t(),
          movie_title: String.t() | nil,
          suggested_title: String.t() | nil,
          manual?: boolean(),
          reviewable?: boolean()
        }

  defstruct [
    :file_id,
    :state,
    :failure_reason,
    :availability,
    :filename,
    :movie_title,
    :suggested_title,
    manual?: false,
    reviewable?: false
  ]

  @spec from_domain({Identification.t(), ReviewMovieFile.t(), ReviewMovie.t() | nil}) :: t()
  def from_domain({%Identification{} = decision, %ReviewMovieFile{} = file, movie}) do
    %__MODULE__{
      file_id: file.id,
      state: decision.state,
      failure_reason: decision.failure_reason,
      availability: file.availability,
      filename: safe_basename(file.relative_path),
      movie_title: movie_title(movie),
      suggested_title: movie_title(movie) || hinted_title(file.relative_path),
      manual?: decision.origin == :manual,
      reviewable?: reviewable?(decision, file)
    }
  end

  # Mirrors the reader's review queue: what an administrator can resolve now.
  defp reviewable?(decision, file) do
    file.availability == :available and decision.state not in [:pending, :manual_unidentified] and
      (decision.state in [:unmatched, :failed] or decision.needs_review?)
  end

  defp hinted_title(path) do
    case TitleHint.from_path(path) do
      {:ok, %{title: title}} -> title
      {:error, _} -> nil
    end
  end

  defp movie_title(nil), do: nil
  defp movie_title(%ReviewMovie{title: title}), do: title

  defp safe_basename(path) when is_binary(path) do
    name = :filename.basename(path)
    if String.valid?(name), do: name, else: "Archivo"
  end
end
