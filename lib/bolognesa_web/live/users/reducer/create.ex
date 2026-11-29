defmodule BolognesaWeb.Users.Reducer.Create do
  @moduledoc false
  import Phoenix.Component, only: [assign: 2, assign: 3, to_form: 1]
  import Phoenix.LiveView, only: [put_flash: 3]
  use Gettext, backend: BolognesaWeb.Gettext
  alias Bolognesa.Accounts
  alias BolognesaWeb.Users.Forms.Member
  alias Ecto.Changeset

  @spec call(Phoenix.LiveView.Socket.t(), map()) :: Phoenix.LiveView.Socket.t()
  def call(socket, params) do
    changeset = Member.changeset(params)

    if changeset.valid?,
      do: save(socket, changeset),
      else: assign(socket, :form, to_form(%{changeset | action: :insert}))
  end

  defp save(socket, changeset) do
    attrs = Map.take(Changeset.apply_changes(changeset), [:name, :email])

    case Accounts.create_member(socket.assigns.current_scope.actor, attrs) do
      {:ok, {user, password}} ->
        assign(socket,
          form: to_form(Member.changeset()),
          generated: %{name: user.name, email: user.email, password: password}
        )

      {:error, {:invalid, errors}} ->
        changeset = Enum.reduce(errors, changeset, &add_error/2)
        assign(socket, :form, to_form(%{changeset | action: :insert}))

      {:error, _} ->
        put_flash(
          socket,
          :error,
          gettext("No se ha podido crear el usuario. Inténtalo de nuevo.")
        )
    end
  end

  defp add_error({:email, "taken"}, changeset),
    do: Changeset.add_error(changeset, :email, dgettext_noop("errors", "ya está en uso"))

  defp add_error({field, _}, changeset),
    do: Changeset.add_error(changeset, field, dgettext_noop("errors", "no es válido"))
end
