defmodule Bolognesa.Accounts.Application.SessionIssuer do
  @moduledoc "Create a durable session for an account and return its raw token once."
  alias Bolognesa.Accounts.Application.Ports.Repositories.UserRepository
  alias Bolognesa.Accounts.Domain.Entities.Session
  alias Bolognesa.Accounts.Domain.Entities.User
  alias Bolognesa.Accounts.Domain.ValueObjects.Sessions.SessionToken
  alias Bolognesa.Infrastructure.Observability.Events

  @spec issue(User.id(), UserRepository.adapter()) ::
          {:ok, Session.token()} | {:error, :not_found | :unavailable}
  def issue(user_id, repository) do
    raw = :crypto.strong_rand_bytes(SessionToken.raw_byte_length())
    token = Base.url_encode64(raw, padding: false)
    session = Session.new(user_id, SessionToken.hash(raw), DateTime.utc_now())

    case repository.insert_session(session) do
      :ok ->
        Events.emit(:accounts, :session, :completed, %{operation: :start, user_id: user_id})
        {:ok, token}

      {:error, _reason} = error ->
        error
    end
  end
end
