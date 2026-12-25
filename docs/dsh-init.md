# DSH 初始化手册

> **用途**：新机器上装好 DSH 并 clone 本仓库后，把本文档交给 DSH，按顺序执行即可完成整个环境初始化。
> **执行约定**：逐步执行、每步验证后再走下一步；标〔可选〕的按需执行；标 ⚠️ 的会写
> `~/.dsh/profiles/web/`（需要 full access 或用户授权）。初始化类操作已由用户授权，不要因沙箱提示反复询问。

设 `REPO` = 本仓库在本机的绝对路径（如 `~/dsh-env-init`）。

## 0. 前置检查

- DSH 已安装且能启动（`dsh web`），profile 为默认 `web`
- 本仓库已 clone（`REPO`）
- 工具链：`git`、`node`/`pnpm`（包安装需要）
- 会话权限切到 full access（`install_bundle` 会执行包安装并写 profile）

## 1. 安装第三方插件（非官方）

官方 bundle（`@deepseek-ai/dsh-base`、`dsh-web-app`、`experimental-*`）随 DSH 安装自带，**不管理**。
以下为需要安装的**非官方**插件，插件全部通过 `plugin_manager` `action: install_bundle` 安装
（`target` = 下表的安装标识；工具自己完成包安装与 profile 写入，不要手工改 profile 的 `package.json`）。
语言服务器 `dsh-lsp-java` 不是 DSH 插件，用 npm 全局安装，见 §1.1。

### 1.1 npm 包

**必装**：

| 安装标识 | 用途 |
| --- | --- |
| `dshmarket@1.88.3` | 可视化插件市场（浏览/搜索/一键装社区插件）；旧版 1.73.11 的 peer 要求不含 0.3.x，DSH 0.3.0-rc.2 起须用 ≥1.88 |
| `@godchen520/dsh-web-search-bing@1.2.3` | 免费 Bing 搜索提供方（无需 API key、不占 LLM 搜索额度） |
| `@michengai/dsh-archive-manager@1.9.0` | 会话归档/恢复/收藏/永久删除与日志诊断；旧版 1.2.7 的 `engines.dsh <0.3.0`，0.3.x 须用 ≥1.9.0 |
| `dsh-mermaid@0.4.4` | 渲染 Mermaid 代码块（图/代码切换） |
| `dsh-button@1.6.0` | 输入框快捷按钮：把常用提示词存成按钮，点击发送或填入草稿；支持菜单下拉（1–8 项）与每侧超过 6 个自动折叠 |
| `dsh-files-workbench@0.37.7` | 右侧栏「文件」工作台：固定文件树 + 原生预览、多标签/预览搜索/编辑；代码预览里 Cmd/Ctrl+点击标识符跳到定义（跨文件、Shift 点击新开标签）。Java 跳转需可选的 `dsh-lsp-java` |

**可选**（按条件装）：

| 安装标识 | 何时装 |
| --- | --- |
| `dsh-opencode-session@^0.1.1` | **使用 OpenCode / OpenCode Go provider 时**：自动补稳定的 `x-opencode-session` 头，否则请求 400 `MissingSessionID`；不用 opencode 系 provider 就跳过 |
| `dsh-lsp-java@0.0.6` | **需要 Java 代码跳转时**：为 `dsh-files-workbench` 提供只读 Java 语言服务器（tree-sitter，定义/引用/实现/悬停）；**不是 DSH 插件**，不能用 `install_bundle` 安装，用下面的 npm 全局命令 |

`dsh-lsp-java` 安装（可选，仅当要 Java 跳转时）：

```bash
npm install -g dsh-lsp-java@0.0.6
```

装好后 `dsh-files-workbench` 会在 `.java` 预览里自动探测并启动它；也可在预览缺少语言服务的提示里一键安装。其他语言的服务器（TypeScript/JavaScript/Python/PHP 等）由 `dsh-files-workbench` 在首次点击跳转时检测并提示安装。其跳转走 DSH `ctx.lsp`；官方 `@deepseek-ai/dsh-lsp` / `@deepseek-ai/dsh-lsp-stdio` 缺席时插件使用自带的 stdio 兜底。

### 1.2 自研 / fork 插件（直接从 GitHub 安装）

无需手动 clone/link：`install_bundle` 的 `target` 直接写 GitHub 地址即可（支持
`github:owner/repo[#分支]`、`git@github.com:owner/repo.git`、`https://github.com/owner/repo.git`）。

| 插件 | 安装标识 | 说明 |
| --- | --- | --- |
| `dsh-t3-model-picker`（fork） | `github:hanbernate/dsh-t3-model-picker#fix/models-catalog-remote` | 暂时改用 fork 仓库的 `fix/models-catalog-remote` 分支（含模型目录读取修复）；上游合并后可按需切回 npm 版。包在仓库根 |
| `dsh-save-button` | `github:hanbernate/dsh-save-button` | 默认分支，包在仓库根 |
| `dsh-session-guild` | `github:hanbernate/dsh-session-guild#0.0.x` | 固定 `0.0.x` 分支；当前 **0.1.0 public beta**，含跨机 `peers`；要求 DSH ≥ 0.1.5-rc.1，包在仓库根 |

> **每台机器都装 `dsh-session-guild`**：它支持把委托发布到另一台机器上的 DSH
> （跨机委托），只有两端都装了才能互相发布/接收。只装不配 = 单机多工作区委托；
> 跨机配置见 §4.1。
>
> npm 上的 `dsh-session-guild` 只有 `0.0.2`（`latest` 与 `beta` 都指向它，**没有**跨机
> 能力）；0.1.0 目前只在该仓库的 `0.0.x` 分支上，所以新机器必须按上面的 GitHub spec 装，
> 不要装 npm 版。
>
> 本机（开发机）现为 `link:` 本地安装（改源码可热重载，见 §4 的 `hmr` 行）；
> 新机器用上面的 GitHub spec 安装即可，不需要源码目录。

### 1.3 dsh-button 快捷按钮配置

装好 `dsh-button` 后用 `dsh_button` 工具（action: `save`）写入本仓库
[`dsh/button/buttons.json`](../dsh/button/buttons.json) 的完整内容；也可以直接把该文件
复制为 `~/.dsh/dsh-button/buttons.json`（含每侧的按钮表与 `hidden`/`presets` 段）。

布局约定（六条 xQc 风格的「咒语」提示词，灵感见社区 xqc-skills / xqc-spellbook 仓库）：

| 侧 | 按钮 | 形态 | 内容 |
| --- | --- | --- | --- |
| 右 | `继续` | 单按钮（发送） | 发送「继续」 |
| 右 | `给方案` | 单按钮（发送） | 发送「先不要做任何改动，先给出修改方案」 |
| 右 | `再review` | 单按钮（发送） | 发送「再列一下所有改动，我再review一次」 |
| 右 | `push` | 单按钮（发送） | 提交并推送当前工作区改动 |
| 左 | `SPELLS` | 菜单（6 项） | `PROOF` / `NO OVERCOOK` / `LET IT COOK` / `YAP TO SPEC` / `REVIEW ONLY` / `HAND OFF` |

`SPELLS` 是左侧的折叠菜单按钮（**不要**把 6 条提示词拆成 6 个独立常驻按钮）：点主按钮发
「继续」，悬停展开菜单，选一项发送对应提示词；每侧按钮少于 7 个时不会自动折叠，所以这里
用手动菜单实现折叠。布局原则：发送类动作放右侧（浅底）、填入类/手动折叠菜单放左侧（描边 /
菜单）；目前右侧 4 条发送按钮、左侧 1 个菜单。这些都是**全局共享**配置（写 `~/.dsh/dsh-button/buttons.json`，对所有
会话生效），`dsh_button` 的 `set_options` 只影响单个会话、不要用它做初始化。

六条提示词要点（原文在 `dsh/button/buttons.json`）：

- `PROOF`：逐项验收并给证据，没跑的标 `NOT RUN`，不把单测过当成运行时没问题
- `NO OVERCOOK`：守住范围，先做最小可用版本并验证，不顺手加功能/重构
- `LET IT COOK`：开工前最多问一次（目标/验收/禁区/预算），之后自主做完并记 checkpoint
- `YAP TO SPEC`：把零散多变的想法整理成可执行的规格，不把没说的当必须项
- `REVIEW ONLY`：只审不改，按证据和影响排序，没找到问题就直说
- `HAND OFF`：写干净交接（完成+证据、未完成、关键路径、决定、下一步）

修改本仓库的 `buttons.json` 后，以后新机器按本节恢复即可；若要改文案，两个地方（本仓库与
手动写入的 `~/.dsh/...`）都要同步。

## 2. 安装 skills

### 2.1 全局 skill（所有项目通用）

```bash
cp -r "$REPO"/dsh/skills/grilling ~/.dsh/skills/
cp -r "$REPO"/dsh/skills/ui-ux-pro-max ~/.dsh/skills/
cp -r "$REPO"/dsh/skills/dsh-plugin-work-in-test-checkout ~/.dsh/skills/
```

| Skill | 作用 |
| --- | --- |
| `grilling` | 业务需求澄清：设计树 + 轮次前沿批量提问、每题带推荐答案，拷问到共同理解；事实自己查、只把决策交给用户 |
| `ui-ux-pro-max` | UI/视觉设计决策：风格、配色、字体、图表、UX 规则的可检索数据集（79 风格 / 192 产品画像 / 192 配色 / 74 字体对 / 119 UX 规则 / 25 图表 / 22 技术栈），用 `scripts/search.py` 按关键词查；挑界面风格、配色、排版、图表前先查它。上游 [nextlevelbuilder/ui-ux-pro-max-skill](https://github.com/nextlevelbuilder/ui-ux-pro-max-skill)（MIT），本仓库 vendor 全量数据并带 LICENSE，检索脚本需 `python3` |
| `dsh-plugin-work-in-test-checkout` | 插件调试 / 兼容性验证：插件修改、构建、兼容性验证与 HMR 验证一律在独立测试 checkout（`DSH_TEST_CHECKOUT`）中进行，生产 checkout（`DSH_PROD_CHECKOUT`）只读参考；隔离 `DSH_HOME`、使用非生产端口启动实例，细则见该 skill。对应的可选初始化见 §2.3 |

> `ui-ux-pro-max` 是上游全量副本，版本锚点 `main@9b553f6f`（2026-12-06 拉取）。升级时整目录替换并更新此锚点；跑过检索脚本会生成 `scripts/__pycache__/`，不要提交。

### 2.2 项目级 skill〔可选〕（按项目按需装，不装进全局）

**racing-code、reactor-guidelines 都不是默认 skill**：每个项目的开发流程/技术栈不一样，只在对应项目里装。

装到该项目根下的 `.dsh/skills/`（DSH 的项目级 skill 根，优先级高于用户级；`.agents/skills/` 等价）：

```bash
# 在目标项目根执行
mkdir -p .dsh/skills
cp -r "$REPO"/dsh/skills/racing-code .dsh/skills/          # 走 racing 流程的项目
cp -r "$REPO"/dsh/skills/reactor-guidelines .dsh/skills/   # Reactor/WebFlux 项目
# 需要随仓库共享给协作者时，把对应的 .dsh/skills/<name>/ 提交进该项目
```

| Skill | 作用 |
| --- | --- |
| `racing-code` | 多模型同题并行（lane + git worktree）+ CR 评审闭环；起始模板是该 skill 的 `templates/racing-code.md`（bootstrap 复制到项目的 `docs/racing-code.md`，填项目配置实例化），默认流：需求澄清→技术设计把契约直接落源码→**契约冻结（显式用户关口，检查表 CF-1..CF-10）**→测试赛道与实现赛道并行→CR 子会话；需求澄清阶段触发 `grilling`。已装 guild 插件（`dsh-workspace-guild` / `dsh-session-guild`）时，需要人和模型合作的阶段优先用 `guild_publish_commission` 发布委托而不是开 subagent，lane/commit 仍是 subagent。含主会话契约所有权、lane 只读契约、角色/模块边界、独立测试；契约是概念、由模型判断，不维护契约文件清单；阶段名/模型/路径/模块边界不硬编码。契约冻结是否保留显式关口的取舍见该 skill §2.3 |
| `reactor-guidelines` | Reactor 响应式编码规范（Java / Spring WebFlux）：Mono/Flux 何时 `.cache()`、避免 `flatMap`（map/zipWith/then 替代）、Mono 参数跨层直传、`BomEnumModel.fillModel`、`boundedElastic` 调度 + 入口/网络边界两条 offload 硬规则、流程图驱动 Orchestrator、Mockito 未 stub 返回空流。移自 QuantTrade 0.4.x；示例类名（`GrindingOrder`、`BomEnumModel`、`quant-server` 守卫测试）是 QuantTrade 的，装到别的项目时在文件末尾追加「项目对应关系」一节做映射（guild-server-community 有先例），不要直接照抄类名 |

> 项目自己的流程差异直接改**项目里那份 skill 副本或 `docs/racing-code.md`**，不影响其它项目；
> reactor-guidelines 的类名/守卫测试同理，按项目改副本。

验证：新会话的 skill 目录应出现 `grilling`、`ui-ux-pro-max`、`dsh-plugin-work-in-test-checkout`（这三个是全局）；`racing-code`、`reactor-guidelines` 只在装了它的项目里出现。

### 2.3 插件调试用测试 checkout〔可选〕

调试/修改 DSH 插件、验证插件兼容性或做 HMR 验证时，**不要**在当前服务使用的生产 checkout 上直接操作；按本 skill 的规则在独立的测试 checkout 中做（skill 见 §2.1 的 `dsh-plugin-work-in-test-checkout`）。

先在 shell 中设置环境变量（未设置时使用下面的默认值；要长期生效可写进 shell 配置）：

```bash
export DSH_TEST_CHECKOUT="${DSH_TEST_CHECKOUT:-$HOME/deepseek-harness-test}"
export DSH_PROD_CHECKOUT="${DSH_PROD_CHECKOUT:-$HOME/deepseek-harness}"
export DSH_WEB_URL="${DSH_WEB_URL:-http://127.0.0.1:3080}"
```

| 变量 | 默认 | 用途 |
| --- | --- | --- |
| `DSH_TEST_CHECKOUT` | `$HOME/deepseek-harness-test` | 插件调试 / 兼容性验证用的独立测试 checkout（git worktree） |
| `DSH_PROD_CHECKOUT` | `$HOME/deepseek-harness` | 生产 checkout，当前 DSH 服务（默认 `$DSH_WEB_URL`，即 3080）由它运行；只读参考 |
| `DSH_WEB_URL` | `http://127.0.0.1:3080` | 当前生产 DSH Web 服务地址；用于确认服务状态，**不是**测试实例地址 |

准备独立测试 checkout（`<tag-or-branch>` 换成与被测 DSH 版本对应的 tag 或分支）：

```bash
git -C "$DSH_PROD_CHECKOUT" worktree add "$DSH_TEST_CHECKOUT" <tag-or-branch>
```

也可以使用已有的测试 worktree；先确认 `$DSH_TEST_CHECKOUT` 不是 `$DSH_PROD_CHECKOUT`。

规则（以 `dsh-plugin-work-in-test-checkout` skill 为准）：

- 所有插件调试、修改、依赖安装、构建、兼容性验证与 HMR 验证都在 `$DSH_TEST_CHECKOUT` 内进行，产物和改动不写进生产 checkout。
- 启动独立实例验证时，用 `DSH_HOME="$DSH_TEST_CHECKOUT/tmp/compat/<run-slug>/dsh-home"` 隔离 home，不要复用 `~/.dsh`。
- 独立实例必须使用**非生产端口**（不是 3080），空闲端口用 `--port` 指定；验证后停掉实例、释放端口并清理当次的 `tmp/compat/<run-slug>/`。
- 不改生产 checkout 与 `~/.dsh/profiles/*` 的配置，不向运行中的 3080 服务热注入、热加载或重启。
- `hmr.root` 只指向测试 checkout 中插件的 `lib/`（不要指向生产 checkout 的路径）。

### 2.4 临时脚本目录 `.script/`（项目默认约定）

AI 运行过程中创建的一次性临时脚本（分析、调试、数据解析、检查工具等）统一放在**项目根目录的 `.script/`**，不要散落到源码目录、仓库根或 `/tmp`。该目录**默认不纳入版本控制**：

- 仓库根 `.gitignore` 写入 `.script/`（本仓库已忽略）；新项目初始化时确保 `.gitignore` 含 `.script/`，并 `mkdir -p .script`。
- 不要把 `.script/` 里的脚本 `git add` / 提交；需要长期复用的脚本先与用户确认，再移到 `scripts/` 等正式位置。

## 3. LLM provider 配置〔可选〕⚠️

没有自定义 provider 时 DSH 仍可用 DeepSeek 账号登录；要接 OpenCode/Kilo 才需要本节。
写入 `~/.dsh/profiles/web/cordis.patch.yml`（追加为顶层行），或在 Settings → Models 里等价配置：

```yaml
- id: llm-pi-ai
  name: "@deepseek-ai/dsh-llm-pi-ai"
  config:
    providers:
      kilo:
        api: openai-completions
        baseURL: https://api.kilo.ai/api/gateway
        headers:
          x-api-key: FREE
        models:
          - id: openrouter/free
            contextWindow: 200000
          - id: kilo-auto/free
            contextWindow: 256000
      opencode-go:
        api: openai-completions
        baseURL: https://opencode.ai/zen/go/v1
        headers: null
        apiKeyEnv: OPENCODE_API_KEY
        models:
          - id: deepseek-v4.1-flash
          - id: mimo-v2.6-flash
          - id: mimo-v2.6-pro
          - id: glm-5.3-flash
          - id: qwen3.8-flash
          - id: longcat-2.5
          - id: hy4-flash
- id: subagent-model-selection-settings
  name: '@deepseek-ai/dsh-tool-subagent/model-selection-settings'
  config:
    enabled: true
    allowedModels:
      - { provider: opencode-go, model: mimo-v2.6-pro }
      - { provider: opencode-go, model: glm-5.3-flash }
      - { provider: opencode-go, model: deepseek-v4.1-flash }
      - { provider: kilo,       model: kilo-auto/free }
      - { provider: opencode-go, model: mimo-v2.6-flash }
      - { provider: opencode-go, model: qwen3.8-flash }
      - { provider: kilo,       model: openrouter/free }
```

- 环境变量 `OPENCODE_API_KEY` 必须在 DSH 进程环境中可读（shell export 或系统环境）。
- 配了 `opencode-go` 就**建议装可选插件 `dsh-opencode-session`**（§1.1）：会话请求没有
  `x-opencode-session` 头会 400 `MissingSessionID`。
- opencode-go 各模型未写 `contextWindow`；如需上下文溢出检测基准，可按
  [model-pricing.md](model-pricing.md) 补（均为 1M）。
- 模型价格/上下文基准见 [model-pricing.md](model-pricing.md)。

## 4. 其余 patch 偏好〔可选〕⚠️

本机 `cordis.patch.yml` 里除 §3 外的行，按需套用（**机器相关**的项换成本机值）：

| 行 id | 配置要点 | 备注 |
| --- | --- | --- |
| `ui-settings-general` | `welcomeNoticeVersion: 2026-09-28.1` | 隐藏欢迎提示版本 |
| `web` | `searchProvider: bing-free`、`fetchProvider: http` | 依赖 §1.1 的 bing 插件 |
| `hmr` | `root: [<guild lib 绝对路径>]` | **机器相关**：热重载自研插件源码；从 GitHub 安装（无本地源码）时**跳过本行** |
| `plugin-market` | `indexes: [https://awesome-dsh-plugin.com/index.json]` | Discover 索引源 |
| `locale` | `preference: zh` | 界面中文 |
| `permission` | 三个 preset（read-only / workspace-write / danger-full-access），`defaultPreset: read-only` | 权限预设 |
| `session-guild` | `peers`（发起端）/ `control`（接收端） | **机器相关**：跨机委托，模板与注意事项见 §4.1；不跨机就**不加**这一行 |

### 4.1 跨机委托（`session-guild`）⚠️

插件 0.1.0 起，一台机器可以把委托发布到另一台机器的 DSH：远端新建的仍是**普通会话**，
出现在远端侧栏里，人可以打开、插话、改权限；报告与产物路径通过发起端主动建立的 SSE 流
回来，远端不需要连回发起端。**配对就是配置**，没有配对命令，首次 publish 即验证联通。

两端都先按 §1.2 装好插件，再按角色在 `cordis.patch.yml` 追加 `session-guild` 行：

```yaml
# 发起端：peers 列出可发布的目标（可以有多个；一次发布只选一个）
- id: session-guild
  config:
    peers:
      - id: winbox                     # 必填；用作 workspace ref 前缀
        name: 渲染机                    # 显示名
        url: http://192.168.1.20:3080  # 远端 Web 根地址，不带结尾 /
        token: !!js process.env.GUILD_TOKEN_WINBOX
```

```yaml
# 接收端：开启控制路由（挂在远端 dsh web 上，端口就是 Web GUI 端口）
- id: session-guild
  config:
    control:
      enabled: true
      token: !!js process.env.GUILD_TOKEN_WINBOX  # 与发起端 peer.token 一致，≥16 字符
      nodeId: winbox                               # 默认 os.hostname()
      nodeName: 渲染机
      allowedPermissions: [read-only, workspace-write]  # 权限上限，可省
      allowedWorkspaces: [w-video]                       # 工作区白名单，可省
      # peers:                                            # 需要可归属/单独吊销的 token 时，
      #   - id: linux-box                                 # 把共享 token 换成每 peer 一条
      #     token: !!js process.env.GUILD_TOKEN_LINUX
```

- **单向只配一边**：A 只配 `peers`、B 只配 `control`，A→B 就能工作；反向 B→A 要 B 再配 `peers`。
- **接收端必须能被连到**：`dsh web --host <本机内网 IP>`（默认只监听 loopback，对端连不上），
  端口用该机器的 Web GUI 端口；控制路由只认 `Authorization: Bearer`，不依赖浏览器登录 cookie。
- **传输**：明文 HTTP 只用于受信 LAN/VPN（同网段可嗅探 token、委托正文、报告）；公网必须
  `--tls-cert/--tls-key` + `peers[].url` 写 `https://`，自签证书用 `peers[].caFile`。
- token 走环境变量（`GUILD_TOKEN_*`），别明文写进 profile；接收端 DSH 进程要能读到。
- 接收端的受理规则可写进该机器的 `guild-receive` skill（`~/.dsh/skills/guild-receive/SKILL.md`，
  模板见已安装包的 `docs/remote.md` §3）；不写也能收，只是没有项目级约束。
- **远端权限不继承发起端**：显式 `permission` 按接收端目录校验并被 `allowedPermissions` 封顶；
  省略时用接收端的 `defaultPermissionPreset`（默认 `read-only`）。
- 验证：`guild_list_workspaces` 并列本机与远端工作区（远端项带 `peer`/`peerName`/`ref`），
  `guild_publish_quest` 的 `workspace` 写 `<peerId>/<workspaceId>`。

## 5. 验证清单

1. `plugin_manager` `list_bundles` → §1 必装的 9 个（6 个 npm + 3 个 GitHub 安装：fork 的 t3 picker + 2 个自研）均 `installed: true`；
   可选的 `dsh-opencode-session` / `dsh-lsp-java` 按 §1.1 条件决定是否安装；选了 Java 跳转时用
   `npm ls -g dsh-lsp-java` 验证 0.0.6（它不是 bundle，不在 `list_bundles` 中）
2. `dsh_button` `list` → 右侧 `继续`、`给方案`、`再review`、`push`，左侧 `SPELLS` 菜单含 6 项（与 §1.3 / `dsh/button/buttons.json` 一致）
3. 配了跨机（§4.1）时：`guild_list_workspaces` 的 `peers[]` 无 `ok: false`，远端项带 `ref`；
   `guild_publish_quest` 能按 `<peerId>/<workspaceId>` 发布
4. `ls ~/.dsh/skills/` → `grilling`、`ui-ux-pro-max`、`dsh-plugin-work-in-test-checkout` 存在；`racing-code`、`reactor-guidelines` 只在**装了它们的项目**里出现
   （检查该项目的 `.dsh/skills/racing-code/`、`.dsh/skills/reactor-guidelines/`），全局没有是对的
5. 配了 §2.3 时：`echo "$DSH_TEST_CHECKOUT"` 指向独立测试 checkout（不是生产 checkout），且生产 checkout 与 3080 服务未被改动（`git -C "$DSH_PROD_CHECKOUT" status --short` 无本任务改动、`$DSH_WEB_URL` 仍正常响应）
6. `list_subagent_models` → kilo 2 条 + opencode-go 5 条授权路由（配了 §3 才有）
7. `bash "$REPO"/scripts/probe-model.sh` → 全部 `OK`（配了 §3 才跑）
8. 新开一个会话确认插件与 skill 生效（已有会话保持旧 revision）

## 6. 与本仓库的对应关系

| 步骤 | 仓库来源 |
| --- | --- |
| §1 插件清单 | 本手册（即事实源；版本变更时改这里） |
| §1.3 dsh-button 配置 | `dsh/button/buttons.json`（写入 `~/.dsh/dsh-button/buttons.json`） |
| §2 skills | `dsh/skills/` |
| §2.1 `dsh-plugin-work-in-test-checkout` / §2.3 测试 checkout 环境变量 | `dsh/skills/dsh-plugin-work-in-test-checkout/`（本项目维护）；变量默认值与隔离实例规则见该 skill |
| §2.4 临时脚本目录 `.script/` | 本手册；本仓库 `.gitignore` 忽略 `.script/` |
| §3 LLM 配置 | 本手册 + `docs/model-pricing.md`（价格/上下文） |
| §4.1 跨机委托 | 本手册；协议与安全细节见插件包的 `docs/remote.md` |
| §5 探测工具 | `scripts/probe-model.sh`（用法见 `--help`） |
| worktree 目录初始化 | `scripts/init-worktrees.sh`（用法见 `--help`） |
