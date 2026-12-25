defmodule Bolognesa.Libraries.Infrastructure.Services.LocalFileDiscovery do
  @moduledoc """
  Discovers physical candidates without writing to the source.

  Checks source identity and physical ancestors when entering and leaving each
  directory and after each sink. Entries are read with lstat, so links are never
  followed. These checks detect replacements observed by the walk; File APIs do
  not provide an atomic snapshot against concurrent filesystem changes.

  A video carries the subtitle files next to it, found by name and described by lstat. One that
  cannot be read is left out, without failing the walk.
  """
  @behaviour Bolognesa.Libraries.Application.Ports.Services.FileDiscovery

  alias Bolognesa.Infrastructure.LocalSourcePath
  alias Bolognesa.Libraries.Domain.Policies.MediaExtensions
  alias Bolognesa.Libraries.Domain.Policies.SidecarSubtitles
  alias Bolognesa.Libraries.Domain.ValueObjects.Files.DiscoveryRequest
  alias Bolognesa.Libraries.Domain.ValueObjects.Files.NewMediaFile
  alias Bolognesa.Libraries.Domain.ValueObjects.Files.NewSidecarSubtitle
  alias Bolognesa.Libraries.Infrastructure.Jobs.Policies.ScanPolicy

  @batch_size ScanPolicy.batch_size()

  @impl true
  def walk(%DiscoveryRequest{path: path, content_type: type}, sink) do
    with {:ok, root} <- LocalSourcePath.canonical_directory(path),
         :ok <- same_identity(path, root),
         {:ok, stat} <- source_stat(root),
         source = %{
           root: root,
           identity: LocalSourcePath.identity(stat),
           extensions: MediaExtensions.for_type(type),
           sidecars?: type != :music
         },
         {:ok, entries} <- list_directory(source, ""),
         :ok <- traverse(source, [frame(source, "", entries)], [], 0, sink) do
      revalidate_source(path, source)
    end
  end

  defp traverse(source, [], batch, _count, sink), do: emit_batch(source, batch, sink)

  defp traverse(source, [{directory, _sidecars, []} | stack], batch, count, sink) do
    with :ok <- check_directory(source, directory) do
      traverse(source, stack, batch, count, sink)
    end
  end

  defp traverse(source, [{directory, sidecars, [name | names]} | stack], batch, count, sink) do
    relative_path = join_relative(directory, name)
    remaining = [{directory, sidecars, names} | stack]

    with {:ok, stat} <- entry_stat(absolute_path(source, relative_path)) do
      visit(source, relative_path, stat, remaining, batch, count, sink)
    end
  end

  defp visit(source, path, %{type: :directory}, stack, batch, count, sink) do
    with {:ok, entries} <- list_directory(source, path) do
      traverse(source, [frame(source, path, entries) | stack], batch, count, sink)
    end
  end

  defp visit(source, path, %{type: :regular} = stat, stack, batch, count, sink) do
    if candidate?(source, path),
      do: add_candidate(source, path, stat, stack, batch, count, sink),
      else: traverse(source, stack, batch, count, sink)
  end

  defp visit(_source, _path, _stat, _stack, _batch, _count, _sink),
    do: {:error, :unsafe_entry}

  defp add_candidate(source, path, stat, stack, batch, count, sink) do
    with :ok <- readable_entry(stat),
         {:ok, modified_at} <- DateTime.from_unix(stat.mtime),
         {:ok, entry} <-
           NewMediaFile.new(%{
             relative_path: path,
             size_bytes: stat.size,
             modified_at: modified_at,
             sidecars: sidecars(source, path, stack)
           }) do
      continue_batch(source, stack, [entry | batch], count + 1, sink)
    else
      _ -> {:error, :entry_unreadable}
    end
  end

  # A pending directory: its path, its sidecars by video base and the names left to visit.
  defp frame(%{sidecars?: false}, directory, names), do: {directory, %{}, names}

  defp frame(source, directory, names) do
    # Only folders with sidecars pay for telling videos from directories named like one.
    videos =
      if Enum.any?(names, &SidecarSubtitles.sidecar?/1),
        do: Enum.filter(names, &(candidate?(source, &1) and regular?(source, directory, &1))),
        else: []

    {directory, SidecarSubtitles.by_video_base(names, videos), names}
  end

  defp regular?(source, directory, name) do
    path = absolute_path(source, join_relative(directory, name))
    match?({:ok, %{type: :regular}}, File.lstat(path))
  end

  defp candidate?(source, path),
    do: String.downcase(Path.extname(path), :ascii) in source.extensions

  # The directory of the file being visited is on top of the stack.
  defp sidecars(source, path, [{directory, sidecars, _names} | _stack]) do
    for sidecar <- Map.get(sidecars, path |> Path.basename() |> Path.rootname(), []),
        sidecar_path = absolute_path(source, join_relative(directory, sidecar.name)),
        {:ok, %{type: :regular} = stat} <- [File.lstat(sidecar_path, time: :posix)],
        readable_entry(stat) == :ok,
        {:ok, modified_at} <- [DateTime.from_unix(stat.mtime)] do
      %NewSidecarSubtitle{
        name: sidecar.name,
        size_bytes: stat.size,
        modified_at: modified_at,
        language: sidecar.language,
        forced?: sidecar.forced?
      }
    end
  end

  defp continue_batch(source, stack, batch, @batch_size, sink) do
    with :ok <- emit_batch(source, batch, sink) do
      traverse(source, stack, [], 0, sink)
    end
  end

  defp continue_batch(source, stack, batch, count, sink),
    do: traverse(source, stack, batch, count, sink)

  defp emit_batch(_source, [], _sink), do: :ok

  defp emit_batch(source, batch, sink) do
    with :ok <- sink.(Enum.reverse(batch)) do
      batch
      |> Enum.map(&relative_parent(&1.relative_path))
      |> Enum.uniq()
      |> Enum.reduce_while(:ok, fn directory, :ok ->
        continue_check(check_directory(source, directory))
      end)
    end
  end

  defp list_directory(source, directory) do
    with :ok <- check_directory(source, directory),
         {:ok, names} <- :file.list_dir_all(absolute_path(source, directory)) do
      {:ok, names |> Enum.map(&IO.chardata_to_string/1) |> Enum.sort()}
    else
      {:error, reason} when reason in [:source_changed, :source_inaccessible, :unsafe_entry] ->
        {:error, reason}

      {:error, _} ->
        {:error, :entry_unreadable}
    end
  end

  defp check_directory(source, relative_path) do
    with :ok <- check_source_ancestors(source.root),
         {:ok, stat} <- source_stat(source.root),
         :ok <- same_identity(source.identity, LocalSourcePath.identity(stat)) do
      check_descendant_ancestors(source, relative_path)
    end
  end

  defp check_source_ancestors(root) do
    Enum.reduce_while(ancestor_paths(root), :ok, fn path, :ok ->
      continue_check(
        LocalSourcePath.physical_directory(path, :source_changed, :source_inaccessible)
      )
    end)
  end

  defp check_descendant_ancestors(_source, ""), do: :ok

  defp check_descendant_ancestors(source, relative_path) do
    Enum.reduce_while(ancestor_paths(relative_path), :ok, fn path, :ok ->
      continue_check(
        LocalSourcePath.physical_directory(
          absolute_path(source, path),
          :unsafe_entry,
          :entry_unreadable
        )
      )
    end)
  end

  defp source_stat(root) do
    case File.stat(root, time: :posix) do
      {:ok, stat} -> {:ok, stat}
      {:error, _} -> {:error, :source_inaccessible}
    end
  end

  defp entry_stat(path) do
    case File.lstat(path, time: :posix) do
      {:ok, stat} -> {:ok, stat}
      {:error, _} -> {:error, :entry_unreadable}
    end
  end

  defp revalidate_source(path, source) do
    with {:ok, root} <- LocalSourcePath.canonical_directory(path),
         :ok <- same_identity(source.root, root) do
      check_directory(source, "")
    end
  end

  defp readable_entry(%{access: access}) when access in [:read, :read_write], do: :ok
  defp readable_entry(_), do: {:error, :entry_unreadable}

  defp same_identity(identity, identity), do: :ok
  defp same_identity(_, _), do: {:error, :source_changed}

  defp ancestor_paths(path) do
    path |> Path.split() |> Enum.scan(&Path.join(&2, &1))
  end

  defp absolute_path(source, ""), do: source.root
  defp absolute_path(source, path), do: source.root <> "/" <> path

  defp join_relative("", name), do: name
  defp join_relative(directory, name), do: directory <> "/" <> name

  defp relative_parent(path) do
    case Path.dirname(path) do
      "." -> ""
      directory -> directory
    end
  end

  defp continue_check(:ok), do: {:cont, :ok}
  defp continue_check({:error, _} = error), do: {:halt, error}
end
