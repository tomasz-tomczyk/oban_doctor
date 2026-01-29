if Code.ensure_loaded?(Phoenix.LiveDashboard.PageBuilder) do
  defmodule ObanDoctor.LiveDashboard do
    @moduledoc """
    A Phoenix LiveDashboard page for monitoring Oban health.

    ## Installation

    Add `phoenix_live_dashboard` to your dependencies if not already present:

        {:phoenix_live_dashboard, "~> 0.8"}

    Then add the page to your dashboard configuration in your router:

        live_dashboard "/dashboard",
          additional_pages: [
            oban_health: {ObanDoctor.LiveDashboard, oban: Oban}
          ]

    ## Configuration Options

    * `:oban` - The Oban instance name (required). Used to fetch configuration
      including repo, prefix, and queue limits.

    * `:title` - Custom title for the menu link (default: "Oban Health")

    ## Multiple Oban Instances

    For applications with multiple Oban instances, add multiple pages:

        live_dashboard "/dashboard",
          additional_pages: [
            oban_health: {ObanDoctor.LiveDashboard, oban: Oban, title: "Main Oban"},
            datasync_health: {ObanDoctor.LiveDashboard, oban: DataSync.Oban, title: "DataSync"}
          ]

    ## Displayed Metrics

    The dashboard shows health metrics from three sources:

    ### Table Health
    * Table size in MB
    * Dead tuple ratio (bloat indicator)
    * Time since last vacuum
    * Job counts by state

    ### Index Health
    * Number of indexes
    * Orphaned indexes from failed REINDEX operations
    * Unused indexes

    ### Queue Metrics
    * Jobs by state per queue (available, executing, scheduled, etc.)
    * Queue utilization percentage (executing / limit)
    * Configured queue limits

    ### Alerts
    * Active alerts from all health checks are displayed prominently
    """

    use Phoenix.LiveDashboard.PageBuilder

    alias ObanDoctor.Plugins.{TableHealth, IndexHealth, QueueMetrics}

    @impl true
    def init(opts) do
      oban_name = Keyword.fetch!(opts, :oban)
      title = Keyword.get(opts, :title, "Oban Health")

      {:ok, %{oban_name: oban_name, title: title}}
    end

    @impl true
    def mount(_params, session, socket) do
      # Session contains the return value from init/1
      {:ok, Phoenix.Component.assign(socket, session)}
    end

    @impl true
    def menu_link(%{oban_name: oban_name, title: title}, _capabilities) do
      try do
        case Oban.config(oban_name) do
          %{repo: _repo} -> {:ok, title}
          _ -> {:disabled, title, "Oban instance not configured"}
        end
      rescue
        RuntimeError -> {:disabled, title, "Oban instance not running"}
      end
    end

    @impl true
    def render(assigns) do
      case fetch_metrics(assigns.oban_name) do
        {:ok, metrics} ->
          assigns = Map.put(assigns, :metrics, metrics)
          health_dashboard(assigns)

        {:error, reason} ->
          assigns = Map.put(assigns, :reason, reason)
          error_message(assigns)
      end
    end

    defp fetch_metrics(oban_name) do
      case Oban.config(oban_name) do
        %{repo: repo} = _conf ->
          opts = [oban: oban_name]

          metrics = %{
            table: TableHealth.metrics(repo, opts),
            index: IndexHealth.metrics(repo, opts),
            queue: QueueMetrics.metrics(repo, opts)
          }

          {:ok, metrics}

        _ ->
          {:error, "Oban instance #{inspect(oban_name)} is not running"}
      end
    rescue
      RuntimeError -> {:error, "Oban instance #{inspect(oban_name)} is not running"}
    end

    defp health_dashboard(assigns) do
      ~H"""
      <div class="row">
        <!-- Summary Cards -->
        <div class="col-sm-4">
          <.health_card title="Table Health" subtitle="oban_jobs">
            <p class="card-text"><strong><%= @metrics.table.table_size_mb %> MB</strong></p>
            <p class="card-text text-muted">
              <%= format_tuple_ratio(@metrics.table) %>
            </p>
          </.health_card>
        </div>
        <div class="col-sm-4">
          <.health_card title="Index Health" subtitle={"#{length(@metrics.index.indexes)} indexes"}>
            <p class="card-text"><strong><%= format_index_status(@metrics.index) %></strong></p>
            <p class="card-text text-muted">
              Ratio: <%= Float.round(@metrics.index.index_to_table_ratio * 100, 0) %>%
            </p>
          </.health_card>
        </div>
        <div class="col-sm-4">
          <.health_card title="Queue Health" subtitle={"#{length(@metrics.queue.queues)} queues"}>
            <p class="card-text"><strong><%= format_queue_status(@metrics.queue) %></strong></p>
            <p class="card-text text-muted">
              <%= @metrics.queue.total.available %> available, <%= @metrics.queue.total.executing %> executing
            </p>
          </.health_card>
        </div>
      </div>

      <!-- Alerts -->
      <.alerts_section metrics={@metrics} />

      <!-- Queue Details -->
      <.queue_table queues={@metrics.queue.queues} />

      <!-- Table Details -->
      <.table_details metrics={@metrics.table} />

      <!-- Index Details -->
      <.index_details metrics={@metrics.index} />
      """
    end

    defp health_card(assigns) do
      ~H"""
      <div class="card mb-3">
        <div class="card-body">
          <h5 class="card-title"><%= @title %></h5>
          <h6 class="card-subtitle mb-2 text-muted"><%= @subtitle %></h6>
          <%= render_slot(@inner_block) %>
        </div>
      </div>
      """
    end

    defp alerts_section(assigns) do
      all_alerts = collect_alerts(assigns.metrics)
      assigns = Map.put(assigns, :alerts, all_alerts)

      ~H"""
      <div class="card mb-3">
        <div class="card-header">
          <h5 class="mb-0">
            Alerts
            <%= if @alerts != [] do %>
              <span class="badge bg-warning"><%= length(@alerts) %></span>
            <% end %>
          </h5>
        </div>
        <div class="card-body">
          <%= if @alerts == [] do %>
            <p class="text-success mb-0">No active alerts</p>
          <% else %>
            <ul class="list-unstyled mb-0">
              <%= for {source, type, message} <- @alerts do %>
                <li class="text-warning">
                  <strong><%= source %>/<%= type %>:</strong> <%= message %>
                </li>
              <% end %>
            </ul>
          <% end %>
        </div>
      </div>
      """
    end

    defp queue_table(assigns) do
      ~H"""
      <div class="card mb-3">
        <div class="card-header">
          <h5 class="mb-0">Queue Details</h5>
        </div>
        <div class="card-body p-0">
          <table class="table table-hover mb-0">
            <thead>
              <tr>
                <th>Queue</th>
                <th class="text-end">Available</th>
                <th class="text-end">Executing</th>
                <th class="text-end">Scheduled</th>
                <th class="text-end">Retryable</th>
                <th class="text-end">Limit</th>
                <th class="text-end">Utilization</th>
              </tr>
            </thead>
            <tbody>
              <%= for q <- Enum.sort_by(@queues, & &1.queue) do %>
                <tr>
                  <td><code><%= q.queue %></code></td>
                  <td class="text-end"><%= q.available %></td>
                  <td class="text-end"><%= q.executing %></td>
                  <td class="text-end"><%= q.scheduled %></td>
                  <td class="text-end"><%= q.retryable %></td>
                  <td class="text-end"><%= Map.get(q, :limit, "-") %></td>
                  <td class="text-end"><%= format_utilization(q) %></td>
                </tr>
              <% end %>
            </tbody>
          </table>
        </div>
      </div>
      """
    end

    defp table_details(assigns) do
      ~H"""
      <div class="card mb-3">
        <div class="card-header">
          <h5 class="mb-0">oban_jobs Table Details</h5>
        </div>
        <div class="card-body">
          <dl class="row mb-0">
            <dt class="col-sm-4">Table Size</dt>
            <dd class="col-sm-8"><%= @metrics.table_size_mb %> MB</dd>

            <dt class="col-sm-4">Index Size</dt>
            <dd class="col-sm-8"><%= div(@metrics.index_size_bytes, 1_048_576) %> MB</dd>

            <dt class="col-sm-4">Live Tuples</dt>
            <dd class="col-sm-8"><%= format_number(@metrics.live_tuples) %></dd>

            <dt class="col-sm-4">Dead Tuples</dt>
            <dd class="col-sm-8"><%= format_number(@metrics.dead_tuples) %></dd>

            <dt class="col-sm-4">Dead Tuple Ratio</dt>
            <dd class="col-sm-8"><%= Float.round(@metrics.dead_tuple_ratio * 100, 1) %>%</dd>

            <dt class="col-sm-4">Hours Since Vacuum</dt>
            <dd class="col-sm-8"><%= format_hours(@metrics.hours_since_vacuum) %></dd>

            <dt class="col-sm-4">Hours Since Autovacuum</dt>
            <dd class="col-sm-8"><%= format_hours(@metrics.hours_since_autovacuum) %></dd>

            <dt class="col-sm-4">Total Jobs</dt>
            <dd class="col-sm-8"><%= format_number(@metrics.total_jobs) %></dd>
          </dl>
        </div>
      </div>
      """
    end

    defp index_details(assigns) do
      ~H"""
      <div class="card mb-3">
        <div class="card-header">
          <h5 class="mb-0">oban_jobs Index Details</h5>
        </div>
        <div class="card-body p-0">
          <table class="table table-hover mb-0">
            <thead>
              <tr>
                <th>Index Name</th>
                <th class="text-end">Size</th>
                <th class="text-end">Scans</th>
                <th>Status</th>
              </tr>
            </thead>
            <tbody>
              <%= for idx <- @metrics.indexes do %>
                <tr>
                  <td><code><%= idx.index_name %></code></td>
                  <td class="text-end"><%= Float.round(idx.index_size_bytes / 1_048_576, 1) %> MB</td>
                  <td class="text-end"><%= format_number(idx.index_scans) %></td>
                  <td><%= index_status(idx) %></td>
                </tr>
              <% end %>
            </tbody>
          </table>
        </div>
      </div>
      """
    end

    defp error_message(assigns) do
      ~H"""
      <div class="alert alert-danger" role="alert">
        <strong>Error:</strong> <%= @reason %>
      </div>
      """
    end

    defp collect_alerts(metrics) do
      table_alerts = Enum.map(metrics.table.alerts, fn {type, msg} -> {:table, type, msg} end)
      index_alerts = Enum.map(metrics.index.alerts, fn {type, msg} -> {:index, type, msg} end)
      table_alerts ++ index_alerts
    end

    defp format_index_status(%{indexes: indexes}) do
      orphaned = Enum.count(indexes, & &1.is_orphaned_reindex)
      unused = Enum.count(indexes, & &1.is_unused)

      cond do
        orphaned > 0 -> "#{orphaned} orphaned"
        unused > 0 -> "#{unused} unused"
        true -> "Healthy"
      end
    end

    defp format_queue_status(%{queues: queues}) do
      with_util = Enum.filter(queues, &Map.has_key?(&1, :utilization_pct))

      if Enum.empty?(with_util) do
        "#{length(queues)} queues"
      else
        avg_util =
          with_util
          |> Enum.map(& &1.utilization_pct)
          |> Enum.sum()
          |> Kernel./(length(with_util))
          |> Float.round(0)
          |> trunc()

        "#{avg_util}% avg util"
      end
    end

    defp format_tuple_ratio(%{dead_tuple_ratio: ratio}) do
      "#{Float.round(ratio * 100, 1)}% dead tuples"
    end

    defp format_utilization(%{utilization_pct: pct}), do: "#{pct}%"
    defp format_utilization(_), do: "-"

    defp index_status(%{is_orphaned_reindex: true}), do: "⚠️ Orphaned"
    defp index_status(%{is_unused: true}), do: "⚠️ Unused"
    defp index_status(_), do: "OK"

    defp format_number(n) when is_integer(n) do
      n
      |> Integer.to_string()
      |> String.graphemes()
      |> Enum.reverse()
      |> Enum.chunk_every(3)
      |> Enum.join(",")
      |> String.reverse()
    end

    defp format_number(_), do: "-"

    defp format_hours(nil), do: "Never"
    defp format_hours(hours) when hours < 1, do: "< 1 hour"
    defp format_hours(hours), do: "#{Float.round(hours, 1)} hours"
  end
end
