defmodule BolognesaWeb.LiveSupport.CatalogReturn do
  @moduledoc """
  Validated return context from a paginated catalog (movies, series) to its detail screens.

  Catalog links carry the search and page as `catalog_query` and `catalog_page` beside the
  library, and detail screens rebuild the catalog URL from them, so their return link leads
  to the same search and page. Malformed values are left out.
  """
  alias BolognesaWeb.Params

  @max_page Params.max_page()

  @doc "Params a catalog adds to its detail links."
  @spec detail_params(map(), term(), term()) :: map()
  def detail_params(library_params, query, page),
    do: library_params |> put_query(query) |> put_page(:catalog_page, page)

  @doc "Params of the catalog URL a detail screen returns to, from the params it received."
  @spec catalog_params(map(), map()) :: map()
  def catalog_params(library_params, params) do
    context = detail_params(library_params, params["catalog_query"], params["catalog_page"])

    library_params
    |> copy_param(:query, context[:catalog_query])
    |> copy_param(:page, context[:catalog_page])
  end

  @doc "Adds a page after the first under `key`; the first page and invalid input are left out."
  @spec put_page(map(), atom(), term()) :: map()
  def put_page(params, key, page) when is_integer(page) and page > 1 and page <= @max_page,
    do: Map.put(params, key, page)

  def put_page(params, key, text) when is_binary(text),
    do: put_page(params, key, Params.positive_integer(text))

  def put_page(params, _key, _page), do: params

  defp put_query(params, query) when is_binary(query) and query != "",
    do: Map.put(params, :catalog_query, query)

  defp put_query(params, _query), do: params

  defp copy_param(params, _key, nil), do: params
  defp copy_param(params, key, value), do: Map.put(params, key, value)
end
