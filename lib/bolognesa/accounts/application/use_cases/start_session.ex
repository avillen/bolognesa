defmodule Bolognesa.Accounts.Application.UseCases.StartSession do
  @moduledoc "Authenticate credentials and create a durable session."
  alias Bolognesa.Accounts.Application.Credentials
  alias Bolognesa.Accounts.Application.Ports.Repositories.UserRepository
  alias Bolognesa.Accounts.Application.Ports.Services.PasswordHasher
  alias Bolognesa.Accounts.Application.SessionIssuer
  alias Bolognesa.Accounts.Domain.Entities.Session
  alias Bolognesa.Accounts.Domain.Entities.User
  alias Bolognesa.Infrastructure.Observability.Events

  @spec call(User.email(), User.password(), UserRepository.adapter(), PasswordHasher.adapter()) ::
          {:ok, Session.token()} | {:error, :invalid_credentials | :unavailable}
  def call(email, password, repository, hasher) when is_binary(email) and is_binary(password) do
    normalized_email = email |> String.trim() |> String.downcase()

    result = authenticate(normalized_email, password, repository, hasher)
    observe(result)
    result
  end

  def call(_, _, _repository, _hasher), do: reject_credentials()

  defp authenticate(email, password, repository, hasher) do
    with {:ok, {user, _hash}} <- Credentials.verify(email, password, repository, hasher) do
      case SessionIssuer.issue(user.id, repository) do
        # The account was deleted after its password was verified.
        {:error, :not_found} -> {:error, :invalid_credentials}
        result -> result
      end
    end
  end

  defp reject_credentials do
    observe({:error, :invalid_credentials})
    {:error, :invalid_credentials}
  end

  defp observe({:error, :invalid_credentials}),
    do:
      Events.emit(:accounts, :session, :rejected, %{
        operation: :start,
        reason: :invalid_credentials
      })

  defp observe({:error, :unavailable}),
    do:
      Events.emit(:accounts, :session, :failed, %{operation: :start, reason: :storage_unavailable})

  defp observe(_), do: :ok
end
