ExUnit.start()

# Start the test repo for plugin tests
{:ok, _} = ObanDoctor.Test.Repo.start_link()

# Run Oban migrations
Ecto.Migrator.up(ObanDoctor.Test.Repo, 0, Oban.Migration)

# Set sandbox mode for async tests
Ecto.Adapters.SQL.Sandbox.mode(ObanDoctor.Test.Repo, :manual)
