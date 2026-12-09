defmodule BolognesaWeb.LiveSupport.CatalogReturnTest do
  use ExUnit.Case, async: true

  alias BolognesaWeb.LiveSupport.CatalogReturn

  test "detail links carry the catalog search and a page after the first" do
    assert CatalogReturn.detail_params(%{library_id: 3}, "Serie", 2) ==
             %{library_id: 3, catalog_query: "Serie", catalog_page: 2}

    assert CatalogReturn.detail_params(%{}, "", 1) == %{}
    assert CatalogReturn.detail_params(%{}, ["bad"], 100_001) == %{}
  end

  test "the return link rebuilds the catalog URL and ignores malformed context" do
    params = %{"catalog_query" => "Serie", "catalog_page" => "2"}

    assert CatalogReturn.catalog_params(%{library_id: 3}, params) ==
             %{library_id: 3, query: "Serie", page: 2}

    malformed = %{"catalog_query" => ["bad"], "catalog_page" => "invalid"}
    assert CatalogReturn.catalog_params(%{library_id: 3}, malformed) == %{library_id: 3}
  end
end
