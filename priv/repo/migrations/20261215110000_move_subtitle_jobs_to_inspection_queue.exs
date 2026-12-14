defmodule Bolognesa.Repo.Migrations.MoveSubtitleJobsToInspectionQueue do
  use Ecto.Migration

  # Nothing runs the old queue any more, so jobs left there would never be picked up.
  def up do
    execute """
    UPDATE oban_jobs SET queue = 'media_inspections', priority = 9
    WHERE queue = 'subtitle_extractions'
      AND state NOT IN ('completed', 'cancelled', 'discarded')
    """
  end

  def down, do: :ok
end
