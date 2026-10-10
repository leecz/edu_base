defmodule EduBase.Accounts.User do
  use Ecto.Schema
  import Ecto.Changeset

  @roles ~w(admin student)

  schema "users" do
    field :username, :string
    field :password, :string, virtual: true, redact: true
    field :hashed_password, :string, redact: true
    field :role, :string, default: "student"
    field :display_name, :string
    field :active, :boolean, default: true
    field :authenticated_at, :utc_datetime, virtual: true

    timestamps(type: :utc_datetime)
  end

  def roles, do: @roles

  def admin?(%__MODULE__{role: "admin"}), do: true
  def admin?(_), do: false

  def name(%__MODULE__{display_name: name, username: username}) do
    if name && name != "", do: name, else: username
  end

  @doc """
  A user changeset for creating accounts (by an admin or the seed script).

  ## Options

    * `:validate_unique` - Set to false if you don't want to validate the
      uniqueness of the username, useful when displaying live validations.
      Defaults to `true`.
    * `:validate_password` - Set to false to skip password validation, useful
      for forms where the password is generated server-side. Defaults to `true`.
    * `:hash_password` - Hashes the password so it can be stored securely.
      Defaults to `true`.
  """
  def creation_changeset(user, attrs, opts \\ []) do
    changeset =
      user
      |> cast(attrs, [:username, :display_name, :role, :password])
      |> validate_username(opts)
      |> validate_inclusion(:role, @roles)

    if Keyword.get(opts, :validate_password, true) do
      validate_password(changeset, opts)
    else
      changeset
    end
  end

  defp validate_username(changeset, opts) do
    changeset =
      changeset
      |> validate_required([:username])
      |> validate_format(:username, ~r/^[\w-]+$/u, message: "只能包含字母、数字、汉字、下划线或连字符")
      |> validate_length(:username, min: 2, max: 30)

    if Keyword.get(opts, :validate_unique, true) do
      changeset
      |> unsafe_validate_unique(:username, EduBase.Repo)
      |> unique_constraint(:username)
    else
      changeset
    end
  end

  @doc """
  A user changeset for changing the password.

  It is important to validate the length of the password, as long passwords may
  be very expensive to hash for certain algorithms.

  ## Options

    * `:hash_password` - Hashes the password so it can be stored securely
      in the database and ensures the password field is cleared to prevent
      leaks in the logs. If password hashing is not needed and clearing the
      password field is not desired (like when using this changeset for
      validations on a LiveView form), this option can be set to `false`.
      Defaults to `true`.
  """
  def password_changeset(user, attrs, opts \\ []) do
    user
    |> cast(attrs, [:password])
    |> validate_confirmation(:password, message: "两次输入的密码不一致")
    |> validate_password(opts)
  end

  defp validate_password(changeset, opts) do
    changeset
    |> validate_required([:password])
    |> validate_length(:password, min: 8, max: 72)
    |> maybe_hash_password(opts)
  end

  defp maybe_hash_password(changeset, opts) do
    hash_password? = Keyword.get(opts, :hash_password, true)
    password = get_change(changeset, :password)

    if hash_password? && password && changeset.valid? do
      changeset
      # If using Bcrypt, then further validate it is at most 72 bytes long
      |> validate_length(:password, max: 72, count: :bytes)
      # Hashing could be done with `Ecto.Changeset.prepare_changes/2`, but that
      # would keep the database transaction open longer and hurt performance.
      |> put_change(:hashed_password, Bcrypt.hash_pwd_salt(password))
      |> delete_change(:password)
    else
      changeset
    end
  end

  @doc """
  Verifies the password.

  If there is no user or the user doesn't have a password, we call
  `Bcrypt.no_user_verify/0` to avoid timing attacks.
  """
  def valid_password?(%EduBase.Accounts.User{hashed_password: hashed_password}, password)
      when is_binary(hashed_password) and is_binary(password) and byte_size(password) > 0 do
    Bcrypt.verify_pass(password, hashed_password)
  end

  def valid_password?(_, _) do
    Bcrypt.no_user_verify()
    false
  end
end
