# one.meme 上线清单

## 〇、线上状态（2026-11-02）

- 地址：**http://43.103.6.179/**
- 阿里云轻量（Ubuntu 24.04），网站目录 `/var/www/one-meme`
- 已放行 80 / 443 / 22，Nginx 已设为开机自启
- 还没有域名和 HTTPS

## 一、临时公网地址（备用，已不需要）

```
https://drew-zoo-integrating-our.trycloudflare.com
```

`cloudflared` 的免费快速隧道，**不需要账号**，但对端进程一停就失效，URL 也会变。
适合现在拿去给几个人试用，不适合长期挂着。

> 注意：这个地址是公开的，任何人都能打开、发币（花的是他自己的 BNB，手续费进 platform 钱包）。
> 不想公开时，结束 cloudflared 进程即可。

## 二、永久部署（三选一）

发布包已生成：`launchpad/dist/`（只有 4 个文件，纯静态）

### 方案 A：Cloudflare Pages（推荐，免费 + 可绑自定义域名）

1. 注册 cloudflare.com（免费）
2. 创建 API Token：`My Profile → API Tokens → Create Token → Edit Cloudflare Workers`（或 Pages 模板）
   权限至少给 **Account → Cloudflare Pages → Edit**
3. 把 token 给我，我执行：
   ```bash
   npx wrangler pages deploy launchpad/dist --project-name one-meme
   ```
4. 拿到 `one-meme.pages.dev` 后，在 Pages 项目里绑 `1.meme`

### 方案 B：Netlify Drop（不用给密码，最省事）

1. 打开 https://app.netlify.com/drop （登录 GitHub/邮箱即可）
2. 把 `launchpad/dist` 文件夹整个拖进去
3. 30 秒后得到 `xxx.netlify.app`，可在面板里改域名

### 方案 C：Vercel

```bash
npx vercel launchpad/dist --prod
```
需要先 `npx vercel login`（浏览器授权）。

## 三、源码验证（状态）

- ✅ **Sourcify 已验证（exact_match，逐字节一致）**
  https://repo.sourcify.dev/56/0x0C175701538C4A5EF0702e81B55790dBBc5e040B
- ✅ **BscScan 已验证（2026-11-02）**：`LaunchpadFactoryV2` / v0.8.24+commit.e11b9ed9 / optimizer 200 / MIT / Default EVM

> 注意：BSC 链的 API **免费额度已取消**（免费 key 只能查 `getsourcecode`/`getabi` 这类只读接口），
> 所以验证走的是网页表单，不是 API。

## 四、BscScan 合约验证

源码、编译参数、构造参数都已备好（`launchpad/verify/`）。

- 合约地址：`0x0C175701538C4A5EF0702e81B55790dBBc5e040B`
- 合约名：`LaunchpadFactoryV2`
- 编译器：`v0.8.24+commit.e11b9ed9`
- 优化：**开启，200 runs**
- EVM 版本：**default（shanghai）**，不要手选
- License：MIT
- 构造参数：`0x00000000000000000000000040f523e785d00abc29ce8b2358f8a0e500c0133d`

### 方式 1：网页提交（2 分钟，不需要 key）

1. https://bscscan.com/address/0x0C175701538C4A5EF0702e81B55790dBBc5e040B#code
2. `Verify and Publish` → 选 **Solidity (Standard-Json-Input)**
3. 上传 `launchpad/verify/standard-input.json`
4. Compiler 填 `v0.8.24+commit.e11b9ed9`，License 选 MIT
5. Constructor Arguments 粘贴 `verify/constructor-args.txt` 的内容
6. 提交

> 关键点：源码文件名必须是 **`L.sol`**（standard-input.json 里已经固定），
> 换成别的文件名会导致 metadata hash 不一致、验证失败。我本地比对过：
> 用 `L.sol` 编译出来的 runtime bytecode 与链上**逐字节完全一致**。

### 方式 2：API 提交（我来自动化，需要一个免费 key）

1. https://etherscan.io/myapikey 注册 → 复制 key（BscScan 已并入 Etherscan V2，一个 key 通用）
2. 把 key 发我，我执行提交并轮询结果

## 五、还需要补的

- [ ] 测试网 97 完整跑一遍毕业（建池、LP 归零）
- [ ] ERC20 底池币（USDT/GANG/BNCB）发币实测
- [ ] 图片上传换成自有 IPFS（现在借用 Flap 的接口）
- [ ] 第三方审计
