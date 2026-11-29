defmodule BolognesaWeb.Settings.Forms.Password do
  @moduledoc "The password change form. It never carries the typed passwords."
  import Phoenix.Component, only: [to_form: 2]
  use Gettext, backend: BolognesaWeb.Gettext
  alias Bolognesa.Accounts.Application.UseCases.ChangePassword
  alias Phoenix.HTML.Form

  @spec build(ChangePassword.errors()) :: Form.t()
  def build(errors \\ %{}) do
    # Blank params mark the fields as used, so their errors are shown.
    to_form(
      %{"current_password" => "", "new_password" => ""},
      as: :password,
      errors: Enum.map(errors, fn {field, _} -> {field, {message(field), []}} end),
      action: :update
    )
  end

  defp message(:current_password), do: dgettext_noop("errors", "no es correcta")

  defp message(:new_password),
    do: dgettext_noop("errors", "debe tener entre 12 y 72 bytes y no contener caracteres nulos")
end
