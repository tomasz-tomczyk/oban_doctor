defmodule ObanDoctor.Check.Config.MissingPruner do
  @moduledoc """
  Checks for Oban instances without a pruner plugin configured.

  Without a pruner, completed and discarded jobs accumulate in the database
  indefinitely, leading to storage growth and performance degradation over time.

  Accepts either:
  - `Oban.Plugins.Pruner` (standard Oban)
  - `Oban.Pro.Plugins.DynamicPruner` (Oban Pro)

  See [Oban Pruner plugin](https://hexdocs.pm/oban/Oban.Plugins.Pruner.html).
  """

  use ObanDoctor.Check, category: :config

  @pruner_plugins [
    Oban.Plugins.Pruner,
    Oban.Pro.Plugins.DynamicPruner
  ]

  @impl true
  def id, do: :missing_pruner

  @impl true
  def description do
    "Detects Oban instances without a pruner plugin configured"
  end

  @impl true
  def default_severity, do: :warning

  @impl true
  def run(context) do
    oban_configs = Map.get(context, :oban_configs, [])

    oban_configs
    |> Enum.filter(&missing_pruner?/1)
    |> Enum.map(&build_issue/1)
  end

  defp missing_pruner?(%{plugins: plugins}) do
    not Enum.any?(plugins, fn plugin -> plugin in @pruner_plugins end)
  end

  defp build_issue(config) do
    instance_name = format_instance_name(config.name)

    Issue.new(
      check: __MODULE__,
      severity: default_severity(),
      message:
        "Oban instance #{instance_name} has no pruner plugin (jobs will accumulate indefinitely)",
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
