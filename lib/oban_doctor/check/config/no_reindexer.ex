defmodule ObanDoctor.Check.Config.NoReindexer do
  @moduledoc """
  Checks for Oban instances without the Reindexer plugin configured.

  The Reindexer plugin periodically rebuilds indexes on the Oban jobs table
  to prevent index bloat and maintain query performance over time.

  Without periodic reindexing, indexes can become bloated, especially in
  high-throughput systems with frequent job insertions and completions.

  ## How to fix

  Add the Reindexer plugin to your Oban configuration:

      config :my_app, Oban,
        plugins: [
          Oban.Plugins.Pruner,
          Oban.Plugins.Reindexer
        ],
        queues: [default: 10]

  See [Oban Reindexer plugin](https://hexdocs.pm/oban/Oban.Plugins.Reindexer.html).

  ## Configuration

  In `.oban_doctor.exs`:

      checks: [
        no_reindexer: [
          # Disable the check entirely
          enabled: false,

          # Or exclude specific Oban instances from this check
          excluded_instances: [MyApp.SecondaryOban]
        ]
      ]
  """

  use ObanDoctor.Check, category: :config

  @impl true
  def id, do: :no_reindexer

  @impl true
  def description do
    "Detects Oban instances without the Reindexer plugin configured"
  end

  @impl true
  def default_severity, do: :warning

  @impl true
  def run(context) do
    oban_configs = Map.get(context, :oban_configs, [])

    # Group configs by repo - Reindexer only needs to be configured once per repo
    # Configs with nil repo are treated individually (can't determine if they share a repo)
    {with_repo, without_repo} = Enum.split_with(oban_configs, &(&1.repo != nil))

    repos_with_reindexer =
      with_repo
      |> Enum.filter(&has_reindexer?/1)
      |> Enum.map(& &1.repo)
      |> MapSet.new()

    # For configs with a repo, only flag if no instance for that repo has Reindexer
    repo_issues =
      with_repo
      |> Enum.filter(fn config ->
        config.repo not in repos_with_reindexer
      end)
      |> Enum.uniq_by(& &1.repo)
      |> Enum.map(&build_issue/1)

    # For configs without a repo, check individually (legacy behavior)
    no_repo_issues =
      without_repo
      |> Enum.filter(&missing_reindexer?/1)
      |> Enum.map(&build_issue/1)

    repo_issues ++ no_repo_issues
  end

  defp has_reindexer?(%{plugins: plugins}) do
    Oban.Plugins.Reindexer in plugins
  end

  defp missing_reindexer?(%{plugins: plugins}) do
    Oban.Plugins.Reindexer not in plugins
  end

  defp build_issue(config) do
    instance_name = format_instance_name(config.name)

    Issue.new(
      check: __MODULE__,
      severity: default_severity(),
      message:
        "Oban instance #{instance_name} has no Reindexer plugin (indexes may become bloated)",
      file: config.file,
      line: config.line,
      meta: %{
        instance: config.name,
        app: config.app
      }
    )
  end

  defp format_instance_name(Oban), do: "Oban"
  defp format_instance_name(name), do: inspect(name)
end
