defmodule ObanDoctor.ObanDiscoveryTest do
  use ExUnit.Case, async: true

  alias ObanDoctor.ObanDiscovery

  describe "discover_oban_configs/1" do
    test "discovers Oban config from config file" do
      # Create a temporary config file
      tmp_dir = create_temp_project()

      config_content = """
      import Config

      config :my_app, Oban,
        queues: [default: 10, emails: 5],
        plugins: [Oban.Plugins.Pruner, Oban.Plugins.Reindexer],
        insert_trigger: false
      """

      write_config(tmp_dir, "config/config.exs", config_content)

      configs = ObanDiscovery.discover_oban_configs(tmp_dir)

      assert length(configs) == 1
      [config] = configs

      assert config.name == Oban
      assert config.app == :my_app
      assert :default in config.queues
      assert :emails in config.queues
      assert Oban.Plugins.Pruner in config.plugins
      assert Oban.Plugins.Reindexer in config.plugins
      assert config.insert_trigger == false
      assert config.file == Path.join(tmp_dir, "config/config.exs")
    end

    test "discovers named Oban instance" do
      tmp_dir = create_temp_project()

      config_content = """
      import Config

      config :reporting, Oban,
        name: Reporting.Oban,
        queues: [sync: 5],
        plugins: []
      """

      write_config(tmp_dir, "config/config.exs", config_content)

      configs = ObanDiscovery.discover_oban_configs(tmp_dir)

      assert length(configs) == 1
      [config] = configs

      assert config.name == Reporting.Oban
      assert config.app == :reporting
    end

    test "discovers multiple Oban instances" do
      tmp_dir = create_temp_project()

      config_content = """
      import Config

      config :my_app, Oban,
        queues: [default: 10],
        plugins: [Oban.Plugins.Pruner],
        insert_trigger: false

      config :reporting, Oban,
        name: Reporting.Oban,
        queues: [sync: 5],
        plugins: []
      """

      write_config(tmp_dir, "config/config.exs", config_content)

      configs = ObanDiscovery.discover_oban_configs(tmp_dir)

      assert length(configs) == 2
      names = Enum.map(configs, & &1.name)
      assert Oban in names
      assert Reporting.Oban in names
    end

    test "extracts plugins with options" do
      tmp_dir = create_temp_project()

      config_content = """
      import Config

      config :my_app, Oban,
        queues: [default: 10],
        plugins: [
          {Oban.Plugins.Pruner, max_age: 60},
          {Oban.Plugins.Reindexer, schedule: "@weekly"}
        ]
      """

      write_config(tmp_dir, "config/config.exs", config_content)

      configs = ObanDiscovery.discover_oban_configs(tmp_dir)

      assert length(configs) == 1
      [config] = configs

      assert Oban.Plugins.Pruner in config.plugins
      assert Oban.Plugins.Reindexer in config.plugins
    end

    test "returns nil for insert_trigger when not set" do
      tmp_dir = create_temp_project()

      config_content = """
      import Config

      config :my_app, Oban,
        queues: [default: 10],
        plugins: []
      """

      write_config(tmp_dir, "config/config.exs", config_content)

      configs = ObanDiscovery.discover_oban_configs(tmp_dir)

      assert length(configs) == 1
      [config] = configs

      assert config.insert_trigger == nil
    end

    test "returns empty list when no config files exist" do
      tmp_dir = create_temp_project()
      configs = ObanDiscovery.discover_oban_configs(tmp_dir)
      assert configs == []
    end

    test "merges configs for same instance across files" do
      tmp_dir = create_temp_project()

      # Base config with insert_trigger: false and plugins
      config_content = """
      import Config

      config :my_app, Oban,
        queues: [default: 10],
        plugins: [Oban.Plugins.Pruner, Oban.Plugins.Reindexer],
        insert_trigger: false
      """

      # Runtime config adds more queues but doesn't set insert_trigger
      runtime_content = """
      import Config

      config :my_app, Oban,
        queues: [default: 10, emails: 5]
      """

      write_config(tmp_dir, "config/config.exs", config_content)
      write_config(tmp_dir, "config/runtime.exs", runtime_content)

      configs = ObanDiscovery.discover_oban_configs(tmp_dir)

      # Should be merged into a single instance
      assert length(configs) == 1
      [config] = configs

      assert config.name == Oban
      assert config.app == :my_app
      # insert_trigger from config.exs should be preserved
      assert config.insert_trigger == false
      # plugins from config.exs should be preserved (runtime.exs didn't override)
      assert Oban.Plugins.Pruner in config.plugins
      assert Oban.Plugins.Reindexer in config.plugins
      # queues from runtime.exs (later file wins)
      assert :default in config.queues
      assert :emails in config.queues
      # file/line should point to first definition
      assert config.file == Path.join(tmp_dir, "config/config.exs")
    end

    test "later insert_trigger value overrides earlier" do
      tmp_dir = create_temp_project()

      config_content = """
      import Config

      config :my_app, Oban,
        queues: [default: 10],
        plugins: [],
        insert_trigger: true
      """

      runtime_content = """
      import Config

      config :my_app, Oban,
        insert_trigger: false
      """

      write_config(tmp_dir, "config/config.exs", config_content)
      write_config(tmp_dir, "config/runtime.exs", runtime_content)

      configs = ObanDiscovery.discover_oban_configs(tmp_dir)

      assert length(configs) == 1
      [config] = configs

      # Later explicit value wins
      assert config.insert_trigger == false
    end

    test "keeps different instances separate when merging" do
      tmp_dir = create_temp_project()

      config_content = """
      import Config

      config :my_app, Oban,
        queues: [default: 10],
        plugins: [Oban.Plugins.Pruner],
        insert_trigger: false

      config :reporting, Oban,
        name: Reporting.Oban,
        queues: [sync: 5],
        plugins: []
      """

      runtime_content = """
      import Config

      config :my_app, Oban,
        queues: [default: 10, emails: 5]
      """

      write_config(tmp_dir, "config/config.exs", config_content)
      write_config(tmp_dir, "config/runtime.exs", runtime_content)

      configs = ObanDiscovery.discover_oban_configs(tmp_dir)

      # Should have 2 instances (my_app/Oban and reporting/Reporting.Oban)
      assert length(configs) == 2

      main_config = Enum.find(configs, &(&1.app == :my_app))
      reporting_config = Enum.find(configs, &(&1.app == :reporting))

      # my_app/Oban should have merged config
      assert main_config.insert_trigger == false
      assert :emails in main_config.queues

      # reporting/Reporting.Oban should be unchanged
      assert reporting_config.name == Reporting.Oban
      assert reporting_config.queues == [:sync]
    end
  end

  describe "discover_queues/1" do
    test "returns MapSet of all queues from all instances" do
      tmp_dir = create_temp_project()

      config_content = """
      import Config

      config :my_app, Oban,
        queues: [default: 10, emails: 5],
        plugins: []

      config :reporting, Oban,
        name: Reporting.Oban,
        queues: [sync: 5, imports: 2],
        plugins: []
      """

      write_config(tmp_dir, "config/config.exs", config_content)

      queues = ObanDiscovery.discover_queues(tmp_dir)

      assert MapSet.member?(queues, :default)
      assert MapSet.member?(queues, :emails)
      assert MapSet.member?(queues, :sync)
      assert MapSet.member?(queues, :imports)
    end
  end

  describe "has_oban_pro?/1" do
    test "returns true when oban_pro is in deps" do
      tmp_dir = create_temp_project()

      mix_content = """
      defmodule MyApp.MixProject do
        use Mix.Project

        defp deps do
          [
            {:oban, "~> 2.0"},
            {:oban_pro, "~> 1.0", repo: "oban"}
          ]
        end
      end
      """

      File.write!(Path.join(tmp_dir, "mix.exs"), mix_content)

      assert ObanDiscovery.has_oban_pro?(tmp_dir) == true
    end

    test "returns false when oban_pro is not in deps" do
      tmp_dir = create_temp_project()

      mix_content = """
      defmodule MyApp.MixProject do
        use Mix.Project

        defp deps do
          [
            {:oban, "~> 2.0"}
          ]
        end
      end
      """

      File.write!(Path.join(tmp_dir, "mix.exs"), mix_content)

      assert ObanDiscovery.has_oban_pro?(tmp_dir) == false
    end

    test "returns false when mix.exs does not exist" do
      tmp_dir = create_temp_project()
      assert ObanDiscovery.has_oban_pro?(tmp_dir) == false
    end
  end

  # Helper functions

  defp create_temp_project do
    tmp_dir = Path.join(System.tmp_dir!(), "oban_doctor_test_#{:rand.uniform(100_000)}")
    File.mkdir_p!(tmp_dir)
    on_exit(fn -> File.rm_rf!(tmp_dir) end)
    tmp_dir
  end

  defp write_config(root, relative_path, content) do
    full_path = Path.join(root, relative_path)
    File.mkdir_p!(Path.dirname(full_path))
    File.write!(full_path, content)
  end
end
