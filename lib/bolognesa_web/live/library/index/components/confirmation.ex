defmodule BolognesaWeb.Library.Index.Components.Confirmation do
  @moduledoc "Modal confirmation of one action on a library, named by `action` in its ids and events."
  use BolognesaWeb, :html

  attr :action, :string, required: true, doc: "`reinspect` or `delete`"
  attr :target, :map, required: true
  attr :label, :string, required: true
  attr :return_focus, :string, required: true
  attr :variant, :string, default: "default"
  slot :inner_block, required: true

  @spec render(map()) :: Phoenix.LiveView.Rendered.t()
  def render(assigns) do
    ~H"""
    <div
      id={"library-#{@action}-overlay"}
      class="library-create-overlay"
      phx-remove={JS.focus(to: @return_focus)}
    >
      <.focus_wrap
        id={"library-#{@action}-confirm-#{@target.id}"}
        role="dialog"
        aria-modal="true"
        aria-label={@label}
        class="library-create-panel"
        phx-window-keydown={"cancel_#{@action}"}
        phx-key="Escape"
        phx-mounted={JS.focus(to: "#library-#{@action}-cancel-button-#{@target.id}")}
      >
        <p class="mb-2 font-semibold text-ink">{@target.name}</p>
        <div class="space-y-2 text-sm leading-6 text-accent-soft">{render_slot(@inner_block)}</div>
        <div class="mt-4 flex flex-wrap gap-2">
          <Button.button
            id={"library-#{@action}-confirm-button-#{@target.id}"}
            type="button"
            phx-click={"confirm_#{@action}"}
            phx-value-library_id={@target.id}
            variant={@variant}
          >{gettext("Confirmar")}</Button.button>
          <Button.button
            id={"library-#{@action}-cancel-button-#{@target.id}"}
            type="button"
            phx-click={"cancel_#{@action}"}
            variant="outline"
          >{gettext("Cancelar")}</Button.button>
        </div>
      </.focus_wrap>
    </div>
    """
  end
end
