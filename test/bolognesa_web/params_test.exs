defmodule BolognesaWeb.ParamsTest do
  use ExUnit.Case, async: true

  import BolognesaWeb.Params, only: [is_safe_id: 1]
  alias Bolognesa.ReadQuery
  alias BolognesaWeb.Params

  test "positive_integer accepts only whole positive decimal text" do
    assert Params.positive_integer("42") == 42
    assert Params.positive_integer("0") == nil
    assert Params.positive_integer("-3") == nil
    assert Params.positive_integer("4x") == nil
    assert Params.positive_integer(nil) == nil
    assert Params.positive_integer(7) == nil
  end

  test "integer keeps the caller's bounds" do
    assert Params.integer("0", 0..10) == 0
    assert Params.integer("11", 0..10) == nil
  end

  test "page falls back to the first page outside the page bounds" do
    assert Params.page("3") == 3
    assert Params.page("100001") == 1
    assert Params.page(nil) == 1
  end

  test "fetch_positive wraps a positive id in a lookup result" do
    assert Params.fetch_positive("42") == {:ok, 42}
    assert Params.fetch_positive("0") == {:error, :not_found}
    assert Params.fetch_positive(nil) == {:error, :not_found}
  end

  test "is_safe_id accepts positive integers up to the browser's exact range" do
    assert is_safe_id(1)
    assert is_safe_id(9_007_199_254_740_991)
    refute is_safe_id(9_007_199_254_740_992)
    refute is_safe_id(0)
    refute is_safe_id("1")
  end

  test "max_page shares the read-query bound" do
    assert Params.max_page() == ReadQuery.max_page()
  end
end
