defmodule BolognesaWeb.MediaController do
  use BolognesaWeb, :controller

  alias Bolognesa.Playback
  alias BolognesaWeb.MediaDelivery
  alias BolognesaWeb.MediaMime
  alias BolognesaWeb.Params

  # A week of playback, far beyond any file.
  @max_offset_ms 604_800_000

  @spec show(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def show(conn, %{"movie_id" => entry_text, "file_id" => file_text}),
    do: serve_entry(conn, :movie, entry_text, file_text)

  @spec episode(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def episode(conn, %{"episode_id" => entry_text, "file_id" => file_text}),
    do: serve_entry(conn, :episode, entry_text, file_text)

  @doc "Serves a movie file's subtitle track, embedded or `sidecar-<id>`, as WebVTT."
  @spec subtitles(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def subtitles(conn, %{"movie_id" => entry_text} = params),
    do: serve_subtitles(conn, :movie, entry_text, params)

  @doc "Serves an episode file's subtitle track, embedded or `sidecar-<id>`, as WebVTT."
  @spec episode_subtitles(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def episode_subtitles(conn, %{"episode_id" => entry_text} = params),
    do: serve_subtitles(conn, :episode, entry_text, params)

  @spec track(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def track(conn, %{"track_id" => entry_text, "file_id" => file_text}),
    do: serve_entry(conn, :music, entry_text, file_text)

  defp serve_entry(conn, kind, entry_text, file_text) do
    download? = conn.params["download"] == "1"
    conn = MediaDelivery.with_resource(conn, kind, file_text)
    actor = conn.assigns.current_scope.actor

    with {:ok, entry_id} <- Params.fetch_positive(entry_text),
         {:ok, file_id} <- Params.fetch_positive(file_text),
         {:ok, source} <- start(actor, kind, entry_id, file_id),
         {:ok, mime_type} <- MediaMime.for_path(source.relative_path, media_kind(kind)) do
      MediaDelivery.serve(conn, source, mime_type, download?)
    else
      {:error, reason} -> MediaDelivery.error_response(conn, reason)
    end
  end

  # `offset_ms` is the start of the converted session the cues are timed for.
  defp serve_subtitles(conn, kind, entry_text, params) do
    file_text = params["file_id"]
    conn = MediaDelivery.with_resource(conn, kind, file_text)
    actor = conn.assigns.current_scope.actor

    with {:ok, entry_id} <- Params.fetch_positive(entry_text),
         {:ok, file_id} <- Params.fetch_positive(file_text),
         {:ok, track_id} <- fetch_track_id(params["track"]),
         {:ok, offset_ms} <- fetch_integer(Map.get(params, "offset_ms", "0"), 0..@max_offset_ms),
         {:ok, webvtt} <-
           Playback.fetch_subtitle(actor, {kind, entry_id}, file_id, track_id, offset_ms) do
      conn
      |> put_resp_header("cache-control", "private, no-store")
      |> put_resp_content_type("text/vtt")
      |> send_resp(200, webvtt)
    else
      {:error, reason} -> MediaDelivery.error_response(conn, reason)
    end
  end

  defp fetch_track_id("sidecar-" <> id) do
    with {:ok, id} <- Params.fetch_positive(id), do: {:ok, {:sidecar, id}}
  end

  defp fetch_track_id(index), do: fetch_integer(index, 0..65_535)

  defp fetch_integer(value, range) do
    case Params.integer(value, range) do
      nil -> {:error, :not_found}
      integer -> {:ok, integer}
    end
  end

  defp start(actor, :music, track_id, file_id), do: Playback.start_track(actor, track_id, file_id)

  defp start(actor, kind, entry_id, file_id),
    do: Playback.start_video(actor, {kind, entry_id}, file_id)

  defp media_kind(:music), do: :music
  defp media_kind(_kind), do: :video
end
