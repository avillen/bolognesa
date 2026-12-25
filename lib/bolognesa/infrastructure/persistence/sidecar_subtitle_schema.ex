defmodule Bolognesa.Infrastructure.Persistence.SidecarSubtitleSchema do
  @moduledoc """
  One version of a subtitle file next to a video. A changed file is stored as a new row, so the
  ID also identifies the version. Without text or failure, its conversion is pending.
  """
  use Ecto.Schema

  @type t :: %__MODULE__{}

  schema "sidecar_subtitles" do
    field :media_file_id, :id
    field :file_name, :binary
    field :size_bytes, :integer
    field :modified_at, :utc_datetime_usec
    field :language, :string
    field :forced, :boolean, default: false
    field :webvtt, :string

    field :failure_reason, Ecto.Enum,
      values: [:unreadable, :invalid_output, :timeout, :tool_unavailable, :source_inaccessible]
  end
end
