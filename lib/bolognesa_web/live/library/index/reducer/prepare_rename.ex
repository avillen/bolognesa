defmodule BolognesaWeb.Library.Index.Reducer.PrepareRename do
  @moduledoc "Prefills the rename form with the current name of the prepared library."
  import Phoenix.Component, only: [assign: 3, to_form: 2]

  alias BolognesaWeb.Library.Index.Forms.Library

  @spec call(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def call(%{assigns: %{rename_target: %{name: name}}} = socket) do
    socket
    |> assign(:rename_form, to_form(Library.rename_changeset(%{name: name}), as: :rename))
    |> assign(:rename_error, nil)
  end

  def call(socket), do: socket
end
