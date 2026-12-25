defmodule Bolognesa.Libraries.Infrastructure.Services.FfprobeMediaProbe do
  @moduledoc "Probes a validated physical file and rechecks it after the command."
  @behaviour Bolognesa.Libraries.Application.Ports.Services.MediaProbe

  alias Bolognesa.Libraries.Application.Ports.Services.MediaProbe
  alias Bolognesa.Libraries.Domain.Entities.Library
  alias Bolognesa.Libraries.Domain.Entities.MediaFile
  alias Bolognesa.Libraries.Infrastructure.Services.BoundedCommand
  alias Bolognesa.Libraries.Infrastructure.Services.FfprobeJson
  alias Bolognesa.Libraries.Infrastructure.Services.UnchangedMediaFile

  @timeout_ms 30_000
  @max_bytes 262_144
  @args [
    "-v",
    "quiet",
    "-show_data",
    "-show_format",
    "-show_streams",
    "-show_entries",
    "format=format_name,duration:stream=index,codec_type,codec_name,codec_tag_string,extradata,width,height,channels,profile,level,pix_fmt,bits_per_raw_sample,r_frame_rate,bit_rate,sample_rate,color_transfer,color_primaries,color_space:stream_disposition=attached_pic,default,forced:stream_tags=language",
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
    case UnchangedMediaFile.run(library, file, &probe(&1, library.content_type, opts)) do
      {:ok, media} ->
        {:ok, media}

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

    with {:ok, output} <- probe_all(path, content_type, opts) do
      parse_probe(output, path, content_type, opts)
    end
  end

  # Embedded fonts are dumped as extradata; probing by stream type leaves attachments out.
  defp probe_all(path, content_type, opts) do
    with {:error, :too_large} <- run_probe(path, content_type, opts, []),
         {:ok, video} <- probe_type(path, content_type, opts, "v"),
         {:ok, audio} <- probe_type(path, content_type, opts, "a"),
         {:ok, subtitle} <- probe_type(path, content_type, opts, "s") do
      streams =
        Enum.sort_by(video["streams"] ++ audio["streams"] ++ subtitle["streams"], & &1["index"])

      {:ok, Jason.encode!(%{video | "streams" => streams})}
    end
  end

  defp probe_type(path, content_type, opts, type) do
    with {:ok, output} <- run_probe(path, content_type, opts, ["-select_streams", type]) do
      case Jason.decode(output) do
        {:ok, %{"format" => _, "streams" => streams} = probe} when is_list(streams) ->
          {:ok, probe}

        _ ->
          {:error, :invalid_output}
      end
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
         {:ok, %{"format" => %{"format_name" => format}}} when format in ["mpeg", "flv"] <-
           Jason.decode(output) do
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
end
