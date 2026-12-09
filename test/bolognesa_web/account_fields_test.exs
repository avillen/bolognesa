defmodule BolognesaWeb.AccountFieldsTest do
  use ExUnit.Case, async: true

  alias BolognesaWeb.AccountFields
  alias BolognesaWeb.Users.Forms.Member
  alias Ecto.Changeset

  test "domain errors become translatable field errors" do
    changeset =
      %{"name" => "Bea", "email" => "bea@example.com"}
      |> Member.changeset()
      |> AccountFields.apply_errors(%{email: "taken", name: "invalid"})

    assert [{"ya está en uso", _}] = Keyword.get_values(changeset.errors, :email)
    assert [{"no es válido", _}] = Keyword.get_values(changeset.errors, :name)
  end

  test "the password rule rejects short and NUL-containing input" do
    for password <- ["1234567", "a\0bcdefgh", String.duplicate("a", 73)] do
      changeset =
        {%{}, %{password: :string}}
        |> Changeset.cast(%{password: password}, [:password])
        |> AccountFields.validate_password()

      refute changeset.valid?
    end

    ok =
      {%{}, %{password: :string}}
      |> Changeset.cast(%{password: "12345678"}, [:password])
      |> AccountFields.validate_password()

    assert ok.valid?
  end
end
