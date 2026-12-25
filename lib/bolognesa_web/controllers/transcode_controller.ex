defmodule BolognesaWeb.TranscodeController do
  alias Ecto.UUID
  use BolognesaWeb, :controller

  alias Bolognesa.Infrastructure.Observability.PlaybackEvents
  alias Bolognesa.Playback
  alias BolognesaWeb.MediaDelivery
  alias BolognesaWeb.Params

  @segment ~r/\Aseg-[0-9]{6,12}\.(ts|m4s)\z/

  @spec manifest(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def manifest(conn, params),
    do: serve(conn, params, "index.m3u8", "application/vnd.apple.mpegurl")

  @spec segment(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def segment(conn, %{"segment" => "init.mp4"} = params),
    do: serve(conn, params, "init.mp4", "video/mp4")

  def segment(conn, %{"segment" => name} = params) do
    case Regex.run(@segment, name, capture: :all_but_first) do
      ["ts"] -> serve(conn, params, name, "video/mp2t")
      ["m4s"] -> serve(conn, params, name, "video/mp4")
      _ -> reject_with_event(conn, :segment, :request_validation, :invalid_segment, 404)
    end
  end

  defp serve(conn, _params, name, mime_type) do
    with {:ok, movie_id} <- Params.fetch_positive(entry_param(conn.path_params)),
         {:ok, file_id} <- Params.fetch_positive(conn.path_params["file_id"]),
         {:ok, session} <-
           Playback.video_transcode_session(
             conn.assigns.current_scope.actor,
             {entry_kind(conn.path_params), movie_id},
             file_id,
             conn.path_params["session_id"]
           )
           |> stage(:session_validation),
         {:ok, resource} <- stage(open(session.directory, name), :resource_read) do
      try do
        case stage(touch_segment(session.id, name), :session_touch) do
          :ok ->
            conn
            |> MediaDelivery.with_resource(entry_kind(conn.path_params), file_id)
            |> put_resp_header("cache-control", "private, no-store")
            |> put_resp_content_type(mime_type)
            |> deliver(resource)

          error ->
            fail(conn, name, error)
        end
      after
        close(resource)
      end
    else
      error -> fail(conn, name, error)
    end
  end

  defp fail(conn, name, {:error, stage, reason}),
    do: reject_with_event(conn, resource_type(name), stage, reason, status(reason))

  defp fail(conn, name, _),
    do: reject_with_event(conn, resource_type(name), :request_validation, :invalid_reference, 404)

  defp stage({:error, reason}, stage), do: {:error, stage, reason}
  defp stage(result, _stage), do: result

  defp status(:unavailable), do: 503
  defp status(:source_changed), do: 409
  defp status(_reason), do: 404

  defp resource_type("index.m3u8"), do: :manifest
  defp resource_type(_name), do: :segment

  defp reject_with_event(conn, resource_type, stage, reason, status) do
    PlaybackEvents.emit([:bolognesa, :playback, :hls, :failed], %{count: 1}, %{
      session_id: safe_session_id(conn.path_params["session_id"]),
      resource_type: resource_type,
      failure_stage: stage,
      reason: reason,
      status: status
    })

    reject(conn, status)
  end

  defp safe_session_id(value) do
    case UUID.cast(value) do
      {:ok, id} -> id
      _ -> nil
    end
  end

  defp touch_segment(_id, name) when name in ["index.m3u8", "init.mp4"], do: :ok

  defp touch_segment(id, "seg-" <> name),
    do: Playback.touch_video_transcode(id, String.to_integer(Path.rootname(name)))

  # The playlist is small; segments are sent from an open descriptor, which stays readable
  # if FFmpeg or a session replacement deletes the file mid-request.
  defp open(directory, name) do
    path = Path.join(directory, name)

    case File.lstat(path) do
      {:ok, %{type: :regular}} -> open_regular(path, name)
      _ -> {:error, :not_found}
    end
  end

  defp open_regular(path, "index.m3u8"), do: File.read(path)

  defp open_regular(path, _name) do
    with {:ok, device} <- :file.open(path, [:read, :raw, :binary]),
         {:ok, size} <- :file.position(device, :eof) do
      {:ok, {device, size}}
    end
  end

  defp deliver(conn, manifest) when is_binary(manifest), do: send_resp(conn, 200, manifest)

  defp deliver(conn, {device, size}) do
    conn = put_resp_header(conn, "content-length", Integer.to_string(size))

    if conn.private[:original_method] == "HEAD" do
      send_resp(conn, 200, "")
    else
      case MediaDelivery.stream_bytes(send_chunked(conn, 200), device, 0, size, nil, &skip/2) do
        {:ok, conn, _} -> conn
        {:error, _stage, conn} -> conn
      end
    end
  end

  defp skip(_bytes, acc), do: acc

  defp close({device, _size}), do: :file.close(device)
  defp close(_manifest), do: :ok

  defp entry_kind(%{"movie_id" => _}), do: :movie
  defp entry_kind(%{"episode_id" => _}), do: :episode
  defp entry_kind(_), do: :invalid

  defp entry_param(%{"movie_id" => id}), do: id
  defp entry_param(%{"episode_id" => id}), do: id
  defp entry_param(_), do: nil

  defp reject(conn, status) do
    conn
    |> put_resp_header("cache-control", "private, no-store")
    |> send_resp(status, "")
  end
end
