defmodule Bolognesa.Libraries.Infrastructure.Services.FfmpegSidecarExtractor.TextEncoding do
  @moduledoc """
  Reads a text file's bytes as UTF-8: by its byte order mark when it has one, as UTF-8 when
  valid, and as Windows-1252 otherwise.
  """

  # Where Windows-1252 differs from Latin-1. The five bytes it leaves undefined stay as they are.
  @windows_1252 %{
    0x80 => 0x20AC,
    0x82 => 0x201A,
    0x83 => 0x0192,
    0x84 => 0x201E,
    0x85 => 0x2026,
    0x86 => 0x2020,
    0x87 => 0x2021,
    0x88 => 0x02C6,
    0x89 => 0x2030,
    0x8A => 0x0160,
    0x8B => 0x2039,
    0x8C => 0x0152,
    0x8E => 0x017D,
    0x91 => 0x2018,
    0x92 => 0x2019,
    0x93 => 0x201C,
    0x94 => 0x201D,
    0x95 => 0x2022,
    0x96 => 0x2013,
    0x97 => 0x2014,
    0x98 => 0x02DC,
    0x99 => 0x2122,
    0x9A => 0x0161,
    0x9B => 0x203A,
    0x9C => 0x0153,
    0x9E => 0x017E,
    0x9F => 0x0178
  }

  @spec to_utf8(binary()) :: {:ok, String.t()} | {:error, :invalid_text}
  def to_utf8(bytes) do
    {encoding, mark_size} = :unicode.bom_to_encoding(bytes)
    content = binary_part(bytes, mark_size, byte_size(bytes) - mark_size)

    case decode(content, encoding) do
      text when is_binary(text) -> without_nul(text)
      _invalid -> {:error, :invalid_text}
    end
  end

  # `:latin1` means there is no byte order mark.
  defp decode(content, encoding) when encoding in [:latin1, :utf8] do
    if String.valid?(content),
      do: content,
      else: for(<<byte <- content>>, into: "", do: <<Map.get(@windows_1252, byte, byte)::utf8>>)
  end

  defp decode(content, encoding), do: :unicode.characters_to_binary(content, encoding)

  # Binary content, or UTF-16 without its mark. PostgreSQL cannot store it either.
  defp without_nul(text) do
    if String.contains?(text, <<0>>), do: {:error, :invalid_text}, else: {:ok, text}
  end
end
