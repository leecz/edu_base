defmodule EduBase.Repo do
  use Ecto.Repo,
    otp_app: :edu_base,
    adapter: Ecto.Adapters.Postgres
end
