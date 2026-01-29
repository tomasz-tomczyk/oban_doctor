defmodule ObanDoctor.LiveDashboardTest do
  use ExUnit.Case, async: true

  # Only run tests if phoenix_live_dashboard is available
  if Code.ensure_loaded?(Phoenix.LiveDashboard.PageBuilder) do
    alias ObanDoctor.LiveDashboard

    describe "init/1" do
      test "returns session with oban_name and default title" do
        {:ok, session} = LiveDashboard.init(oban: Oban)

        assert session.oban_name == Oban
        assert session.title == "Oban Health"
      end

      test "returns session with custom title" do
        {:ok, session} = LiveDashboard.init(oban: MyApp.CustomOban, title: "Custom Title")

        assert session.oban_name == MyApp.CustomOban
        assert session.title == "Custom Title"
      end

      test "raises when oban option is missing" do
        assert_raise KeyError, fn ->
          LiveDashboard.init([])
        end
      end
    end

    describe "mount/3" do
      test "assigns session values to socket" do
        session = %{oban_name: Oban, title: "Oban Health"}
        socket = %Phoenix.LiveView.Socket{assigns: %{__changed__: %{}}}

        {:ok, updated_socket} = LiveDashboard.mount(%{}, session, socket)

        assert updated_socket.assigns.oban_name == Oban
        assert updated_socket.assigns.title == "Oban Health"
      end

      test "assigns custom title to socket" do
        session = %{oban_name: MyApp.Oban, title: "My Custom Title"}
        socket = %Phoenix.LiveView.Socket{assigns: %{__changed__: %{}}}

        {:ok, updated_socket} = LiveDashboard.mount(%{}, session, socket)

        assert updated_socket.assigns.oban_name == MyApp.Oban
        assert updated_socket.assigns.title == "My Custom Title"
      end
    end

    describe "menu_link/2" do
      test "returns disabled when Oban is not running" do
        session = %{oban_name: NotRunningOban, title: "Test"}

        result = LiveDashboard.menu_link(session, %{})

        assert {:disabled, "Test", _reason} = result
      end

      test "uses title from session" do
        session = %{oban_name: NotRunningOban, title: "Custom Menu Title"}

        {:disabled, title, _reason} = LiveDashboard.menu_link(session, %{})

        assert title == "Custom Menu Title"
      end
    end

    describe "render/1" do
      test "returns error message when Oban not running" do
        assigns = %{
          oban_name: NotRunningOban,
          title: "Test",
          __changed__: %{}
        }

        # Should return rendered HEEx with error message
        result = LiveDashboard.render(assigns)
        assert is_struct(result, Phoenix.LiveView.Rendered)
      end

      test "requires oban_name in assigns (verifies mount/3 is needed)" do
        # This test verifies that render/1 expects oban_name in assigns,
        # which means mount/3 must assign it from the session
        assigns = %{__changed__: %{}}

        assert_raise KeyError, ~r/oban_name/, fn ->
          LiveDashboard.render(assigns)
        end
      end
    end

    describe "integration: init -> mount -> render flow" do
      test "session from init can be mounted and rendered" do
        # Step 1: init returns session
        {:ok, session} = LiveDashboard.init(oban: NotRunningOban, title: "Test")

        # Step 2: mount assigns session to socket
        socket = %Phoenix.LiveView.Socket{assigns: %{__changed__: %{}}}
        {:ok, mounted_socket} = LiveDashboard.mount(%{}, session, socket)

        # Step 3: render can access the assigns
        # (Will show error since Oban isn't running, but should not crash)
        result = LiveDashboard.render(mounted_socket.assigns)
        assert is_struct(result, Phoenix.LiveView.Rendered)
      end
    end
  end
end
