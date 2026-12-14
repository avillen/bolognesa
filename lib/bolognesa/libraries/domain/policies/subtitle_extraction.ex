defmodule Bolognesa.Libraries.Domain.Policies.SubtitleExtraction do
  @moduledoc "Rules for extracting the embedded subtitles of a file revision."

  @doc "Attempts before a transient failure is stored for the revision."
  @spec max_attempts() :: pos_integer()
  def max_attempts, do: 3
end
