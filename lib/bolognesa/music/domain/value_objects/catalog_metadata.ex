defmodule Bolognesa.Music.Domain.ValueObjects.CatalogMetadata do
  @moduledoc "Musical metadata prepared for the catalog with fallbacks and a grouping parent."
  alias Bolognesa.Music.Domain.ValueObjects.FileTags

  @type t :: %__MODULE__{
          title: String.t(),
          artist: String.t() | nil,
          album_artist: String.t() | nil,
          album: String.t() | nil,
          source_parent: binary(),
          disc_number: pos_integer() | nil,
          track_number: pos_integer() | nil,
          year: pos_integer() | nil
        }

  defstruct [
    :title,
    :artist,
    :album_artist,
    :album,
    :source_parent,
    :disc_number,
    :track_number,
    :year
  ]

  @spec from_observation(%{
          :relative_path => binary(),
          :music_tags => FileTags.t(),
          optional(atom()) => any()
        }) :: t()
  def from_observation(observation) do
    tags = observation.music_tags
    parts = :binary.split(observation.relative_path, "/", [:global])
    filename = List.last(parts)
    {parent, folder_disc} = split_disc_folder(Enum.drop(parts, -1))

    %__MODULE__{
      title: tags.title || fallback(filename),
      artist: tags.artist,
      album_artist: tags.album_artist || tags.artist,
      album: tags.album,
      source_parent: Enum.join(parent, "/"),
      disc_number: tags.disc_number || folder_disc,
      track_number: tags.track_number,
      year: tags.year
    }
  end

  # A disc folder with a grandparent folds into it, so all discs share one album.
  defp split_disc_folder(dirs) when length(dirs) >= 2 do
    {parent, [folder]} = Enum.split(dirs, -1)

    with [_ | numbers] <- Regex.run(disc_folder(), folder),
         [disc] when disc > 0 <- for(n <- numbers, n != "", do: String.to_integer(n)) do
      {parent, disc}
    else
      _ -> {dirs, nil}
    end
  end

  defp split_disc_folder(dirs), do: {dirs, nil}

  defp disc_folder do
    # one alternative per wrapper: [..], (..) or bare
    ~r/\A(?:\[(?:cd|dis(?:c|k|co))[ _-]?(\d{1,2})\]|\((?:cd|dis(?:c|k|co))[ _-]?(\d{1,2})\)|(?:cd|dis(?:c|k|co))[ _-]?(\d{1,2}))\z/i
  end

  defp fallback(filename) do
    filename |> safe_utf8() |> Path.rootname()
  end

  defp safe_utf8(<<>>), do: ""
  defp safe_utf8(<<codepoint::utf8, rest::binary>>), do: <<codepoint::utf8>> <> safe_utf8(rest)
  defp safe_utf8(<<_invalid, rest::binary>>), do: "�" <> safe_utf8(rest)
end
