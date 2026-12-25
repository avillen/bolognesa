defmodule Bolognesa.Series.Domain.ValueObjects.EpisodeSuggestion do
  @moduledoc """
  Tolerant prefill for manual review, derived from a relative filename. It only suggests:
  automatic identification keeps the strict `EpisodeHint.from_path/1`.
  """
  alias Bolognesa.Series.Domain.ValueObjects.EpisodeHint
  alias Bolognesa.Series.Domain.ValueObjects.TitleHint

  @type t :: %__MODULE__{
          title: String.t(),
          season_number: non_neg_integer() | nil,
          episode_numbers: [pos_integer()]
        }

  defstruct [:title, :season_number, episode_numbers: []]

  # Video resolutions and codec names look like `season x episode` markers.
  @noise ~r/(?<!\d)(?:\d{3,4}x\d{3,4}|\d+x26[45])(?!\d)/iu
  @marker ~r/(?<!\d)(?:s\d+e\d+|\d{1,2}x\d{1,3}(?!\d))/iu

  @spec from_path(binary()) :: t() | nil
  def from_path(path) when is_binary(path) do
    if String.valid?(path) and byte_size(path) <= 4096 and Path.type(path) == :relative,
      do: suggest(path)
  end

  defp suggest(path) do
    stem =
      path
      |> Path.basename(Path.extname(path))
      |> String.replace(@noise, "")
      |> String.trim_trailing()

    exact(path, stem) || tolerant(path, stem)
  end

  defp exact(path, stem) do
    name = stem <> Path.extname(path)
    directory = Path.dirname(path)
    renamed = if directory == ".", do: name, else: Path.join(directory, name)

    case EpisodeHint.from_path(renamed) do
      {:ok, hint} ->
        %__MODULE__{
          title: hint.title,
          season_number: hint.season_number,
          episode_numbers: hint.episode_numbers
        }

      {:error, _} ->
        nil
    end
  end

  defp tolerant(path, stem) do
    case Regex.run(@marker, stem, return: :index) do
      [{offset, _}] ->
        prefix = binary_part(stem, 0, offset)
        marker = binary_part(stem, offset, byte_size(stem) - offset)

        if Regex.match?(~r/\p{L}\z/u, prefix),
          do: glued(path, prefix, marker),
          else: title_only(usable_title(prefix) || folder_title(path))

      nil ->
        season_folder? = EpisodeHint.season_folder?(Path.basename(Path.dirname(path)))
        title_only(if season_folder?, do: folder_title(path), else: usable_title(stem))
    end
  end

  # A marker stuck to the title, as in `TitleWords5x14`: the series folder names it best.
  defp glued(path, prefix, marker) do
    spaced = String.replace(prefix, ~r/(?<=\p{Ll})(?=\p{Lu})/u, " ")

    exact(path, " " <> marker) || exact(path, spaced <> " " <> marker) ||
      title_only(folder_title(path) || usable_title(spaced))
  end

  defp title_only(nil), do: nil
  defp title_only(title), do: %__MODULE__{title: title}

  defp folder_title(path) do
    case EpisodeHint.folder_title(path) do
      {:ok, %{title: title}} -> title
      {:error, _} -> nil
    end
  end

  defp usable_title(text) do
    with {:ok, %{title: title}} <- TitleHint.from_title(text),
         true <- Regex.match?(~r/\p{L}/u, title) do
      title
    else
      _ -> nil
    end
  end
end
