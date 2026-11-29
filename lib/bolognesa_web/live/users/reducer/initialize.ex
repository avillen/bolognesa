defmodule BolognesaWeb.Users.Reducer.Initialize do
  @moduledoc false
  import Phoenix.Component, only: [assign: 2, to_form: 1]
  use Gettext, backend: BolognesaWeb.Gettext
  alias BolognesaWeb.Users.Forms.Member

  @spec call(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def call(socket) do
    assign(socket,
      page_title: gettext("Usuarios"),
      form: to_form(Member.changeset()),
      users: [],
      load_error: nil,
      generated: nil,
      delete_target: nil
    )
  end
end
