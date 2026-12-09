defmodule BolognesaWeb.Music.Index.Paths do
  @moduledoc "Music screen paths. `Forms.Filters` parses these parameters back."
  use BolognesaWeb, :verified_routes

  @spec index(map()) :: String.t()
  def index(params), do: ~p"/music?#{params}"

  @spec view(map(), :artists | :albums | :tracks) :: String.t()
  def view(library_params, view), do: index(Map.put(library_params, :view, view))

  @doc "Albums of an artist, or of the whole library without one."
  @spec albums(map(), pos_integer() | nil) :: String.t()
  def albums(library_params, nil), do: view(library_params, :albums)
  def albums(library_params, artist_id), do: artist(library_params, artist_id)

  @spec artist(map(), pos_integer()) :: String.t()
  def artist(library_params, id),
    do: index(Map.merge(library_params, %{view: :albums, artist_id: id}))

  @spec album(map(), pos_integer()) :: String.t()
  def album(params, id), do: index(Map.merge(params, %{view: :album, album_id: id}))

  @spec search(map(), String.t()) :: String.t()
  def search(browse_params, query), do: index(Map.put(browse_params, :query, query))

  @spec page(map(), String.t(), pos_integer()) :: String.t()
  def page(browse_params, query, page),
    do: index(Map.merge(browse_params, %{query: query, page: page}))
end
