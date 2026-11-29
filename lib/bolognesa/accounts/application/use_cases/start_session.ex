defmodule Bolognesa.Accounts.Application.UseCases.StartSession do
  @moduledoc "Authenticate credentials and create a durable session."
  alias Bolognesa.Accounts.Application.Credentials
  alias Bolognesa.Accounts.Application.Ports.Repositories.UserRepository
  alias Bolognesa.Accounts.Application.Ports.Services.PasswordHasher
  alias Bolognesa.Accounts.Domain.Entities.Session
  alias Bolognesa.Accounts.Domain.Entities.User
  alias Bolognesa.Accounts.Domain.ValueObjects.Sessions.SessionToken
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
      create_session(user, repository)
    end
  end

  defp create_session(user, repository) do
    raw = :crypto.strong_rand_bytes(SessionToken.raw_byte_length())
    token = Base.url_encode64(raw, padding: false)
    session = Session.new(user.id, SessionToken.hash(raw), DateTime.utc_now())

    case repository.insert_session(session) do
      :ok ->
        Events.emit(:accounts, :session, :completed, %{operation: :start, user_id: user.id})
        {:ok, token}

      {:error, :unavailable} = error ->
        error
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
