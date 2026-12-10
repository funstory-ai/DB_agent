-- ============================================================
-- 删除两个超管账号：lizihui@ / owen@ (immersivetranslate.com)
-- 生成：2026-11-20 12:21（只读核查后生成，本脚本未在库上执行）
-- 延续 drop_users_20261120.sql 的清理动作（上一批已删 ericgongzhen / webdata_readonly）
--
-- 语法：DROP USER [IF EXISTS] <name>
--   https://docs.databend.com/sql/sql-commands/ddl/user/user-drop-user
-- ⚠️ 邮箱账号含 '@' '.'，必须用双引号（或反引号）包裹，裸名会报
--    unexpected '@immersivetranslate.com'。单引号无效（那是字符串字面量）。
--
-- 前置核查（2026-11-20 12:21，只读）：
--   两账号均 jwt / roles=account_admin / default_role='' / disabled=False；
--   显式授权各 5 条（ALL ON *.* 等）；OWNERSHIP=0；
--   无对象/库/任务/stage/stream 归属它们，无活跃会话 ⇒ 无删除阻塞。
--   account_admin 角色仍有 14 个持有者 ⇒ 角色保留，不删。
--   两账号均不在控制台「组织成员」页（12:08 截图 10 人无此二者）⇒ 纯 SQL 层。
-- ============================================================

-- Step 1：删除账号（顺序无关；不要删 account_admin 角色，另有 14 个账号在用）
DROP USER IF EXISTS "lizihui@immersivetranslate.com";
DROP USER IF EXISTS "owen@immersivetranslate.com";

-- 备选：若双引号在你的客户端报错，改用反引号（等价写法）：
-- DROP USER IF EXISTS `lizihui@immersivetranslate.com`;
-- DROP USER IF EXISTS `owen@immersivetranslate.com`;

-- ============================================================
-- 执行后复核：以下两条均应返回 0 行
-- SELECT * FROM system.users WHERE name IN ('lizihui@immersivetranslate.com','owen@immersivetranslate.com');
-- SELECT * FROM system.users WHERE lower(name) LIKE '%immersivetranslate.com%';
--   （复核用：两个账号删完后 @immersivetranslate.com 域名下应只剩 yuanjinqinci）
-- 参考：账号总数应为 26 → 24。
-- ============================================================
