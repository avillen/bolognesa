defmodule Bolognesa.Playback.Application.UseCases.AuthorizeSource do
  @moduledoc "Authorize browsing and normalize a repository's currently linked source lookup."

  alias Bolognesa.Accounts
  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Playback.Application.Ports.Repositories.PlaybackRepository
  alias Bolognesa.Playback.Domain.ReadModels.Source

  @type error :: :forbidden | :not_found | :missing | :unavailable

  @doc """
  Fetch a source for an actor allowed to browse. Identifiers that failed their shape
  check (`valid_ids?` is `false`) never reach the repository and read as absent.
  """
  @spec call(
          AuthenticatedUser.t() | nil,
          boolean(),
          (-> PlaybackRepository.source_result())
        ) :: {:ok, Source.t()} | {:error, error()}
  def call(actor, valid_ids?, fetch) do
    with :ok <- Accounts.authorize(actor, :browse),
         true <- valid_ids? do
      case fetch.() do
        :not_found -> {:error, :not_found}
        result -> result
      end
    else
      false -> {:error, :not_found}
      error -> error
    end
  end
end
