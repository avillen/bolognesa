defmodule Bolognesa.Accounts.Application.UseCases.StartPairedSession do
  @moduledoc """
  Create a durable session for an account whose signed-in device approved the pairing.

  The caller verifies the approval; see decision 0034.
  """
  alias Bolognesa.Accounts.Application.Ports.Repositories.UserRepository
  alias Bolognesa.Accounts.Application.SessionIssuer
  alias Bolognesa.Accounts.Domain.Entities.Session
  alias Bolognesa.Accounts.Domain.Entities.User
  alias Bolognesa.Infrastructure.Observability.Events

  @spec call(User.id(), UserRepository.adapter()) ::
          {:ok, Session.token()} | {:error, :not_found | :unavailable}
  def call(user_id, repository) when is_integer(user_id) and user_id > 0 do
    case SessionIssuer.issue(user_id, repository) do
      {:ok, _token} = result ->
        result

      # The account was deleted after it approved the pairing.
      {:error, :not_found} = error ->
        Events.emit(:accounts, :session, :rejected, %{operation: :start, reason: :not_found})
        error

      {:error, :unavailable} = error ->
        Events.emit(:accounts, :session, :failed, %{
          operation: :start,
          reason: :storage_unavailable
        })

        error
    end
  end
end
