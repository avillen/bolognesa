defmodule BolognesaWeb.LibraryNavigationTest do
  alias Bolognesa.SeriesFixtures
  alias Phoenix.Component
  alias Phoenix.Flash
  use Bolognesa.DataCase, async: false
  alias BolognesaWeb.LibraryNavigation
  alias Phoenix.LiveView.Lifecycle

  test "a failed library read preserves navigation and explains a scoped redirect" do
    Gettext.put_locale(BolognesaWeb.Gettext, "en")
    library = SeriesFixtures.library(:movie)

    socket = %Phoenix.LiveView.Socket{
      router: BolognesaWeb.Router,
      endpoint: BolognesaWeb.Endpoint,
      private: %{live_temp: %{}, lifecycle: %Lifecycle{}},
      assigns: %{__changed__: %{}, flash: %{}, current_scope: %{actor: nil}}
    }

    {:cont, socket} = LibraryNavigation.on_mount(:default, %{}, %{}, socket)

    navigation = %LibraryNavigation{
      libraries: [%{id: library.id, name: library.name, content_type: :movie}]
    }

    socket = Component.assign(socket, :navigation, navigation)

    socket = LibraryNavigation.refresh(socket)

    {:halt, socket} =
      Lifecycle.handle_params(
        %{"library_id" => "#{library.id}"},
        "http://localhost/movies",
        socket
      )

    assert socket.assigns.navigation.libraries == navigation.libraries

    assert {:live, :redirect, %{to: "/"}} = socket.redirected
    assert Flash.get(socket.assigns.flash, :error) =~ "Libraries"
  end
end
