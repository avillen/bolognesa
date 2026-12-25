defmodule BolognesaWeb.AlbumDownloadController.EntryNames do
  @moduledoc """
  File names inside an album ZIP: `NN - Title.ext`, safe to extract and unique regardless of
  case. `NN` is the track number, or the position in the album when there is no number tag.
  """

  # Longest title kept in a ZIP entry, under the 255-byte file name limit of iOS and macOS.
  @max_name_bytes 180

  @type entry :: %{
          :track => %{
            :track_number => integer() | nil,
            :title => String.t(),
            optional(atom()) => any()
          },
          :position => pos_integer(),
          :extension => String.t(),
          optional(atom()) => any()
        }

  @doc "Adds its `:name` to each entry, keeping their order."
  @spec put_names([entry()]) :: [map()]
  def put_names(entries) do
    {named, _used} =
      Enum.map_reduce(entries, MapSet.new(), fn entry, used ->
        stem = stem(entry)

        # Case-insensitive, like the file systems the archive is extracted on.
        name =
          Stream.iterate(1, &(&1 + 1))
          |> Stream.map(&candidate(stem, entry.extension, &1))
          |> Enum.find(&(not MapSet.member?(used, String.downcase(&1))))

        {Map.put(entry, :name, name), MapSet.put(used, String.downcase(name))}
      end)

    named
  end

  @doc "`text` without path separators or control characters, cut to fit a file name."
  @spec safe_name(String.t()) :: String.t()
  def safe_name(text), do: text |> String.replace(~r/[\/\\\p{Cc}]/u, "_") |> truncate()

  defp stem(%{track: track, position: position}) do
    number =
      (track.track_number || position) |> Integer.to_string() |> String.pad_leading(2, "0")

    "#{number} - #{safe_name(track.title)}"
  end

  defp truncate(text) when byte_size(text) <= @max_name_bytes, do: text
  defp truncate(text), do: text |> String.slice(0, String.length(text) - 1) |> truncate()

  defp candidate(stem, extension, 1), do: stem <> extension
  defp candidate(stem, extension, n), do: "#{stem} (#{n})#{extension}"
end
