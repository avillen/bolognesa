defmodule BolognesaWeb.LiveSupport.Catalog do
  @moduledoc """
  Shared loading steps for paginated catalog screens (movies, series).

  Each screen keeps its own reducers and decides what to read; this module owns the
  common assigns, the stale-request handling, and the recently watched shelf.
  `key` names both the item stream and the `{key, request_id}` async operation;
  `recent_key` names both the shelf assign and its async operation. Loading assigns
  `:detail_params`, which detail links carry to return to the same search and page.
  """
  import Phoenix.Component, only: [assign: 3, to_form: 2]
  import Phoenix.LiveView, only: [cancel_async: 2, start_async: 3, stream: 3, stream: 4]

  alias BolognesaWeb.LiveSupport.CatalogReturn
  alias BolognesaWeb.Params
  alias Phoenix.LiveView.Socket

  @doc "The search and page a catalog URL asks for."
  @spec params(map()) :: {String.t(), pos_integer()}
  def params(params) do
    {Map.get(params, "query", ""), Params.page(params["page"])}
  end

  @doc "URL params for a new search within the current library."
  @spec search_params(Socket.t(), String.t()) :: map()
  def search_params(socket, query), do: Map.put(socket.assigns.library_params, :query, query)

  @spec initialize(Socket.t(), atom(), atom()) :: Socket.t()
  def initialize(socket, key, recent_key) do
    socket
    |> assign(:query, "")
    |> assign(:page, 1)
    |> assign(:page_size, 0)
    |> assign(:total, 0)
    |> assign(:loading?, true)
    |> assign(:error, nil)
    |> assign(recent_key, [])
    |> assign(:recent_scope, :unloaded)
    |> assign(:request_id, nil)
    |> assign(:detail_params, %{})
    |> assign(:form, to_form(%{"query" => ""}, as: :search))
    |> stream(key, [])
  end

  @spec load(Socket.t(), atom(), String.t(), pos_integer(), (-> term())) :: Socket.t()
  def load(socket, key, query, page, read) do
    request_id = make_ref()
    detail_params = CatalogReturn.detail_params(socket.assigns.library_params, query, page)

    # The new request discards the previous result, so stop its read instead of letting it run.
    socket
    |> cancel_async({key, socket.assigns.request_id})
    |> assign(:query, query)
    |> assign(:page, page)
    |> assign(:loading?, true)
    |> assign(:error, nil)
    |> assign(:request_id, request_id)
    |> assign(:form, to_form(%{"query" => query}, as: :search))
    |> assign(:detail_params, detail_params)
    |> start_async({key, request_id}, read)
  end

  @spec apply_result(Socket.t(), atom(), reference(), term(), String.t()) :: Socket.t()
  def apply_result(%{assigns: %{request_id: request_id}} = socket, key, request_id, result, error) do
    case result do
      {:ok, {:ok, %{items: items, total: total, page_size: page_size}}} ->
        socket
        |> assign(:loading?, false)
        |> assign(:total, total)
        |> assign(:page_size, page_size)
        |> stream(key, items, reset: true)

      _ ->
        socket
        |> assign(:loading?, false)
        |> assign(:error, error)
    end
  end

  def apply_result(socket, _key, _request_id, _result, _error), do: socket

  @doc """
  The shelf ignores query and page, so it reads again only when the library changes
  or the previous read failed.
  """
  @spec load_recent(Socket.t(), atom(), (-> term())) :: Socket.t()
  def load_recent(
        %{
          assigns: %{recent_scope: {:library, id}, navigation: %{active_library_id: id}}
        } = socket,
        _,
        _
      ),
      do: socket

  def load_recent(socket, recent_key, read) do
    socket
    |> assign(recent_key, [])
    |> assign(:recent_scope, {:library, socket.assigns.navigation.active_library_id})
    |> cancel_async(recent_key)
    |> start_async(recent_key, read)
  end

  @doc "Any failure leaves the shelf hidden and lets the next navigation read it again."
  @spec apply_recent(Socket.t(), atom(), term()) :: Socket.t()
  def apply_recent(socket, recent_key, {:ok, {:ok, recent}}),
    do: assign(socket, recent_key, recent)

  def apply_recent(socket, recent_key, _result),
    do: socket |> assign(recent_key, []) |> assign(:recent_scope, :unloaded)
end
