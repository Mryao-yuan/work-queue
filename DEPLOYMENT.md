# 找我请取号
React + TypeScript + Vite + Supabase，公开工作需求、匿名取号、管理员处理、实时刷新。

## 部署
1. 在 https://supabase.com/dashboard 创建免费项目。在 SQL Editor 执行 `supabase/schema.sql`（新项目仅执行一次）。
2. 在 Authentication 设置启用匿名登录。建议配置 CAPTCHA；本版尚未接入 CAPTCHA token，启用强制 CAPTCHA 前需要补充前端集成。公开上线前评估匿名滥用风险。
3. 在 Authentication / Users 创建邮箱密码管理员，复制其 UUID，在 SQL Editor 执行 `insert into public.admins(user_id) values ('替换为管理员UUID');`。
4. 复制项目 URL 和 Publishable Key（或 anon key）。不要使用 service_role key。
5. 本地复制 `.env.example` 为 `.env.local` 并填入值，运行 `npm install`、`npm run lint`、`npm run dev`。生产构建 `npm run build`。
6. 创建 GitHub 公开仓库，将本目录内容推送到 main 分支。Settings → Secrets and variables → Actions → Variables 创建 `VITE_SUPABASE_URL` 和 `VITE_SUPABASE_KEY`。Settings → Pages → Source 选择 GitHub Actions，运行 Deploy Pages workflow。
7. 打开 Actions 输出的 Pages 地址，使用两个浏览器取号，并用管理员账号开始、完成任务，检查状态同步。

## 验收与限制
- SQL 通过事务锁和唯一索引保证编号唯一及单一处理中任务；所有写操作通过 RPC，管理员权限在数据库校验。
- 公开列表最多读取最近1000条记录（受 Supabase API 上限影响），统计也基于该范围；长期使用需增加服务端分页和聚合统计。
- 匿名身份保存在浏览器，清除数据后无法恢复原任务的取消权限。管理员登录会替换同浏览器的匿名会话，建议管理员使用独立浏览器。
- 无微信主动通知；实时订阅失败时每15秒刷新。中国大陆网络可用性需实际验证。
- 未配置云服务时明确提示，不使用模拟数据冒充真实提交。
- 免费额度及闲置暂停以平台政策为准。
- 测试建议：并发取号、普通用户直接调用管理员 RPC 应失败、暂停接单后提交失败、重复提交限制、单一处理中约束、跨浏览器状态同步。
