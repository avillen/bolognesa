defmodule BolognesaWeb.Library.Index.Components.RenameForm do
  @moduledoc "Modal form to rename one library."
  use BolognesaWeb, :html

  attr :form, Phoenix.HTML.Form, required: true
  attr :target, :map, required: true
  attr :error, :string, default: nil

  @spec render(map()) :: Phoenix.LiveView.Rendered.t()
  def render(assigns) do
    ~H"""
    <div
      id="library-rename-overlay"
      class="library-create-overlay"
      phx-remove={JS.focus(to: "#library-rename-#{@target.id}")}
    >
      <.focus_wrap
        id={"library-rename-panel-#{@target.id}"}
        role="dialog"
        aria-modal="true"
        aria-labelledby="library-rename-title"
        class="library-create-panel"
        phx-window-keydown="cancel_rename"
        phx-key="Escape"
        phx-mounted={JS.focus(to: "#library-rename-name")}
      >
        <h2 id="library-rename-title" class="text-lg font-semibold text-ink">
          {gettext("Renombrar biblioteca")}
        </h2>
        <Alert.alert :if={@error} id="library-rename-error" variant="destructive" class="mt-5">
          {@error}
        </Alert.alert>
        <.form
          for={@form}
          id="library-rename-form"
          phx-change="validate_rename"
          phx-submit="rename"
          class="library-create-form mt-6"
        >
          <.input
            field={@form[:name]}
            id="library-rename-name"
            type="text"
            label={gettext("Nombre")}
            required
          />
          <div class="library-form-actions">
            <Button.button
              id="library-rename-cancel"
              type="button"
              phx-click="cancel_rename"
              variant="outline"
            >{gettext("Cancelar")}</Button.button>
            <Button.button
              id="library-rename-submit"
              type="submit"
              phx-disable-with={gettext("Guardando…")}
            >{gettext("Guardar")}</Button.button>
          </div>
        </.form>
      </.focus_wrap>
    </div>
    """
  end
end
