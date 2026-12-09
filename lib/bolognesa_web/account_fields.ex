defmodule BolognesaWeb.AccountFields do
  @moduledoc """
  Web validation shared by the account forms.

  Forms check the shape of the input; the Accounts facade validates it again and its
  errors are shown beside their fields with `apply_errors/2`.
  """
  use Gettext, backend: BolognesaWeb.Gettext
  import Ecto.Changeset

  alias Ecto.Changeset

  @email_shape ~r/\A[^\s@]+@[^\s@]+\.[^\s@]+\z/

  @doc "Checks that the email looks like `name@host.tld`."
  @spec validate_email(Changeset.t()) :: Changeset.t()
  def validate_email(changeset), do: validate_format(changeset, :email, @email_shape)

  @doc "Checks the password length and the absence of NUL bytes before the backend does."
  @spec validate_password(Changeset.t()) :: Changeset.t()
  def validate_password(changeset) do
    validate_change(changeset, :password, fn :password, password ->
      if byte_size(password) in 8..72 and :binary.match(password, <<0>>) == :nomatch,
        do: [],
        else: [password: password_message()]
    end)
  end

  @doc "Message for a password that is too short, too long or holds a NUL byte."
  @spec password_message() :: String.t()
  def password_message,
    do: dgettext_noop("errors", "debe tener entre 8 y 72 bytes y no contener caracteres nulos")

  @doc "Adds the facade's `{:invalid, errors}` to the changeset as translatable messages."
  @spec apply_errors(Changeset.t(), %{optional(atom()) => String.t()}) :: Changeset.t()
  def apply_errors(changeset, errors), do: Enum.reduce(errors, changeset, &add_domain_error/2)

  defp add_domain_error({:email, "taken"}, changeset),
    do: add_error(changeset, :email, dgettext_noop("errors", "ya está en uso"))

  defp add_domain_error({field, _reason}, changeset),
    do: add_error(changeset, field, dgettext_noop("errors", "no es válido"))
end
