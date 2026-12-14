defmodule BolognesaWeb.Library.Index.Reducer.ValidateRename do
  @moduledoc false
  import Phoenix.Component, only: [assign: 3, to_form: 2]

  alias BolognesaWeb.Library.Index.Forms.Library

  @spec call(Phoenix.LiveView.Socket.t(), map()) :: Phoenix.LiveView.Socket.t()
  def call(socket, params) do
    changeset = Library.rename_changeset(params)
    assign(socket, :rename_form, to_form(%{changeset | action: :validate}, as: :rename))
  end
end
