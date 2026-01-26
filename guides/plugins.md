# Runtime Plugins

ObanDoctor provides runtime plugins for monitoring Oban queue health and capacity.

## Available Plugins

| Plugin | Description |
|--------|-------------|
| [QueueMetrics](ObanDoctor.Plugins.QueueMetrics.html) | Live queue metrics including job counts and utilization |

## Configuration

Add plugins to your Oban configuration:

```elixir
config :my_app, Oban,
  repo: MyApp.Repo,
  queues: [default: 10, mailers: 5],
  plugins: [
    {ObanDoctor.Plugins.QueueMetrics, interval: :timer.minutes(5)}
  ]
```

Plugins automatically use your Oban instance's configuration (repo, prefix, queues, limits). Only the leader node emits telemetry, ensuring metrics are recorded once across your cluster.

## Multiple Oban Instances

Each Oban instance runs its own plugin:

```elixir
config :my_app, Oban,
  plugins: [{ObanDoctor.Plugins.QueueMetrics, interval: :timer.minutes(5)}]

config :my_app, MyApp.SecondaryOban,
  plugins: [{ObanDoctor.Plugins.QueueMetrics, interval: :timer.minutes(5)}]
```

## On-Demand Queries

Query metrics directly without configuring the plugin:

```elixir
ObanDoctor.Plugins.QueueMetrics.metrics(MyApp.Repo, oban: Oban)

# Or for a secondary instance
ObanDoctor.Plugins.QueueMetrics.metrics(MyApp.Repo, oban: MyApp.SecondaryOban)
```

This is useful for debugging, dashboards, or one-off capacity checks.

## Telemetry Events

All plugins emit telemetry events that can be consumed by APM tools like NewRelic, Datadog, or custom handlers.

### QueueMetrics

Emits `[:oban_doctor, :queue, :metrics]` on each scheduled poll:

| Key | Type | Description |
|-----|------|-------------|
| `measurements.queue_count` | integer | Number of queues reported |
| `metadata.oban_name` | atom | Oban instance name |
| `metadata.metrics.queues` | list | Per-queue statistics |
| `metadata.metrics.total` | map | Aggregated totals |

Per-queue statistics include: `queue`, `available`, `scheduled`, `executing`, `retryable`, `completed`, `discarded`, `cancelled`, `limit`, `utilization_pct`.

## NewRelic Integration

NewRelic's Elixir agent automatically captures telemetry events. To query ObanDoctor metrics in NewRelic:

### NRQL Queries

```sql
-- Queue utilization over time
SELECT average(queue_metrics.utilization_pct)
FROM ObanDoctorQueueMetrics
FACET queue
TIMESERIES

-- Available jobs by queue
SELECT sum(queue_metrics.available)
FROM ObanDoctorQueueMetrics
FACET queue
TIMESERIES

-- Queues with high utilization (>80%)
SELECT * FROM ObanDoctorQueueMetrics
WHERE queue_metrics.utilization_pct > 80

-- Total executing jobs across all queues
SELECT sum(total.executing)
FROM ObanDoctorQueueMetrics
TIMESERIES
```

### Custom Telemetry Handler

If your APM doesn't auto-capture telemetry, attach a custom handler:

```elixir
# In your application startup
:telemetry.attach(
  "oban-doctor-metrics",
  [:oban_doctor, :queue, :metrics],
  &MyApp.Telemetry.handle_queue_metrics/4,
  nil
)

# Handler module
defmodule MyApp.Telemetry do
  def handle_queue_metrics(_event, measurements, metadata, _config) do
    # Send to your monitoring system
    for queue_stats <- metadata.metrics.queues do
      MyApp.Metrics.gauge("oban.queue.available", queue_stats.available,
        tags: [queue: queue_stats.queue]
      )
      MyApp.Metrics.gauge("oban.queue.executing", queue_stats.executing,
        tags: [queue: queue_stats.queue]
      )
      if queue_stats[:utilization_pct] do
        MyApp.Metrics.gauge("oban.queue.utilization", queue_stats.utilization_pct,
          tags: [queue: queue_stats.queue]
        )
      end
    end
  end
end
```

See each plugin's module documentation for detailed options.
