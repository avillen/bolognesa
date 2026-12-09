defmodule Bolognesa.Libraries.Application.Ports.Services.LibraryStatusNotifier do
  @moduledoc "Signals confirmed library status changes. Adapters contain delivery failures."

  alias Bolognesa.Libraries.Domain.Entities.Inspection
  alias Bolognesa.Libraries.Domain.Entities.Library
  alias Bolognesa.Libraries.Domain.Entities.MediaFile

  @type adapter :: module()
  @type inspection_outcome :: :succeeded | {:failed, Inspection.reason()}
  @callback notify(Library.id()) :: :ok
  @callback notify_inspection(MediaFile.id(), inspection_outcome()) :: :ok
end
