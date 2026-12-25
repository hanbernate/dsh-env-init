# dsh-env-init

DSH 与项目的环境初始化仓库：装哪些 skill、有哪些与项目无关的通用脚本。
目标是"换一台机器、开一个新项目，照这个仓库就能恢复需要的部分"。

## 项目内容全览

### Skills（`dsh/skills/`）

| Skill | 安装位置 | 来源 | 做什么 |
| --- | --- | --- | --- |
| [`grilling`](dsh/skills/grilling/SKILL.md) | **全局**（`~/.dsh/skills/`） | [mattpocock/skills](https://github.com/mattpocock/skills) | **业务需求澄清**：设计树 + 轮次前沿批量提问、每题带推荐答案，拷问到共同理解；事实自己查、只把决策交给用户。racing-code 的需求澄清阶段会触发它 |
| [`ui-ux-pro-max`](dsh/skills/ui-ux-pro-max/SKILL.md) | **全局**（`~/.dsh/skills/`） | [nextlevelbuilder/ui-ux-pro-max-skill](https://github.com/nextlevelbuilder/ui-ux-pro-max-skill)（MIT，已 vendor 含 LICENSE） | **UI/视觉设计决策**：79 种风格、192 套产品配色与推理画像、74 组字体、119 条 UX 规则、25 种图表、22 种技术栈，附 CSV 数据与 `scripts/search.py` 检索（需 `python3`）。做界面选型、配色、排版、图表前查它，避免凭感觉拍风格 |
| [`dsh-plugin-work-in-test-checkout`](dsh/skills/dsh-plugin-work-in-test-checkout/SKILL.md) | **全局**（`~/.dsh/skills/`） | 本项目维护 | **插件调试 / 兼容性验证**：使用独立测试 checkout（`DSH_TEST_CHECKOUT`，默认 `$HOME/deepseek-harness-test`），生产 checkout（`DSH_PROD_CHECKOUT`，默认 `$HOME/deepseek-harness`）只读参考；隔离 `DSH_HOME`、使用非生产端口启动实例，不改生产 checkout/profile、不向运行中的 3080 服务热注入/热加载/重启，`hmr.root` 只指向测试 checkout 中插件的 `lib/` |
| [`racing-code`](dsh/skills/racing-code/SKILL.md) | **项目级**（`<项目根>/.dsh/skills/`，按需） | 本项目维护 | 多模型同题并行（lane + git worktree 隔离）+ CR 评审闭环。默认模板：需求澄清（含工作空间）→ 技术设计并**把契约直接落源码** → **契约冻结（显式用户关口）** → **测试赛道与实现赛道并行**（测试由独立 subagent 写，互不参考）→ CR 与用户意见合并为同一子会话节点 → 回边复用原会话；已装 `dsh-workspace-guild` / `dsh-session-guild` 插件时，需要人和模型合作的阶段优先发布委托（`guild_publish_commission`）而不是开 subagent，lane/commit 仍是 subagent。含契约范围/主会话所有权/冻结检查表 CF-1..CF-10/lane 只读契约/角色与模块边界/独立测试/简单-复杂分流；契约是概念、由模型判断，不维护契约文件清单；起始文件 [`templates/racing-code.md`](dsh/skills/racing-code/templates/racing-code.md)，bootstrap 时填项目配置实例化（阶段名、模型、路径、模块边界均不硬编码）。**不是默认 skill**——每个项目开发流程不同，只在要走 racing 流程的项目里装 |
| [`reactor-guidelines`](dsh/skills/reactor-guidelines/SKILL.md) | **项目级**（`<项目根>/.dsh/skills/`，按需） | 移自 QuantTrade 0.4.x | **Reactor 响应式编码规范**（Java / Spring WebFlux）：Mono/Flux 何时加 `.cache()`、避免 `flatMap`（用 map/zipWith/then 替代）、Mono 参数跨层直传、`BomEnumModel.fillModel`、`boundedElastic` 调度与入口/网络边界两条 offload 硬规则、流程图驱动 Orchestrator、Mockito 未 stub 返回空流。**不是默认 skill**——只在 Reactor/WebFlux 项目里装，示例类名按项目对应关系替换 |

```bash
# 全局 skill
cp -r dsh/skills/grilling ~/.dsh/skills/
cp -r dsh/skills/ui-ux-pro-max ~/.dsh/skills/
cp -r dsh/skills/dsh-plugin-work-in-test-checkout ~/.dsh/skills/

# 项目级 skill（按项目按需）：在目标项目根执行
mkdir -p .dsh/skills
cp -r <repo>/dsh/skills/racing-code .dsh/skills/          # 走 racing 流程的项目
cp -r <repo>/dsh/skills/reactor-guidelines .dsh/skills/   # Reactor/WebFlux 项目
```

### dsh-button 配置（`dsh/button/`）

| 文件 | 做什么 |
| --- | --- |
| [`buttons.json`](dsh/button/buttons.json) | 输入框快捷按钮配置：右侧发送 `继续` + `给方案` + `再review`（「再列一下所有改动，我再review一次」）+ `push`，左侧折叠菜单 `SPELLS`（6 条 xQc 风格提示词：`PROOF` / `NO OVERCOOK` / `LET IT COOK` / `YAP TO SPEC` / `REVIEW ONLY` / `HAND OFF`）。初始化时写入 `~/.dsh/dsh-button/buttons.json`，详见 [docs/dsh-init.md](docs/dsh-init.md) §1.3 |

### 通用脚本（`scripts/`）

| 脚本 | 做什么 |
| --- | --- |
| [`init-worktrees.sh`](scripts/init-worktrees.sh) | 初始化 git worktree 目录布局（`.bare` + `worktrees/<分支>`）。支持 URL/本地仓库、`目录名:分支名`、`--add` 追加、幂等 |
| [`probe-model.sh`](scripts/probe-model.sh) | 探测任意 LLM provider 的模型可用性：读 DSH settings 的 `llm-pi-ai.providers` 全量/按 provider/按模型探测，或 `--base-url` 探任意 OpenAI 兼容端点。key 自动从环境变量或运行中 dsh 进程解析；支持 provider `headers`（`{{session}}` 替换），opencode.ai 端点自动注入 `x-opencode-session` |
| [`dsh-pair.sh`](scripts/dsh-pair.sh) | 在运行 DSH 的同一台机器/同一用户下列出、批准、拒绝 DSH 设备配对请求（纯 Bash）：交互 REPL（`list` / `allow <编号\|码>` / `deny <编号\|码>` / `quit`）或一次性 `list\|allow\|deny`。编号取自最近一次 `list`（如 `allow 1`），有新请求时重新 `list` 刷新。用 `~/.dsh/.credentials.yaml` 自签 v1 Cookie，无需 token；依赖系统自带的 bash/curl/openssl/awk/sed，不需要 node 或 jq。`DSH_BASE` / `DSH_HOME` 可覆盖默认值。退出码 0 成功、1 编号/码不存在、过期或不可用、2 用法错误 |

**用法以脚本自身为准**：`scripts/<name>.sh --help`（即脚本文档头注释），README 不重复维护，避免两边不一致。

### 项目约定（`.script/`）

AI 运行期间创建的一次性临时脚本统一放项目根目录的 `.script/`，默认不纳入版本控制。本仓库已用 `.gitignore` 忽略 `.script/`；新项目初始化时也要把 `.script/` 加入该项目的 `.gitignore`。详见 [docs/dsh-init.md](docs/dsh-init.md) §2.4。

### 文档

| 文档 | 做什么 |
| --- | --- |
| [README.md](README.md) | 本文档：内容全览 |
| [docs/dsh-init.md](docs/dsh-init.md) | **DSH 初始化手册**：第三方插件清单（含跨机委托 `dsh-session-guild`）、skills、LLM 配置、patch 偏好、验证清单——新机器交给 DSH 执行即可 |
| [docs/model-pricing.md](docs/model-pricing.md) | 当前 DSH 在用的 9 个模型价格与上下文（opencode-go / opencode 免费档 / kilo，以 models.dev 为准） |

## 新机器初始化

装好 DSH 并 clone 本仓库后，**让 DSH 读取 [docs/dsh-init.md](docs/dsh-init.md) 并按其执行**：
装第三方插件 → 装 skills → （可选）项目级 skill（racing-code / reactor-guidelines）→ （可选）LLM provider 与 patch 偏好 → 按手册 §5 验证。
手册即事实源（插件清单、版本、配置块都在里面），本 README 不重复维护。
