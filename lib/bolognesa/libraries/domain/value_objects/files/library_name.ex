defmodule Bolognesa.Libraries.Domain.ValueObjects.Files.LibraryName do
  @moduledoc "A library name: valid UTF-8, trimmed, 1 to 120 bytes."

  @spec new(term()) :: {:ok, String.t()} | {:error, :invalid_name}
  def new(name) when is_binary(name) do
    if String.valid?(name), do: trimmed(name), else: {:error, :invalid_name}
  end

  def new(_), do: {:error, :invalid_name}

  defp trimmed(name) do
    name = String.trim(name)
    if byte_size(name) in 1..120, do: {:ok, name}, else: {:error, :invalid_name}
  end
end
