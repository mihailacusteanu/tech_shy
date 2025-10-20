defmodule TechShy.Repo.Migrations.CreateDevices do
  use Ecto.Migration

  def change do
    create table(:devices) do
      add :uuid, :string, null: false
      add :pairing_code, :string, null: false
      add :name, :string
      add :paired_at, :utc_datetime
      add :last_seen_at, :utc_datetime
      add :user_id, references(:users, on_delete: :nilify_all)

      timestamps(type: :utc_datetime)
    end

    create unique_index(:devices, [:uuid])
    create unique_index(:devices, [:pairing_code])
    create index(:devices, [:user_id])
  end
end
