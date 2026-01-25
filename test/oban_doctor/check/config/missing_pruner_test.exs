defmodule ObanDoctor.Check.Config.MissingPrunerTest do
  use ExUnit.Case, async: true

  alias ObanDoctor.Check.Config.MissingPruner

  describe "run/1" do
    test "returns warning when no pruner plugin is configured" do
      oban_configs = [
        %{
          name: Oban,
          app: :my_app,
          queues: [:default],
          plugins: [Oban.Plugins.Reindexer],
          insert_trigger: false,
          file: "config/config.exs",
          line: 10
        }
      ]

      context = %{oban_configs: oban_configs}

      issues = MissingPruner.run(context)

      assert length(issues) == 1
      [issue] = issues
      assert issue.severity == :warning
      assert issue.check == MissingPruner
      assert issue.message =~ "no pruner plugin"
      assert issue.meta.instance == Oban
      assert issue.meta.app == :my_app
    end

    test "returns no issues when Oban.Plugins.Pruner is configured" do
      oban_configs = [
        %{
          name: Oban,
          app: :my_app,
          queues: [:default],
          plugins: [Oban.Plugins.Pruner],
          insert_trigger: false,
          file: "config/config.exs",
          line: 10
        }
      ]

      context = %{oban_configs: oban_configs}

      issues = MissingPruner.run(context)

      assert issues == []
    end

    test "returns no issues when Oban.Pro.Plugins.DynamicPruner is configured" do
      oban_configs = [
        %{
          name: Oban,
          app: :my_app,
          queues: [:default],
          plugins: [Oban.Pro.Plugins.DynamicPruner],
          insert_trigger: false,
          file: "config/config.exs",
          line: 10
        }
      ]

      context = %{oban_configs: oban_configs}

      issues = MissingPruner.run(context)

      assert issues == []
    end

    test "returns warning when plugins list is empty" do
      oban_configs = [
        %{
          name: Oban,
          app: :my_app,
          queues: [:default],
          plugins: [],
          insert_trigger: false,
          file: "config/config.exs",
          line: 10
        }
      ]

      context = %{oban_configs: oban_configs}

      issues = MissingPruner.run(context)

      assert length(issues) == 1
    end

    test "detects multiple instances missing pruner" do
      oban_configs = [
        %{
          name: Oban,
          app: :my_app,
          queues: [:default],
          plugins: [Oban.Plugins.Pruner],
          insert_trigger: false,
          file: "config/config.exs",
          line: 10
        },
        %{
          name: Reporting.Oban,
          app: :reporting,
          queues: [:sync],
          plugins: [],
          insert_trigger: false,
          file: "config/config.exs",
          line: 20
        },
        %{
          name: Mailer.Oban,
          app: :mailer,
          queues: [:protocol],
          plugins: [Oban.Plugins.Reindexer],
          insert_trigger: false,
          file: "config/config.exs",
          line: 30
        }
      ]

      context = %{oban_configs: oban_configs}

      issues = MissingPruner.run(context)

      assert length(issues) == 2
      instances = Enum.map(issues, & &1.meta.instance)
      assert Reporting.Oban in instances
      assert Mailer.Oban in instances
      refute Oban in instances
    end

    test "formats named instance correctly in message" do
      oban_configs = [
        %{
          name: Reporting.Oban,
          app: :reporting,
          queues: [:sync],
          plugins: [],
          insert_trigger: false,
          file: "config/config.exs",
          line: 10
        }
      ]

      context = %{oban_configs: oban_configs}

      issues = MissingPruner.run(context)

      assert length(issues) == 1
      [issue] = issues
      assert issue.message =~ "Reporting.Oban"
    end
  end

  describe "id/0" do
    test "returns :missing_pruner" do
      assert MissingPruner.id() == :missing_pruner
    end
  end

  describe "default_severity/0" do
    test "returns :warning" do
      assert MissingPruner.default_severity() == :warning
    end
  end

  describe "category/0" do
    test "returns :config" do
      assert MissingPruner.category() == :config
    end
  end
end
