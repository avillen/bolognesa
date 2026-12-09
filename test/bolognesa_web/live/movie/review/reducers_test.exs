defmodule BolognesaWeb.Movie.Review.ReducersTest do
  use ExUnit.Case, async: true

  alias BolognesaWeb.Movie.Review.Reducer.ApplyCandidatesResult
  alias BolognesaWeb.Movie.Review.Reducer.ApplyCorrectionResultCoordinator
  alias BolognesaWeb.Movie.Review.Reducer.ApplySelectedResult
  alias BolognesaWeb.Movie.Review.Reducer.BeginCorrection
  alias BolognesaWeb.Movie.Review.Reducer.Initialize
  alias BolognesaWeb.Movie.Review.Reducer.Search
  alias BolognesaWeb.Movie.Review.Reducer.SelectFile
  alias Phoenix.Component

  setup do
    socket =
      Initialize.call(%Phoenix.LiveView.Socket{
        assigns: %{__changed__: %{}},
        private: %{live_temp: %{}, lifecycle: %Phoenix.LiveView.Lifecycle{}}
      })

    %{socket: socket}
  end

  test "a late search result cannot replace the newer one", %{socket: socket} do
    current = make_ref()
    socket = Component.assign(socket, requests: %{candidates: current}, searching?: true)

    assert ApplyCandidatesResult.call(socket, make_ref(), {:ok, {:ok, [:late]}}) == socket

    applied = ApplyCandidatesResult.call(socket, current, {:ok, {:ok, [:current]}})
    assert applied.assigns.candidates == [:current]
    assert applied.assigns.searching? == false
    assert applied.assigns.requests == %{}
  end

  test "a second submit and a new search are ignored while saving", %{socket: socket} do
    socket = Component.assign(socket, saving?: true, selected_file_id: 7)

    assert BeginCorrection.call(socket, 7, :unidentified) == socket
    assert Search.call(socket, "Another") == socket
  end

  test "selecting another file discards pending results", %{socket: socket} do
    ref = make_ref()

    socket =
      Component.assign(socket,
        requests: %{candidates: ref, correction: ref, selected: ref},
        searching?: true,
        saving?: true
      )

    selected = SelectFile.call(socket, 7)

    assert selected.assigns.requests == %{}
    assert selected.assigns.selected_file_id == 7
    assert ApplyCandidatesResult.call(selected, ref, {:exit, {:shutdown, :cancel}}) == selected
    assert ApplySelectedResult.call(selected, ref, {:exit, {:shutdown, :cancel}}) == selected

    assert ApplyCorrectionResultCoordinator.call(selected, ref, {:exit, {:shutdown, :cancel}}) ==
             selected
  end
end
