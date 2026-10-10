defmodule EduBase.AccountsTest do
  use EduBase.DataCase

  alias EduBase.Accounts

  import EduBase.AccountsFixtures
  alias EduBase.Accounts.{User, UserToken}

  describe "get_user_by_username/1" do
    test "does not return the user if the username does not exist" do
      refute Accounts.get_user_by_username("unknown")
    end

    test "returns the user if the username exists" do
      %{username: username} = user = user_fixture()
      assert Accounts.get_user_by_username(username).id == user.id
    end

    test "is case-insensitive" do
      %{username: username} = user_fixture(%{username: "MiNg"})
      assert Accounts.get_user_by_username("ming").username == username
    end
  end

  describe "get_user_by_username_and_password/2" do
    test "does not return the user if the username does not exist" do
      refute Accounts.get_user_by_username_and_password("unknown", "hello world!")
    end

    test "does not return the user if the password is not valid" do
      user = user_fixture()
      refute Accounts.get_user_by_username_and_password(user.username, "invalid")
    end

    test "returns the user if the username and password are valid" do
      %{username: username} = user_fixture()

      assert %User{} = Accounts.get_user_by_username_and_password(username, valid_user_password())
    end

    test "returns deactivated users so callers can distinguish them" do
      %{username: username} = user = user_fixture()
      {:ok, {_user, _}} = Accounts.deactivate_user(user)

      assert %User{active: false} =
               Accounts.get_user_by_username_and_password(username, valid_user_password())
    end
  end

  describe "get_user!/1" do
    test "raises if id is invalid" do
      assert_raise Ecto.NoResultsError, fn ->
        Accounts.get_user!(-1)
      end
    end

    test "returns the user with the given id" do
      %{id: id} = user = user_fixture()
      assert %User{id: ^id} = Accounts.get_user!(user.id)
    end
  end

  describe "create_user/1" do
    test "requires username and password to be set" do
      {:error, changeset} = Accounts.create_user(%{})

      assert %{
               username: ["can't be blank"],
               password: ["can't be blank"]
             } = errors_on(changeset)
    end

    test "validates username format" do
      {:error, changeset} =
        Accounts.create_user(%{username: "has spaces", password: valid_user_password()})

      assert "只能包含字母、数字、汉字、下划线或连字符" in errors_on(changeset).username
    end

    test "validates username uniqueness (case-insensitive)" do
      %{username: username} = user_fixture()
      {:error, changeset} = Accounts.create_user(%{username: username})
      assert "has already been taken" in errors_on(changeset).username

      {:error, changeset} =
        Accounts.create_user(%{
          username: String.upcase(username),
          password: valid_user_password()
        })

      assert "has already been taken" in errors_on(changeset).username
    end

    test "validates password length" do
      {:error, changeset} =
        Accounts.create_user(%{username: unique_user_username(), password: "short"})

      assert ["should be at least 8 character(s)" | _] = errors_on(changeset).password
    end

    test "validates role values" do
      {:error, changeset} =
        Accounts.create_user(%{
          username: unique_user_username(),
          password: valid_user_password(),
          role: "superadmin"
        })

      assert "is invalid" in errors_on(changeset).role
    end

    test "creates a student by default with hashed password" do
      username = unique_user_username()

      {:ok, user} =
        Accounts.create_user(%{username: username, password: valid_user_password()})

      assert user.username == username
      assert user.role == "student"
      assert user.active
      assert is_binary(user.hashed_password)
      assert is_nil(user.password)
      assert User.valid_password?(user, valid_user_password())
    end

    test "creates an admin" do
      {:ok, user} =
        Accounts.create_user(%{
          username: unique_user_username(),
          password: valid_user_password(),
          role: "admin"
        })

      assert User.admin?(user)
    end
  end

  describe "deactivate_user/1 and activate_user/1" do
    test "deactivate removes all tokens" do
      user = user_fixture()
      token = Accounts.generate_user_session_token(user)

      assert {:ok, {%User{active: false}, tokens}} = Accounts.deactivate_user(user)
      assert [%{token: ^token}] = tokens
      refute Repo.get_by(UserToken, user_id: user.id)
    end

    test "deactivated user's session token no longer resolves" do
      user = user_fixture()
      token = Accounts.generate_user_session_token(user)
      {:ok, {_user, _}} = Accounts.deactivate_user(user)

      refute Accounts.get_user_by_session_token(token)
    end

    test "activate restores the account" do
      user = user_fixture()
      {:ok, {user, _}} = Accounts.deactivate_user(user)
      assert {:ok, %User{active: true}} = Accounts.activate_user(user)
    end
  end

  describe "sudo_mode?/2" do
    test "validates the authenticated_at time" do
      now = DateTime.utc_now(:second)

      assert Accounts.sudo_mode?(%User{authenticated_at: now})
      assert Accounts.sudo_mode?(%User{authenticated_at: DateTime.add(now, -19, :minute)})
      refute Accounts.sudo_mode?(%User{authenticated_at: DateTime.add(now, -21, :minute)})

      # minute override
      refute Accounts.sudo_mode?(%User{authenticated_at: DateTime.add(now, -11, :minute)}, -10)

      # not authenticated
      refute Accounts.sudo_mode?(%User{})
    end
  end

  describe "change_user_password/2" do
    test "returns a user changeset" do
      assert %Ecto.Changeset{} = changeset = Accounts.change_user_password(%User{})
      assert changeset.required == [:password]
    end

    test "allows fields to be set" do
      changeset =
        Accounts.change_user_password(
          %User{},
          %{
            "password" => "new valid password"
          },
          hash_password: false
        )

      assert changeset.valid?
      assert get_change(changeset, :password) == "new valid password"
      assert is_nil(get_change(changeset, :hashed_password))
    end
  end

  describe "update_user_password/2" do
    setup do
      %{user: user_fixture()}
    end

    test "validates password", %{user: user} do
      {:error, changeset} =
        Accounts.update_user_password(user, %{
          password: "short",
          password_confirmation: "another"
        })

      assert %{
               password: ["should be at least 8 character(s)"],
               password_confirmation: ["两次输入的密码不一致"]
             } = errors_on(changeset)
    end

    test "validates maximum values for password for security", %{user: user} do
      too_long = String.duplicate("db", 100)

      {:error, changeset} = Accounts.update_user_password(user, %{password: too_long})

      assert "should be at most 72 character(s)" in errors_on(changeset).password
    end

    test "updates the password", %{user: user} do
      {:ok, {user, expired_tokens}} =
        Accounts.update_user_password(user, %{
          password: "new valid password"
        })

      assert expired_tokens == []
      assert is_nil(user.password)
      assert Accounts.get_user_by_username_and_password(user.username, "new valid password")
    end

    test "deletes all tokens for the given user", %{user: user} do
      _ = Accounts.generate_user_session_token(user)

      {:ok, {_, _}} =
        Accounts.update_user_password(user, %{
          password: "new valid password"
        })

      refute Repo.get_by(UserToken, user_id: user.id)
    end
  end

  describe "generate_user_session_token/1" do
    setup do
      %{user: user_fixture()}
    end

    test "generates a token", %{user: user} do
      token = Accounts.generate_user_session_token(user)
      assert user_token = Repo.get_by(UserToken, token: token)
      assert user_token.context == "session"
      assert user_token.authenticated_at != nil

      # Creating the same token for another user should fail
      assert_raise Ecto.ConstraintError, fn ->
        Repo.insert!(%UserToken{
          token: user_token.token,
          user_id: user_fixture().id,
          context: "session"
        })
      end
    end
  end

  describe "get_user_by_session_token/1" do
    setup do
      user = user_fixture()
      token = Accounts.generate_user_session_token(user)
      %{user: user, token: token}
    end

    test "returns user by token", %{user: user, token: token} do
      assert {session_user, token_inserted_at} = Accounts.get_user_by_session_token(token)
      assert session_user.id == user.id
      assert session_user.authenticated_at != nil
      assert token_inserted_at != nil
    end

    test "does not return user for invalid token" do
      refute Accounts.get_user_by_session_token("oops")
    end

    test "does not return user for expired token", %{token: token} do
      offset_user_token(token, -400, :day)
      refute Accounts.get_user_by_session_token(token)
    end
  end

  describe "delete_user_session_token/1" do
    test "deletes the token" do
      user = user_fixture()
      token = Accounts.generate_user_session_token(user)
      assert Accounts.delete_user_session_token(token) == :ok
      refute Accounts.get_user_by_session_token(token)
    end
  end

  describe "inspect/2 for the User module" do
    test "does not include password" do
      refute inspect(%User{password: "123456"}) =~ "123456"
    end
  end
end
