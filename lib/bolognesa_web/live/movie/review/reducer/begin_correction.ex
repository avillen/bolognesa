defmodule BolognesaWeb.Movie.Review.Reducer.BeginCorrection do
  @moduledoc false
  import Phoenix.Component, only: [assign: 3]
  alias Bolognesa.Movies
  alias BolognesaWeb.LiveSupport.AsyncRequest

  @spec call(Phoenix.LiveView.Socket.t(), pos_integer(), {:tmdb, pos_integer()} | :unidentified) ::
          Phoenix.LiveView.Socket.t()
  def call(%{assigns: %{saving?: true}} = socket, _file_id, _choice), do: socket

  def call(socket, file_id, choice) do
    actor = socket.assigns.current_scope.actor

    socket
    |> assign(:saving?, true)
    |> assign(:feedback, nil)
    |> AsyncRequest.start(:correction, fn -> Movies.correct(actor, file_id, choice) end)
  end
end
