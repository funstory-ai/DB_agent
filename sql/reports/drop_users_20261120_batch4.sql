-- ============================================================
-- 删除账号：jinmei@funstory.ai（控制台标 readonly_role、库内实为 account_admin）
-- 生成：2026-11-20 12:42（只读核查后生成，本脚本未在库上执行）
-- 延续 batch1/2/3 清理动作
--
-- 语法：DROP USER [IF EXISTS] <name>
-- ⚠️ 邮箱含 '@' '.'，必须双引号（或反引号），裸名报 unexpected '@'；单引号无效。
--
-- 前置核查（2026-11-20 12:42，只读）：
--   jwt / roles=account_admin / default_role='' / disabled=False；
--   显式授权 5 条（ALL ON *.* + immdata/imt_dwd_data/webdata SELECT + babel_novel CREATE），OWNERSHIP=0；
--   无对象/库/任务/stage/stream 归属，无活跃会话 ⇒ 无阻塞。
--   account_admin 仍有 10 个持有者（删后 9）⇒ 不删角色。
--   ⚠️ 该账号在控制台「组织成员」页（显示名 Jin mei、控制台角色 readonly_role，
--      与库内 account_admin 不符），SQL DROP 后控制台成员记录可能残留，需手动移除。
-- ============================================================

DROP USER IF EXISTS "jinmei@funstory.ai";

-- 备选（双引号报错时用反引号）：
-- DROP USER IF EXISTS `jinmei@funstory.ai`;

-- ============================================================
-- 执行后复核：应返回 0 行
-- SELECT * FROM system.users WHERE name='jinmei@funstory.ai';
-- 参考：账号总数 22 → 21；account_admin 持有者 10 → 9。
-- ============================================================
