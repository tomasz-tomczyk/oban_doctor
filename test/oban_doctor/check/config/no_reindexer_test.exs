defmodule ObanDoctor.Check.Config.NoReindexerTest do
  use ExUnit.Case, async: true

  alias ObanDoctor.Check.Config.NoReindexer

  describe "run/1" do
    test "returns warning when no Reindexer plugin is configured" do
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

      issues = NoReindexer.run(context)

      assert length(issues) == 1
      [issue] = issues
      assert issue.severity == :warning
      assert issue.check == NoReindexer
      assert issue.message =~ "no Reindexer plugin"
      assert issue.meta.instance == Oban
      assert issue.meta.app == :my_app
    end

    test "returns no issues when Oban.Plugins.Reindexer is configured" do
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

      issues = NoReindexer.run(context)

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

      issues = NoReindexer.run(context)

      assert length(issues) == 1
    end

    test "detects multiple instances missing reindexer" do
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
          plugins: [Oban.Plugins.Pruner, Oban.Plugins.Reindexer],
          insert_trigger: false,
          file: "config/config.exs",
          line: 20
        },
        %{
          name: Mailer.Oban,
          app: :mailer,
          queues: [:protocol],
          plugins: [],
          insert_trigger: false,
          file: "config/config.exs",
          line: 30
        }
      ]

      context = %{oban_configs: oban_configs}

      issues = NoReindexer.run(context)

      assert length(issues) == 2
      instances = Enum.map(issues, & &1.meta.instance)
      assert Oban in instances
      assert Mailer.Oban in instances
      refute Reporting.Oban in instances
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

      issues = NoReindexer.run(context)

      assert length(issues) == 1
      [issue] = issues
      assert issue.message =~ "Reporting.Oban"
    end
  end

  describe "id/0" do
    test "returns :no_reindexer" do
      assert NoReindexer.id() == :no_reindexer
    end
  end

  describe "default_severity/0" do
    test "returns :warning" do
      assert NoReindexer.default_severity() == :warning
    end
  end

  describe "category/0" do
    test "returns :config" do
      assert NoReindexer.category() == :config
    end
  end
end
