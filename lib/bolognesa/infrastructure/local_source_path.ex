defmodule Bolognesa.Infrastructure.LocalSourcePath do
  @moduledoc false

  @spec canonical_directory(String.t()) ::
          {:ok, String.t()} | {:error, :source_inaccessible | :source_outside_roots}
  def canonical_directory(path) do
    with {:ok, physical_path} <- real_path(path),
         :ok <- allowed?(physical_path),
         :ok <- readable?(physical_path) do
      {:ok, physical_path}
    end
  end

  @doc "Device and inode of a file, used to detect that a path now names something else."
  @spec identity(File.Stat.t()) :: {non_neg_integer(), non_neg_integer(), non_neg_integer()}
  def identity(stat), do: {stat.inode, stat.major_device, stat.minor_device}

  @doc "Classifies `path` without following a final link."
  @spec directory_status(String.t()) :: :readable | :unreadable | :not_directory | :inaccessible
  def directory_status(path) do
    case File.lstat(path, time: :posix) do
      {:ok, %{type: :directory, access: access}} when access in [:read, :read_write] -> :readable
      {:ok, %{type: :directory}} -> :unreadable
      {:ok, _} -> :not_directory
      {:error, _} -> :inaccessible
    end
  end

  @doc """
  Checks that `path` is a readable directory.

  Anything that is not a directory is reported as `unsafe_reason`; a directory that cannot be
  read, or a path that cannot be inspected, as `unreadable_reason`.
  """
  @spec physical_directory(String.t(), atom(), atom()) :: :ok | {:error, atom()}
  def physical_directory(path, unsafe_reason, unreadable_reason) do
    case directory_status(path) do
      :readable -> :ok
      :not_directory -> {:error, unsafe_reason}
      _unreadable -> {:error, unreadable_reason}
    end
  end

  defp real_path(path) do
    resolve(Path.expand(path), 0)
  end

  defp resolve(_path, depth) when depth > 40, do: {:error, :source_inaccessible}

  defp resolve(path, depth) do
    components = Path.split(path) |> tl()

    result =
      Enum.reduce_while(components, "/", fn component, parent ->
        candidate = Path.join(parent, component)

        case File.read_link(candidate) do
          {:ok, target} ->
            remaining = Enum.drop(components, length(Path.split(candidate)) - 1)
            expanded = Path.expand(target, parent)
            {:halt, {:link, Path.join([expanded | remaining])}}

          {:error, :einval} ->
            {:cont, candidate}

          {:error, _} ->
            {:halt, :missing}
        end
      end)

    case result do
      {:link, target} -> resolve(target, depth + 1)
      :missing -> {:error, :source_inaccessible}
      resolved -> {:ok, resolved}
    end
  end

  defp allowed?(path) do
    roots = Application.get_env(:bolognesa, :library_roots, [])

    if Enum.any?(roots, &allowed_root?(&1, path)),
      do: :ok,
      else: {:error, :source_outside_roots}
  end

  defp allowed_root?(root, path) do
    case real_path(root) do
      {:ok, physical_root} ->
        path == physical_root or String.starts_with?(path, physical_root <> "/")

      _ ->
        false
    end
  end

  defp readable?(path) do
    if File.dir?(path) and match?({:ok, _}, :file.list_dir_all(path)) and
         match?({:ok, _}, File.stat(Path.join(path, "."))),
       do: :ok,
       else: {:error, :source_inaccessible}
  end
end
