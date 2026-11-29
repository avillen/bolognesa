defmodule Bolognesa.Accounts.Domain.ValueObjects.Sessions.AccountFields do
  @moduledoc "Normalization and validation rules shared by account names, emails and passwords."
  alias Bolognesa.Accounts.Domain.Entities.User

  @type field :: :name | :email | :password
  @type errors :: %{optional(field()) => String.t()}

  @email_pattern ~r/\A[a-z0-9.!#$%&'*+\/?^_`{|}~-]+@[a-z0-9]+(?:[a-z0-9-]*[a-z0-9])?(?:\.[a-z0-9]+(?:[a-z0-9-]*[a-z0-9])?)+\z/

  @spec normalize_name(term()) :: User.name() | nil
  def normalize_name(value) when is_binary(value) do
    if String.valid?(value), do: String.trim(value), else: nil
  end

  def normalize_name(_), do: nil

  @spec normalize_email(term()) :: User.email() | nil
  def normalize_email(value) when is_binary(value) do
    if String.valid?(value) and ascii?(value),
      do: value |> String.trim() |> String.downcase(),
      else: nil
  end

  def normalize_email(_), do: nil

  @spec validate_name(errors(), User.name() | nil) :: errors()
  def validate_name(errors, name) do
    if is_binary(name) and byte_size(name) in 1..120,
      do: errors,
      else: Map.put(errors, :name, "invalid")
  end

  @spec validate_email(errors(), User.email() | nil) :: errors()
  def validate_email(errors, email) do
    if is_binary(email) and byte_size(email) <= 254 and Regex.match?(@email_pattern, email),
      do: errors,
      else: Map.put(errors, :email, "invalid")
  end

  @spec validate_password(errors(), term()) :: errors()
  def validate_password(errors, password) do
    if valid_password?(password),
      do: errors,
      else: Map.put(errors, :password, "invalid")
  end

  @spec valid_password?(term()) :: boolean()
  def valid_password?(password) do
    is_binary(password) and byte_size(password) in 12..72 and
      :binary.match(password, <<0>>) == :nomatch
  end

  defp ascii?(value), do: value |> :binary.bin_to_list() |> Enum.all?(&(&1 < 128))
end
