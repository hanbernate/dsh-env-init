---
name: dsh-plugin-work-in-test-checkout
description: 调试、修改 DSH 插件或测试插件兼容性时使用；不要直接在本机正在运行的 DSH 服务（`$DSH_PROD_CHECKOUT`，默认 $HOME/deepseek-harness，Web GUI 端口 3080）上应用，而是在独立 worktree `$DSH_TEST_CHECKOUT`（默认 $HOME/deepseek-harness-test）中构建、启动独立实例并验证；单次测试报告只写在测试 checkout 的 tmp/ 下、不长期保留。
---

# 插件调试 / 兼容性测试放在 deepseek-harness-test

当任务涉及**调试插件、修改插件代码、或测试插件兼容性**时，禁止在承载当前会话服务的生产 checkout 上直接动手；一律到独立的测试 checkout 中做，验证通过并经用户确认后，才考虑合回。

## 环境变量

开始前先解析（未设置时用默认值；后续命令都按这个路径）：

```bash
export DSH_TEST_CHECKOUT="${DSH_TEST_CHECKOUT:-$HOME/deepseek-harness-test}"
export DSH_PROD_CHECKOUT="${DSH_PROD_CHECKOUT:-$HOME/deepseek-harness}"
```

| 变量 | 默认 | 用途 |
| --- | --- | --- |
| `DSH_TEST_CHECKOUT` | `$HOME/deepseek-harness-test` | 插件调试 / 兼容性验证用的独立 checkout（worktree）；本 skill 中所有“测试 checkout”路径都指它 |
| `DSH_PROD_CHECKOUT` | `$HOME/deepseek-harness` | 生产 checkout，当前 DSH 服务由它运行；只读参考 |

这两个变量由 `dsh-env-init` 的可选初始化（`docs/dsh-init.md` §2.3）设置；未设置时使用上面的默认值。临时产物始终放在 `$DSH_TEST_CHECKOUT/tmp/`。

## 两个目录的角色

| 路径 | 角色 | 本规则下的用法 |
| --- | --- | --- |
| `$DSH_PROD_CHECKOUT` | 生产 checkout，当前 DSH 服务（`dsh web`，默认 `127.0.0.1:3080`）由它运行 | **只读参考**。不改代码、不装插件、不热加载、不重启 |
| `$DSH_TEST_CHECKOUT` | 独立 git worktree（`.git` 指向主仓库的 worktree 元数据） | 插件的调试、修改、构建、兼容性验证全部在这里做 |
| `$DSH_TEST_CHECKOUT/tmp/` | 单次验证的一次性产物（报告、证据、日志、隔离 home/store） | 验证期间使用，结束即删；已在 checkout 的 `.gitignore` 中 |

## 核心规则

1. **插件工作只在测试 checkout 内进行。** 新增/修改的插件源码、依赖安装、构建产物、profile 配置，都落在 `$DSH_TEST_CHECKOUT` 及其隔离目录里，不写进生产 checkout。

2. **不要碰正在运行的服务。** 具体包括：
   - 不修改 `$DSH_PROD_CHECKOUT` 下的插件源码、`node_modules`、`cordis.patch.yml`、profile 配置；
   - 不向当前 DSH Web 服务（默认 `127.0.0.1:3080`）的进程做插件热注入、热重载；
   - 不重启、不 kill 当前 `dsh web` 进程；
   - 不把实验插件装进当前服务正在使用的 `~/.dsh/profiles/*`。

3. **启动独立实例验证。** 在测试 checkout 中启动一个与生产服务互不干扰的实例：
   - 端口用 `--port` 指定为**非生产端口**（默认 3080）的空闲端口；
   - 用 `DSH_HOME=<隔离目录>` 指向测试专用 home（例如 `$DSH_TEST_CHECKOUT/tmp/compat/<run-slug>/dsh-home`），不要复用当前服务的 `~/.dsh`；
   - 插件装到该隔离 home 的 profile 中，例如 `dsh plugin --profile <name> add <package>`；具体启动命令以测试 checkout 自身为准（其 `package.json` / `AGENTS.md` 是权威）。
   - 通过该独立实例的 URL 或自动化测试来验证功能与兼容性。

4. **改动默认留在测试 checkout。** 验证完成后，改动和实验配置保持在测试目录及其隔离 home 中；只有用户确认兼容性、并明确要求合并时，才把补丁带回生产 checkout。

5. **保护 worktree。** 它是主仓库的 git worktree，不要删除目录、不要 reset / checkout 破坏现场、不要执行其它销毁性 git 操作；需要留痕时就地提交到测试工作区。

6. **单次测试报告只写 `tmp/`，不长期保留。** 每次兼容性验证都把产物落在一个按次命名的临时目录里：

   ```
   $DSH_TEST_CHECKOUT/tmp/compat/<run-slug>/
     REPORT.md     # 当次报告：被测插件/宿主版本、环境、结论、失败项
     evidence/     # 路由/契约/客户端等证据
     logs/         # install / boot / 实例日志
     dsh-home/     # 隔离 DSH_HOME（含 profile）
     store/        # 隔离 pnpm/npm store（如需要）
   ```

   `<run-slug>` 建议带插件名与时间，例如 `dsh-save-button-0.2.2-rc3-20261115-1230`。

   - **不要**写进 `.compat/`、插件仓库目录或生产 checkout；测试 checkout 下也不再新建 `.compat/` 作为证据库（`.compat/` 只应存在于历史遗留中，见到就清理）。
   - 这些是**一次性产物**：验证结束、或结论已经沉淀到插件仓库的正式文档后，**立即删除整个 `<run-slug>` 目录**，不攒着长期保留、不提交到 git。
   - 长期只保留**结论**：版本/能力矩阵、适配器差异、已知宿主问题，写进插件仓库的正式文档（如 `COMPATIBILITY.md`、`docs/compatibility.md`），且不要引用 `tmp/` 下的临时路径。
   - 需要复现的一次性脚本放 `<测试 checkout>/.script/<run-slug>/`，与 `tmp/` 一起清理（另见 `temporary-scripts-in-dot-script`）；要长期复用的脚本先与用户确认，再移到正式位置。
   - 收尾时停掉本次启动的独立实例、释放端口。

## 兜底与例外

- **测试 checkout 不可用就停下问用户。** 若 `$DSH_TEST_CHECKOUT` 不存在、依赖未安装或构建失败，先向用户报告并询问，**不要**退回到生产 checkout 直接试。
- **用户明确要求在线上修复时**（例如当前服务本身出故障），可以按用户指示在生产 checkout 操作，但要先说明影响面（尤其是需要重启 3080 服务），并且不做与故障无关的插件实验。
- 单纯**阅读**生产 checkout 的代码、日志、配置来定位问题，不受此规则限制。

## 检查清单

- [ ] 插件的修改/安装/构建是否都发生在 `$DSH_TEST_CHECKOUT`？
- [ ] 是否启动了独立实例（非 3080 端口、隔离 `DSH_HOME`）来验证？
- [ ] 是否没有改动生产 checkout 的源码、`node_modules`、profile 配置？
- [ ] 是否没有重启/热加载/注入当前运行中的 DSH 服务？
- [ ] 未获用户确认前，是否没有把实验改动合回生产 checkout？
- [ ] 报告/证据/日志是否都写在 `$DSH_TEST_CHECKOUT/tmp/compat/<run-slug>/`，而不是 `.compat/`、插件仓库或生产 checkout？
- [ ] 验证结束后是否删掉了 `tmp/compat/<run-slug>/`、`.script/<run-slug>/`，并停掉了隔离实例？
- [ ] 正式文档里的结论是否不依赖 `tmp/` 下的临时路径？
- [ ] 测试 worktree 与原 worktree 是否都保持可用、未被误删或破坏？
