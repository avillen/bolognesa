defmodule Bolognesa.Libraries.Infrastructure.Services.UnchangedMediaFile do
  @moduledoc """
  Runs a media tool on a library file's validated physical path and rejects its result
  when the library source or the file changed while it ran.
  """

  alias Bolognesa.Infrastructure.LocalSourcePath
  alias Bolognesa.Libraries.Domain.Entities.Library
  alias Bolognesa.Libraries.Domain.Entities.MediaFile

  @type error :: :source_changed | :source_inaccessible | :unsafe_entry | :unreadable

  @doc """
  Calls `operation` with the file's physical path. Its `{:ok, result}` is returned only when
  the source and the file still match what was validated before it ran; any other result of
  `operation` is returned as is.
  """
  @spec run(Library.t(), MediaFile.t(), (String.t() -> {:ok, result} | other)) ::
          {:ok, result} | {:error, error()} | other
        when result: term(), other: term()
  def run(library, file, operation) do
    with {:ok, root, source_identity} <- source(library.path),
         {:ok, path, before_identity} <- physical_file(root, file),
         {:ok, result} <- operation.(path),
         {:ok, after_root, after_source_identity} <- source(library.path),
         :ok <- same?(root, after_root),
         :ok <- same?(source_identity, after_source_identity),
         {:ok, after_path, after_identity} <- physical_file(after_root, file),
         :ok <- same?(path, after_path),
         :ok <- same?(before_identity, after_identity) do
      {:ok, result}
    end
  end

  defp source(path) do
    with {:ok, root} <- LocalSourcePath.canonical_directory(path),
         :ok <- same?(root, path),
         :ok <- source_ancestors(root),
         {:ok, stat} <- File.stat(root, time: :posix) do
      {:ok, root, LocalSourcePath.identity(stat)}
    else
      {:error, :source_changed} = error -> error
      _ -> {:error, :source_inaccessible}
    end
  end

  defp source_ancestors(root) do
    case physical_ancestors("", Enum.reject(Path.split(root), &(&1 == "/"))) do
      :ok -> :ok
      _ -> {:error, :source_inaccessible}
    end
  end

  defp physical_file(root, file) do
    parts = :binary.split(file.relative_path, "/", [:global])

    if Enum.any?(parts, &(&1 in ["", ".", ".."])) do
      {:error, :unsafe_entry}
    else
      validated_physical_file(root, file, parts)
    end
  end

  defp validated_physical_file(root, file, parts) do
    with :ok <- physical_ancestors(root, Enum.drop(parts, -1)),
         path = root <> "/" <> file.relative_path,
         {:ok, %{type: :regular, access: access} = stat} <- File.lstat(path, time: :posix),
         true <- access in [:read, :read_write],
         {:ok, modified_at} <- DateTime.from_unix(stat.mtime),
         :ok <- same?(file.size_bytes, stat.size),
         :ok <- same?(file.modified_at, modified_at) do
      {:ok, path, LocalSourcePath.identity(stat)}
    else
      {:ok, _} -> {:error, :unsafe_entry}
      false -> {:error, :unreadable}
      {:error, :source_changed} = error -> error
      {:error, :unsafe_entry} = error -> error
      _ -> {:error, :unreadable}
    end
  end

  defp physical_ancestors(root, parts) do
    parts
    |> Enum.scan(root, &(&2 <> "/" <> &1))
    |> Enum.reduce_while(:ok, fn path, :ok ->
      case LocalSourcePath.directory_status(path) do
        :readable -> {:cont, :ok}
        # A directory without read permission has always been reported as unsafe here.
        status when status in [:unreadable, :not_directory] -> {:halt, {:error, :unsafe_entry}}
        :inaccessible -> {:halt, {:error, :unreadable}}
      end
    end)
  end

  defp same?(%DateTime{} = stored, %DateTime{} = observed) do
    if DateTime.compare(stored, observed) == :eq,
      do: :ok,
      else: {:error, :source_changed}
  end

  defp same?(value, value), do: :ok
  defp same?(_, _), do: {:error, :source_changed}
end
