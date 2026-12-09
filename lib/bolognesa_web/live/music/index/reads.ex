defmodule BolognesaWeb.Music.Index.Reads do
  @moduledoc "The backend read that fills the music view the socket currently shows."
  alias Bolognesa.Music

  @doc "A function that reads the current view; it holds copies of the inputs, not the socket."
  @spec page(Phoenix.LiveView.Socket.t()) :: (-> term())
  def page(socket) do
    %{
      current_scope: %{actor: actor},
      navigation: %{active_library_id: library},
      browse_kind: kind,
      artist_id: artist,
      album_id: album,
      query: query,
      page: page
    } = socket.assigns

    fn -> read(kind, actor, artist, album, query, page, library) end
  end

  defp read(:tracks, actor, _artist, _album, query, page, library),
    do: Music.list_tracks(actor, query, page, library)

  defp read(:album, actor, _artist, album, query, page, library),
    do: Music.list_album_tracks(actor, album, query, page, library)

  defp read(kind, actor, artist, _album, query, page, library),
    do: Music.browse(actor, kind, artist, query, page, library)
end
