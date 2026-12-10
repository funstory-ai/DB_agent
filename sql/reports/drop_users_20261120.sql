-- ============================================================
-- 删除两个数据库账号：ericgongzhen@gmail.com / webdata_readonly
-- 生成：2026-11-20 12:05（只读核查后生成，本脚本未在库上执行）
-- 语法依据：Databend 官方文档
--   DROP USER [IF EXISTS] <name>   https://docs.databend.com/sql/sql-commands/ddl/user/user-drop-user
--   DROP ROLE [IF EXISTS] <role_name> https://docs.databend.com/sql/sql-commands/ddl/user/user-drop-role
--
-- 前置核查（2026-11-20 12:03，只读）：
--   两账号均无显式 GRANT（非 OWNERSHIP 行 = 0）、无对象/库/任务/stage 所有权、
--   无活跃会话；webapp_analyst_role 仅 webdata_readonly 一人持有。
-- ⚠️ DROP ROLE 官方说明：若角色仍授予用户，Databend 不会自动撤销 ⇒ 必须先删用户再删角色。
-- ============================================================

-- Step 1：删除账号（顺序无关，但都必须在删角色之前）
-- ⚠️ 邮箱账号必须加双引号（或反引号）：Databend 裸标识符只允许字母/数字/_/$，
--    '@' 和 '.' 属特殊字符，必须用引号包裹，否则报 unexpected `@gmail.com`。
--    双引号与反引号等价：docs.databend.com/sql/sql-reference/sql-identifiers
DROP USER IF EXISTS "ericgongzhen@gmail.com";
-- 若上面的双引号在你的客户端仍报错，改用反引号（等价写法）：
-- DROP USER IF EXISTS `ericgongzhen@gmail.com`;
DROP USER IF EXISTS webdata_readonly;

-- Step 2：删除空角色（删号后已无人持有）
DROP ROLE IF EXISTS webapp_analyst_role;

-- ============================================================
-- 执行后复核：以下三条均应返回 0 行
-- SELECT * FROM system.users WHERE name IN ('ericgongzhen@gmail.com','webdata_readonly');
-- SELECT * FROM system.roles WHERE name = 'webapp_analyst_role';
-- SELECT * FROM system.users WHERE lower(coalesce(roles,'')) LIKE '%webapp_analyst%';
--
-- 控制台核对（2026-11-20 12:08 截图）：组织成员页只有 10 人，
--   不含 ericgongzhen@gmail.com / webdata_readonly ⇒ 两者都是纯 SQL 层账号，
--   DROP USER 后无需在控制台「组织成员 / 已移除」页做额外清理。
-- ============================================================
