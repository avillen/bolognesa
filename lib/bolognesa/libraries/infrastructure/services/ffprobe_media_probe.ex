defmodule Bolognesa.Libraries.Infrastructure.Services.FfprobeMediaProbe do
  @moduledoc "Probes a validated physical file and rechecks it after the command."
  @behaviour Bolognesa.Libraries.Application.Ports.Services.MediaProbe

  alias Bolognesa.Infrastructure.LocalSourcePath
  alias Bolognesa.Libraries.Application.Ports.Services.MediaProbe
  alias Bolognesa.Libraries.Domain.Entities.Library
  alias Bolognesa.Libraries.Domain.Entities.MediaFile
  alias Bolognesa.Libraries.Infrastructure.Services.BoundedCommand
  alias Bolognesa.Libraries.Infrastructure.Services.FfprobeJson

  @timeout_ms 30_000
  @max_bytes 262_144
  @args [
    "-v",
    "quiet",
    "-show_data",
    "-show_format",
    "-show_streams",
    "-show_entries",
    "format=format_name,duration:stream=index,codec_type,codec_name,codec_tag_string,extradata,width,height,channels,profile,level,pix_fmt,bits_per_raw_sample,r_frame_rate,bit_rate,sample_rate,color_transfer,color_primaries,color_space:stream_disposition=attached_pic,default:stream_tags=language",
    "-of",
    "json"
  ]

  @impl true
  def inspect(library, file), do: inspect(library, file, [])

  @doc "Diagnostic result retaining a bounded failure stage without logging."
  @spec inspect(
          Library.t(),
          MediaFile.t(),
          keyword()
        ) :: MediaProbe.result()
  def inspect(library, file, opts) do
    with {:ok, root, source_identity} <- source(library.path),
         {:ok, path, before_identity} <- physical_file(root, file),
         {:ok, media} <- probe(path, library.content_type, opts),
         {:ok, after_root, after_source_identity} <- source(library.path),
         :ok <- same?(root, after_root),
         :ok <- same?(source_identity, after_source_identity),
         {:ok, after_path, after_identity} <- physical_file(after_root, file),
         :ok <- same?(path, after_path),
         :ok <- same?(before_identity, after_identity) do
      {:ok, media}
    else
      {:error, :failed} ->
        {:error, :unreadable, :ffprobe}

      {:error, :unreadable} ->
        {:error, :unreadable, :file_access}

      {:error, :too_large} ->
        {:error, :invalid_output}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp probe(path, content_type, opts) do
    deadline = System.monotonic_time(:millisecond) + Keyword.get(opts, :timeout_ms, @timeout_ms)
    opts = Keyword.put(opts, :probe_deadline_ms, deadline)

    with {:ok, output} <- run_probe(path, content_type, opts, []) do
      parse_probe(output, path, content_type, opts)
    end
  end

  defp parse_probe(output, path, content_type, opts) do
    case FfprobeJson.parse(output, content_type || :movie) do
      {:error, :invalid_output} = error ->
        retry_mp3(error, output, path, content_type, opts)

      result ->
        result
    end
  end

  defp retry_mp3(error, output, path, :music, opts) do
    with true <- String.downcase(Path.extname(path), :ascii) == ".mp3",
         {:ok, %{"format" => %{"format_name" => "mpeg"}}} <- Jason.decode(output) do
      probe_mp3(path, opts)
    else
      _ -> error
    end
  end

  defp retry_mp3(error, _output, _path, _content_type, _opts), do: error

  defp probe_mp3(path, opts) do
    with {:ok, output} <- run_probe(path, :music, opts, ["-f", "mp3"]) do
      FfprobeJson.parse(output, :music)
    end
  end

  defp run_probe(path, content_type, opts, input_args) do
    remaining_ms = Keyword.fetch!(opts, :probe_deadline_ms) - System.monotonic_time(:millisecond)

    if remaining_ms > 0 do
      BoundedCommand.run(
        Keyword.get(opts, :executable, System.find_executable("ffprobe") || "ffprobe"),
        args(content_type) ++ input_args ++ [path],
        remaining_ms,
        Keyword.get(opts, :max_bytes, @max_bytes)
      )
    else
      {:error, :timeout}
    end
  end

  defp args(:music) do
    Enum.map(@args, fn
      "format=" <> _ = entries ->
        String.replace(
          entries,
          "stream_tags=language",
          "stream_tags=language,title,artist,album_artist,albumartist,album,disc,discnumber,track,tracknumber,date,year"
        ) <>
          ":format_tags=title,artist,album_artist,albumartist,album,disc,discnumber,track,tracknumber,date,year"

      arg ->
        arg
    end)
  end

  defp args(_type), do: @args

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
