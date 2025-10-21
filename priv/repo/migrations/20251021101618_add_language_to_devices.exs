defmodule TechShy.Repo.Migrations.AddLanguageToDevices do
  use Ecto.Migration

  def change do
    alter table(:devices) do
      add :language, :string, default: "en", null: false
    end

    create index(:devices, [:language])
  end
end
