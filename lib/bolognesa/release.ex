defmodule Bolognesa.Release do
  alias Ecto.Migrator

  @moduledoc """
  Used for executing DB release tasks when run in production without Mix
  installed.
  """
  @app :bolognesa

  @spec migrate() :: [{:ok, [integer()], [atom()]}]
  def migrate do
    load_app()

    for repo <- repos() do
      {:ok, _, _} = Migrator.with_repo(repo, &Migrator.run(&1, :up, all: true))
    end
  end

  @spec pending_migrations?() :: boolean()
  def pending_migrations? do
    load_app()

    Enum.any?(repos(), fn repo ->
      {:ok, pending, _} =
        Migrator.with_repo(repo, fn repo ->
          Enum.any?(Migrator.migrations(repo), &match?({:down, _, _}, &1))
        end)

      pending
    end)
  end

  @spec rollback(Bolognesa.Repo, non_neg_integer()) :: {:ok, [integer()], [atom()]}
  def rollback(repo, version) do
    load_app()
    {:ok, _, _} = Migrator.with_repo(repo, &Migrator.run(&1, :down, to: version))
  end

  defp repos do
    Application.fetch_env!(@app, :ecto_repos)
  end

  defp load_app do
    # Many platforms require SSL when connecting to the database
    Application.ensure_all_started(:ssl)
    Application.ensure_loaded(@app)
  end
end
