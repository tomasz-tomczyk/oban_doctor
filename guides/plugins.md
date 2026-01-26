# Runtime Plugins

ObanDoctor provides runtime plugins for monitoring Oban queue health and capacity. Each plugin exposes a `metrics/2` function for querying data on-demand.

## Available Plugins

| Plugin | Description |
|--------|-------------|
| [QueueMetrics](ObanDoctor.Plugins.QueueMetrics.html) | Live queue metrics including job counts and utilization |

## Usage

Query metrics using your Oban instance configuration:

```elixir
ObanDoctor.Plugins.QueueMetrics.metrics(MyApp.Repo, oban: Oban)
```

This automatically extracts the prefix, queues, and limits from your Oban config.

## Multiple Oban Instances

If you have multiple Oban instances, query each separately:

```elixir
# Main instance
ObanDoctor.Plugins.QueueMetrics.metrics(MyApp.Repo, oban: Oban)

# Secondary instance
ObanDoctor.Plugins.QueueMetrics.metrics(MyApp.Repo, oban: MyApp.SecondaryOban)
```

See each plugin's module documentation for detailed options and examples.
