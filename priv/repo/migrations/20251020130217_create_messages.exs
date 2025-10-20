defmodule TechShy.Repo.Migrations.CreateMessages do
  use Ecto.Migration

  def change do
    create table(:messages) do
      add :type, :string, null: false
      add :content, :text, null: false
      add :status, :string, null: false, default: "sent"
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :device_id, references(:devices, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create index(:messages, [:user_id])
    create index(:messages, [:device_id])
    create index(:messages, [:device_id, :inserted_at])
  end
end
