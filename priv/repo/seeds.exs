# 创建首个管理员账号（FR-ACC-01），幂等：已存在则跳过。
#
# 可通过环境变量覆盖默认账号：
#
#     ADMIN_USERNAME=admin ADMIN_PASSWORD=secret mix run priv/repo/seeds.exs
#
# 部署时请通过环境变量设置强密码；默认值仅用于本地开发。

alias EduBase.Accounts

username = System.get_env("ADMIN_USERNAME", "admin")
password = System.get_env("ADMIN_PASSWORD", "admin1234")

if Accounts.get_user_by_username(username) do
  IO.puts("Admin user #{username} already exists, skipping.")
else
  {:ok, user} =
    Accounts.create_user(%{
      username: username,
      display_name: "管理员",
      role: "admin",
      password: password
    })

  IO.puts("Created admin user #{user.username}.")
end
