defmodule Bolognesa.Playback.Application.Ports.Repositories.PositionRepository do
  @moduledoc "One saved whole-file position per account and physical video file."

  @type adapter :: module()

  @doc "Read the account's saved position in the file, `nil` when there is none."
  @callback fetch(user_id :: pos_integer(), file_id :: pos_integer()) ::
              {:ok, non_neg_integer() | nil} | {:error, :unavailable}

  @doc "Upsert the account's position in the file, replacing any earlier one."
  @callback save(
              user_id :: pos_integer(),
              file_id :: pos_integer(),
              position_ms :: non_neg_integer(),
              DateTime.t()
            ) :: :ok | {:error, :unavailable}
end
