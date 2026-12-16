defmodule BolognesaWeb.MusicPlaybackController.ZipStreamTest do
  use ExUnit.Case, async: true

  alias BolognesaWeb.MusicPlaybackController.ZipStream

  test "writes an archive of the predicted length that unzips to the original bytes" do
    files = [{"01 - Canción.mp3", "first bytes"}, {"02 - Ñandú.flac", <<0, 255, 1, 254>>}]

    entries =
      for {name, bytes} <- files,
          do: %{name: name, size: byte_size(bytes), crc: :erlang.crc32(bytes)}

    body =
      for {entry, {_, bytes}} <- Enum.zip(entries, files) do
        [
          ZipStream.local_header(entry.name),
          bytes,
          ZipStream.data_descriptor(entry.crc, entry.size)
        ]
      end

    archive = IO.iodata_to_binary([body, ZipStream.central_directory(entries)])

    assert byte_size(archive) == ZipStream.content_length(entries)
    assert {:ok, unzipped} = :zip.unzip(archive, [:memory])
    assert Enum.map(unzipped, fn {name, bytes} -> {List.to_string(name), bytes} end) == files
  end
end
