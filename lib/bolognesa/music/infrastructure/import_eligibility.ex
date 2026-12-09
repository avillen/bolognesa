defmodule Bolognesa.Music.Infrastructure.ImportEligibility do
  @moduledoc """
  The rule that makes an inventory file importable as music (decision 0018): available,
  in a music library, with a successful inspection of its current revision that found audio.

  `eligible/3` states it in queries; `audio?/1` states the audio part for loaded rows.
  """

  @doc "Whether a loaded inspection reports at least one audio stream."
  @spec audio?(%{tracks: map() | nil}) :: boolean()
  def audio?(inspection),
    do: Enum.any?(inspection.tracks["items"] || [], &(&1["kind"] == "audio"))

  @doc "Query condition over a file, its library and its inspection bindings."
  defmacro eligible(file, library, inspection) do
    quote do
      unquote(file).availability == :available and unquote(library).content_type == :music and
        unquote(inspection).state == :succeeded and
        unquote(inspection).observed_revision == unquote(file).revision and
        fragment(~s|? @> '{"items":[{"kind":"audio"}]}'::jsonb|, unquote(inspection).tracks)
    end
  end
end
