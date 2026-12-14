defmodule Bolognesa.Libraries.RenameLibraryTest do
  use Bolognesa.DataCase, async: true

  alias Bolognesa.Accounts.Domain.Entities.AuthenticatedUser
  alias Bolognesa.Infrastructure.Persistence.LibrarySchema
  alias Bolognesa.Infrastructure.Persistence.ScanSchema
  alias Bolognesa.Libraries
  alias Bolognesa.SeriesFixtures

  @admin %AuthenticatedUser{id: 1, name: "Ada", email: "ada@example.com", role: :admin}
  @member %AuthenticatedUser{id: 2, name: "Joe", email: "joe@example.com", role: :member}

  test "renames with the name trimmed, leaving source, type and scans, and notifies" do
    library = SeriesFixtures.library(:movie)
    {:ok, scan} = Libraries.start_scan(@admin, library.id)
    :ok = Libraries.subscribe_status_updates(@admin)
    library_id = library.id

    assert {:ok, renamed} = Libraries.rename_library(@admin, library.id, "  Classics  ")

    assert_receive {:library_status_changed, ^library_id}
    assert renamed.name == "Classics"
    stored = Repo.get!(LibrarySchema, library.id)
    assert stored.name == "Classics"
    assert stored.path == library.path
    assert stored.content_type == library.content_type
    assert Repo.get(ScanSchema, scan.id)
  end

  test "an invalid name is rejected and the old one kept" do
    library = SeriesFixtures.library(:movie)

    assert {:error, :invalid_name} = Libraries.rename_library(@admin, library.id, "   ")
    assert Repo.get!(LibrarySchema, library.id).name == library.name
  end

  test "a member cannot rename a library" do
    library = SeriesFixtures.library(:movie)

    assert {:error, :forbidden} = Libraries.rename_library(@member, library.id, "Mine")
    assert Repo.get!(LibrarySchema, library.id).name == library.name
  end

  test "an unknown library is not found" do
    assert {:error, :not_found} = Libraries.rename_library(@admin, 999_999_999, "Name")
  end
end
