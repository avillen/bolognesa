defmodule BolognesaWeb.Library.Index.Reducer.PrepareTarget do
  @moduledoc "Remembers the listed library a pending action targets."
  import Phoenix.Component, only: [assign: 3]

  alias BolognesaWeb.Params

  @spec call(
          Phoenix.LiveView.Socket.t(),
          :reinspect_target | :delete_target | :rename_target,
          String.t()
        ) :: Phoenix.LiveView.Socket.t()
  def call(socket, key, web_id) when is_binary(web_id) do
    with id when is_integer(id) <- Params.positive_integer(web_id),
         %{} = library <- Enum.find(socket.assigns.navigation.libraries, &(&1.id == id)) do
      assign(socket, key, library)
    else
      _ -> socket
    end
  end
end
