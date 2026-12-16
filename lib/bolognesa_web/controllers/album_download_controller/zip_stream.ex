defmodule BolognesaWeb.AlbumDownloadController.ZipStream do
  @moduledoc """
  Records of an uncompressed (store) ZIP written front to back: each file is a local header, its
  bytes and a data descriptor with the CRC-32, followed at the end by the central directory.
  Names are UTF-8. No ZIP64.
  """

  # Version 2.0; flags: data descriptor (bit 3) and UTF-8 names (bit 11); method store.
  @version 20
  @flags 0x0808
  # 1980-01-01 00:00, the earliest DOS date.
  @time 0
  @date 0x0021

  # Fixed sizes of the local header, data descriptor, central entry and end record.
  @local 30
  @descriptor 16
  @central 46
  @ending 22

  @type entry :: %{
          name: String.t(),
          size: non_neg_integer(),
          crc: non_neg_integer()
        }

  @doc "Longest archive whose sizes and offsets fit without ZIP64 (0xFFFFFFFF is reserved)."
  @spec max_length() :: pos_integer()
  def max_length, do: 0xFFFFFFFE

  @doc "Exact length of the archive holding `entries`, known before reading any file."
  @spec content_length([%{name: String.t(), size: non_neg_integer()}]) :: pos_integer()
  def content_length(entries) do
    Enum.reduce(entries, @ending, fn %{name: name, size: size}, total ->
      total + @local + @descriptor + @central + 2 * byte_size(name) + size
    end)
  end

  @spec local_header(String.t()) :: binary()
  def local_header(name) do
    <<0x04034B50::32-little, @version::16-little, @flags::16-little, 0::16, @time::16-little,
      @date::16-little, 0::32, 0::32, 0::32, byte_size(name)::16-little, 0::16, name::binary>>
  end

  @spec data_descriptor(non_neg_integer(), non_neg_integer()) :: binary()
  def data_descriptor(crc, size),
    do: <<0x08074B50::32-little, crc::32-little, size::32-little, size::32-little>>

  @doc "Central directory and end record of `entries`, given in the order they were written."
  @spec central_directory([entry()]) :: iodata()
  def central_directory(entries) do
    {records, offset} =
      Enum.map_reduce(entries, 0, fn %{name: name, size: size} = entry, offset ->
        {central_record(entry, offset), offset + @local + byte_size(name) + size + @descriptor}
      end)

    count = length(entries)

    [
      records,
      <<0x06054B50::32-little, 0::32, count::16-little, count::16-little,
        IO.iodata_length(records)::32-little, offset::32-little, 0::16>>
    ]
  end

  defp central_record(%{name: name, size: size, crc: crc}, offset) do
    <<0x02014B50::32-little, @version::16-little, @version::16-little, @flags::16-little, 0::16,
      @time::16-little, @date::16-little, crc::32-little, size::32-little, size::32-little,
      byte_size(name)::16-little, 0::16, 0::16, 0::16, 0::16, 0::32, offset::32-little,
      name::binary>>
  end
end
