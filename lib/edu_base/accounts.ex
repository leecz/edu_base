defmodule EduBase.Accounts do
  @moduledoc """
  The Accounts context.
  """

  import Ecto.Query, warn: false
  alias EduBase.Repo

  alias EduBase.Accounts.{User, UserToken}

  ## Database getters

  @doc """
  Gets a user by username (case-insensitive).

  ## Examples

      iex> get_user_by_username("ming")
      %User{}

      iex> get_user_by_username("unknown")
      nil

  """
  def get_user_by_username(username) when is_binary(username) do
    Repo.get_by(User, username: username)
  end

  @doc """
  Gets a user by username and password.

  Returns the user regardless of its `active` flag; callers decide how to
  treat deactivated accounts.

  ## Examples

      iex> get_user_by_username_and_password("ming", "correct_password")
      %User{}

      iex> get_user_by_username_and_password("ming", "invalid_password")
      nil

  """
  def get_user_by_username_and_password(username, password)
      when is_binary(username) and is_binary(password) do
    user = Repo.get_by(User, username: username)
    if User.valid_password?(user, password), do: user
  end

  @doc """
  Gets a single user.

  Raises `Ecto.NoResultsError` if the User does not exist.
  """
  def get_user!(id), do: Repo.get!(User, id)

  @doc """
  Lists all users, ordered by id.
  """
  def list_users do
    Repo.all(from u in User, order_by: [asc: u.id])
  end

  ## Account management (admin)

  @doc """
  Creates a user account. Used by the seed script and the admin UI;
  there is no public registration.
  """
  def create_user(attrs) do
    %User{}
    |> User.creation_changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for creating a user (admin form).
  """
  def change_user(%User{} = user, attrs \\ %{}, opts \\ []) do
    opts = opts |> Keyword.put(:hash_password, false) |> Keyword.put(:validate_password, false)
    User.creation_changeset(user, attrs, opts)
  end

  @doc """
  Deactivates a user and deletes all of its tokens, ending every session.
  """
  def deactivate_user(%User{} = user) do
    Repo.transact(fn ->
      with {:ok, user} <- user |> Ecto.Changeset.change(active: false) |> Repo.update() do
        tokens =
          Repo.all(from t in UserToken, where: t.user_id == ^user.id, select: t.token)

        Repo.delete_all(from t in UserToken, where: t.user_id == ^user.id)

        {:ok, {user, Enum.map(tokens, &%{token: &1})}}
      end
    end)
  end

  @doc """
  Reactivates a deactivated user.
  """
  def activate_user(%User{} = user) do
    user |> Ecto.Changeset.change(active: true) |> Repo.update()
  end

  @doc """
  Generates a random password for admin-created or reset accounts.
  """
  def generate_password do
    :crypto.strong_rand_bytes(9) |> Base.url_encode64(padding: false)
  end

  ## Settings

  @doc """
  Checks whether the user is in sudo mode.

  The user is in sudo mode when the last authentication was done no further
  than 20 minutes ago. The limit can be given as second argument in minutes.
  """
  def sudo_mode?(user, minutes \\ -20)

  def sudo_mode?(%User{authenticated_at: ts}, minutes) when is_struct(ts, DateTime) do
    DateTime.after?(ts, DateTime.utc_now() |> DateTime.add(minutes, :minute))
  end

  def sudo_mode?(_user, _minutes), do: false

  @doc """
  Returns an `%Ecto.Changeset{}` for changing the user password.

  See `EduBase.Accounts.User.password_changeset/3` for a list of supported options.
  """
  def change_user_password(user, attrs \\ %{}, opts \\ []) do
    User.password_changeset(user, attrs, opts)
  end

  @doc """
  Updates the user password.

  Returns a tuple with the updated user, as well as a list of expired tokens.

  ## Examples

      iex> update_user_password(user, %{password: ...})
      {:ok, {%User{}, [...]}}

      iex> update_user_password(user, %{password: "short"})
      {:error, %Ecto.Changeset{}}

  """
  def update_user_password(user, attrs) do
    user
    |> User.password_changeset(attrs)
    |> update_user_and_delete_all_tokens()
  end

  ## Session

  @doc """
  Generates a session token.
  """
  def generate_user_session_token(user) do
    {token, user_token} = UserToken.build_session_token(user)
    Repo.insert!(user_token)
    token
  end

  @doc """
  Gets the user with the given signed token.

  If the token is valid `{user, token_inserted_at}` is returned, otherwise `nil` is returned.
  """
  def get_user_by_session_token(token) do
    {:ok, query} = UserToken.verify_session_token_query(token)
    Repo.one(query)
  end

  @doc """
  Deletes the signed token with the given context.
  """
  def delete_user_session_token(token) do
    Repo.delete_all(from(UserToken, where: [token: ^token, context: "session"]))
    :ok
  end

  ## Token helper

  defp update_user_and_delete_all_tokens(changeset) do
    Repo.transact(fn ->
      with {:ok, user} <- Repo.update(changeset) do
        tokens_to_expire = Repo.all_by(UserToken, user_id: user.id)

        Repo.delete_all(from(t in UserToken, where: t.id in ^Enum.map(tokens_to_expire, & &1.id)))

        {:ok, {user, tokens_to_expire}}
      end
    end)
  end
end
