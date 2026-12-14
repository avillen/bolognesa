defmodule Bolognesa.Infrastructure.Persistence.SubtitleTrackSchema do
  @moduledoc false
  use Ecto.Schema

  @type t :: %__MODULE__{}

  @primary_key false
  schema "subtitle_tracks" do
    field :media_file_id, :id, primary_key: true
    field :observed_revision, :integer, primary_key: true
    field :stream_index, :integer, primary_key: true
    field :webvtt, :string

    field :failure_reason, Ecto.Enum,
      values: [:unreadable, :invalid_output, :timeout, :tool_unavailable, :source_inaccessible]

    field :inserted_at, :utc_datetime_usec
  end
end
