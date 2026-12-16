defmodule BolognesaWeb.MusicPlaybackController do
  use BolognesaWeb, :controller

  import BolognesaWeb.Params, only: [is_safe_id: 1]

  alias Bolognesa.Music
  alias Bolognesa.Playback
  alias BolognesaWeb.MediaDelivery
  alias BolognesaWeb.MusicPlaybackController.ZipStream
  alias BolognesaWeb.Params

  # Longest title kept in a ZIP entry, under the 255-byte file name limit of iOS and macOS.
  @max_name_bytes 180

  @error_responses %{
    unauthenticated: {401, :unauthenticated},
    forbidden: {403, :forbidden},
    invalid_query: {400, :invalid_request},
    invalid_request: {400, :invalid_request},
    not_found: {404, :not_found},
    missing: {404, :not_found},
    album_too_large: {422, :album_too_large},
    download_too_large: {413, :download_too_large},
    unavailable: {503, :unavailable}
  }

  @spec track(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def track(conn, %{"track_id" => track_id, "file_id" => file_id}) do
    with {:ok, actor} <- actor(conn),
         :ok <- validate_ids(track_id, file_id),
         {:ok, _source} <- Playback.start_track(actor, track_id, file_id),
         {:ok, track} <- Music.fetch_track(actor, track_id),
         :ok <- matching_file(track.file_id, file_id) do
      json(conn, %{
        track: public_track(track),
        src: track_src(track_id, file_id)
      })
    else
      :not_found -> error(conn, :not_found)
      {:error, reason} -> error(conn, reason)
    end
  end

  def track(conn, _params), do: error(conn, :invalid_request)

  @spec activity(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def activity(conn, %{"track_id" => track_id, "file_id" => file_id}) do
    with {:ok, actor} <- actor(conn),
         :ok <- validate_ids(track_id, file_id),
         {:ok, _source} <- Playback.start_track(actor, track_id, file_id),
         :ok <- Music.record_listening(actor, track_id, file_id) do
      json(conn, %{ok: true})
    else
      {:error, reason} -> error(conn, reason)
    end
  end

  def activity(conn, _params), do: error(conn, :invalid_request)

  @spec album(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def album(conn, %{"album_id" => album_id} = params) do
    library_id = Map.get(params, "library_id")

    with {:ok, actor} <- actor(conn),
         true <- is_safe_id(album_id) and (is_nil(library_id) or is_safe_id(library_id)),
         {:ok, tracks} <- Music.album_queue(actor, album_id, library_id) do
      json(conn, %{tracks: Enum.map(tracks, &queue_track/1)})
    else
      false -> error(conn, :invalid_request)
      {:error, reason} -> error(conn, reason)
    end
  end

  def album(conn, _params), do: error(conn, :invalid_request)

  @doc "Every ready track of an album as one uncompressed ZIP, generated while it is sent."
  @spec download(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def download(conn, %{"album_id" => album_text} = params) do
    with {:ok, actor} <- actor(conn),
         {:ok, album_id} <- Params.fetch_positive(album_text),
         {:ok, library_id} <- optional_id(params["library_id"]),
         {:ok, tracks} <- Music.album_queue(actor, album_id, library_id),
         {:ok, album} <- Music.list_album_tracks(actor, album_id, "", 1, library_id),
         {:ok, ready} <- ready_tracks(tracks) do
      prepare_download(conn, actor, album, ready)
    else
      {:error, reason} -> error(conn, reason)
    end
  end

  # Every file is authorized and opened once before the first byte, so a broken track is an
  # error response rather than a truncated archive.
  defp prepare_download(conn, actor, album, ready) do
    ready
    |> Enum.reduce_while([], fn {track, position}, entries ->
      case open_track(actor, track, fn source, _device -> source end) do
        {:ok, source} -> {:cont, [entry(track, position, source) | entries]}
        {:error, reason} -> {:halt, {track, reason}}
      end
    end)
    |> case do
      {track, reason} ->
        conn
        |> MediaDelivery.with_resource(:music, track.file_id)
        |> MediaDelivery.error_response(reason)

      entries ->
        send_archive(conn, actor, album, entries |> Enum.reverse() |> unique_names())
    end
  end

  defp send_archive(conn, actor, album, entries) do
    length = ZipStream.content_length(entries)
    name = [album.album_artist, album.heading] |> Enum.reject(&(&1 in [nil, ""]))

    # shortcut: sin ZIP64, los álbumes > 4 GiB se rechazan; añadir ZIP64 si aparece uno
    if length > ZipStream.max_length() do
      error(conn, :download_too_large)
    else
      conn =
        conn
        |> put_resp_header("cache-control", "private, no-store")
        |> put_resp_header("content-type", "application/zip")
        |> put_resp_header(
          "content-disposition",
          MediaDelivery.attachment(safe_name(Enum.join(name, " - ")) <> ".zip")
        )
        |> put_resp_header("content-length", Integer.to_string(length))

      if conn.private[:original_method] == "HEAD",
        do: send_resp(conn, 200, ""),
        else: conn |> send_chunked(200) |> stream_archive(actor, entries)
    end
  end

  defp stream_archive(conn, actor, entries) do
    entries
    |> Enum.reduce_while({:ok, conn, []}, fn entry, {:ok, conn, sent} ->
      case stream_entry(conn, actor, entry) do
        {:ok, conn, crc} -> {:cont, {:ok, conn, [Map.put(entry, :crc, crc) | sent]}}
        failure -> {:halt, failure}
      end
    end)
    |> case do
      {:ok, conn, sent} ->
        case MediaDelivery.send_bytes(conn, ZipStream.central_directory(Enum.reverse(sent))) do
          {:ok, conn} -> conn
          {:error, :chunk, conn} -> conn
        end

      # The client is gone.
      {:error, :chunk, conn} ->
        conn

      # Closing the connection short of its length makes the browser mark the download failed.
      {:error, _stage, _conn} ->
        exit(:shutdown)
    end
  end

  # Authorizes again: the session or the file may have changed since the download started.
  defp stream_entry(conn, actor, %{track: track, name: name, size: size}) do
    conn = MediaDelivery.with_resource(conn, :music, track.file_id)

    result =
      open_track(actor, track, fn
        %{size_bytes: ^size}, device ->
          with {:ok, conn} <- MediaDelivery.send_bytes(conn, ZipStream.local_header(name)),
               {:ok, conn, crc} <-
                 MediaDelivery.stream_bytes(conn, device, 0, size, 0, &:erlang.crc32(&2, &1)),
               {:ok, conn} <- MediaDelivery.send_bytes(conn, ZipStream.data_descriptor(crc, size)) do
            {:ok, conn, crc}
          end

        _source, _device ->
          {:error, :source_changed}
      end)

    case result do
      {:ok, {:error, :source_changed}} -> abort(conn, :source_changed)
      {:ok, sent} -> sent
      {:error, reason} -> abort(conn, reason)
    end
  end

  defp abort(conn, reason) do
    MediaDelivery.observe_failure(conn, :source_validation, reason, conn.status)
    {:error, :source, conn}
  end

  defp open_track(actor, track, fun) do
    with {:ok, source} <- Playback.start_track(actor, track.id, track.file_id),
         {:ok, %{device: device}} <- Playback.open_source(source) do
      try do
        {:ok, fun.(source, device)}
      after
        :file.close(device)
      end
    end
  end

  defp optional_id(nil), do: {:ok, nil}

  defp optional_id(text) do
    case Params.positive_integer(text) do
      nil -> {:error, :invalid_request}
      id -> {:ok, id}
    end
  end

  # Each ready track with its position in the album, which numbers tracks without a number tag.
  defp ready_tracks(tracks) do
    case tracks |> Enum.with_index(1) |> Enum.filter(&match?({%{state: :ready}, _}, &1)) do
      [] -> {:error, :not_found}
      ready -> {:ok, ready}
    end
  end

  defp entry(track, position, source) do
    number =
      (track.track_number || position) |> Integer.to_string() |> String.pad_leading(2, "0")

    %{
      track: track,
      size: source.size_bytes,
      stem: "#{number} - #{safe_name(track.title)}",
      extension: Path.extname(source.relative_path)
    }
  end

  defp safe_name(text), do: text |> String.replace(~r/[\/\\\p{Cc}]/u, "_") |> truncate()

  defp truncate(text) when byte_size(text) <= @max_name_bytes, do: text
  defp truncate(text), do: text |> String.slice(0, String.length(text) - 1) |> truncate()

  # Case-insensitive, like the file systems the archive is extracted on.
  defp unique_names(entries) do
    {named, _used} =
      Enum.map_reduce(entries, MapSet.new(), fn entry, used ->
        name =
          Stream.iterate(1, &(&1 + 1))
          |> Stream.map(&candidate(entry, &1))
          |> Enum.find(&(not MapSet.member?(used, String.downcase(&1))))

        {Map.put(entry, :name, name), MapSet.put(used, String.downcase(name))}
      end)

    named
  end

  defp candidate(%{stem: stem, extension: extension}, 1), do: stem <> extension
  defp candidate(%{stem: stem, extension: extension}, n), do: "#{stem} (#{n})#{extension}"

  defp actor(%{assigns: %{current_scope: %{actor: actor}}}) when not is_nil(actor),
    do: {:ok, actor}

  defp actor(_conn), do: {:error, :unauthenticated}

  defp validate_ids(track_id, file_id) do
    if is_safe_id(track_id) and is_safe_id(file_id), do: :ok, else: {:error, :invalid_request}
  end

  defp matching_file(file_id, file_id), do: :ok
  defp matching_file(_, _), do: {:error, :not_found}

  defp public_track(track) do
    %{
      id: track.id,
      file_id: track.file_id,
      library_id: track.library_id,
      artist_id: track.artist_id,
      album_id: track.album_id,
      title: track.title,
      artist: track.artist,
      album: track.album,
      duration_ms: track.duration_ms,
      state: track.state
    }
  end

  # Ready queue entries carry their route so progression needs no request between tracks;
  # the media request repeats the authorization.
  defp queue_track(%{state: :ready} = track),
    do: Map.put(public_track(track), :src, track_src(track.id, track.file_id))

  defp queue_track(track), do: public_track(track)

  defp track_src(track_id, file_id), do: ~p"/music/tracks/#{track_id}/media/#{file_id}"

  defp error(conn, reason) do
    {status, code} = Map.get(@error_responses, reason, {503, :unavailable})

    conn |> put_status(status) |> json(%{error: %{code: code}})
  end
end
