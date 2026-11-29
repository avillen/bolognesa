defmodule Bolognesa.Series.Application.UseCases.FetchSeriesSeason do
  @moduledoc "Authorize a season lookup for a manual episode selection."
  alias Bolognesa.Accounts
  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Series.Application.Ports.Providers.SeriesProvider
  alias Bolognesa.Series.Domain.ValueObjects.ProviderSeason

  @spec call(AuthenticatedUser.t(), pos_integer(), non_neg_integer(), SeriesProvider.adapter()) ::
          {:ok, ProviderSeason.t()}
          | {:error, :forbidden | :invalid_selection | SeriesProvider.reason()}
  def call(actor, id, number, provider) do
    with :ok <- Accounts.authorize(actor, :browse),
         :ok <- valid_ids(id, number) do
      provider.season(id, number)
    end
  end

  defp valid_ids(id, number)
       when is_integer(id) and id > 0 and is_integer(number) and number >= 0, do: :ok

  defp valid_ids(_, _), do: {:error, :invalid_selection}
end
