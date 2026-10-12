defmodule EduBase.Dictionary.ImportRun do
  use Ecto.Schema
  import Ecto.Changeset

  schema "import_runs" do
    field :dataset, :string
    field :status, :string
    field :records_count, :integer
    field :duration_ms, :integer
    field :source_hash, :string
    field :error, :string

    timestamps(type: :utc_datetime, updated_at: false)
  end

  def changeset(import_run, attrs) do
    import_run
    |> cast(attrs, [:dataset, :status, :records_count, :duration_ms, :source_hash, :error])
    |> validate_required([:dataset, :status])
    |> validate_inclusion(:status, ~w(running success failed))
  end
end
