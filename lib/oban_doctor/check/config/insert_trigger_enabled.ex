defmodule ObanDoctor.Check.Config.InsertTriggerEnabled do
  @moduledoc """
  Checks for Oban instances that have `insert_trigger` enabled (default behavior).

  The `insert_trigger` option causes Oban to notify queues via PostgreSQL NOTIFY
  whenever a job is inserted. While this enables faster job pickup, it adds
  overhead for high-volume job insertion.

  If you're inserting many jobs and performance is a concern, consider setting
  `insert_trigger: false` explicitly.

  See [Oban insert_trigger option](https://hexdocs.pm/oban/Oban.html#module-insert-trigger).
  """

  use ObanDoctor.Check, category: :config

  @impl true
  def id, do: :insert_trigger_enabled

  @impl true
  def description do
    "Detects Oban instances without insert_trigger explicitly disabled"
  end

  @impl true
  def default_severity, do: :warning

  @impl true
  def run(context) do
    oban_configs = Map.get(context, :oban_configs, [])

    oban_configs
    |> Enum.filter(&insert_trigger_not_disabled?/1)
    |> Enum.map(&build_issue/1)
  end

  defp insert_trigger_not_disabled?(%{insert_trigger: false}), do: false
  defp insert_trigger_not_disabled?(_), do: true

  defp build_issue(config) do
    instance_name = format_instance_name(config.name)

    Issue.new(
      check: __MODULE__,
      severity: default_severity(),
      message:
        "Oban instance #{instance_name} does not have insert_trigger: false set (performance overhead)",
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
