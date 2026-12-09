defmodule BolognesaWeb.Users.Components.Confirmation do
  @moduledoc "Inline confirmation for a destructive account action."
  use BolognesaWeb, :html

  attr :action, :atom, required: true, values: [:reset, :delete]
  attr :user_id, :integer, required: true
  attr :event, :string, required: true
  attr :label, :string, required: true
  slot :inner_block, required: true

  @spec confirmation(map()) :: Phoenix.LiveView.Rendered.t()
  def confirmation(assigns) do
    ~H"""
    <p class="w-full text-sm text-accent-soft">{render_slot(@inner_block)}</p>
    <Button.button
      id={"confirm-#{@action}-#{@user_id}"}
      type="button"
      phx-click={@event}
      phx-value-id={@user_id}
      phx-mounted={JS.focus()}
    >
      {@label}
    </Button.button>
    <Button.button
      id={"cancel-confirm-#{@user_id}"}
      type="button"
      variant="outline"
      phx-click="cancel_confirm"
    >
      {gettext("Cancelar")}
    </Button.button>
    """
  end
end
