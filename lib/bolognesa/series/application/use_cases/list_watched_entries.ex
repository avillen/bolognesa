defmodule Bolognesa.Series.Application.UseCases.ListWatchedEntries do
  @moduledoc "Read the authenticated account's watched or played entries without inventory filtering."
  alias Bolognesa.Accounts
  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Series.Application.Ports.Readers.WatchedEntriesReader
  alias Bolognesa.Series.Domain.ReadModels.EntryStatus

  @spec call(
          AuthenticatedUser.t() | nil,
          WatchedEntriesReader.scope(),
          WatchedEntriesReader.adapter()
        ) ::
          {:ok, [EntryStatus.t()]} | {:error, :forbidden | :unavailable}
  def call(actor, scope, reader) do
    with :ok <- Accounts.authorize(actor, :browse),
         {:ok, entries} <- reader.list_entries(actor.id, scope) do
      {:ok, Enum.filter(entries, &(&1.last_watched_at || &1.play_count > 0))}
    end
  end
end
