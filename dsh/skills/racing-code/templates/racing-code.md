---
# == racing-code 项目流程模板 ==
# bootstrap 时复制到 <项目根>/docs/racing-code.md，再按项目实际情况填写。
# 键名与语义见 racing-code skill §1；带 <...> 的都要替换。
# 阶段 id、lane 数、模型路由、路径、模块边界都是起始值：按用户确认改写，本模板不绑定任何项目。
maxLanes: 4
maxReviewRounds: 2
maxStageRepeats: 3
workBranch: <workBranch>
# laneDir: .worktrees        # 或 branch（目录即分支名，见 skill §5）
# 路由：provider/model → 聚焦执行走 subagent；需要人和模型合作且已装 guild 插件时发布委托（skill §4）
#       subsession → guild 委托；session → 当前会话
models:
  clarify: session
  design: session
  write-tests: auto          # 独立 lane，路由运行时解析
  implement-a: session       # bootstrap 时由用户逐个选中真实路由
  implement-b: session
  cr: subsession
  commit: session
---

# 开发流程（<项目名>）

## 项目配置

> 本段不自动进入子会话上下文：主会话委派时必须把本次相关的配置、冻结基线与自检命令带进 brief。

| 项 | 值 |
| --- | --- |
| 流程工作分支 / 运行时 worktree | `<workBranch>` / `<运行时 worktree 绝对路径>` |
| lane worktree 根（默认见 skill §5） | `<lane 根目录>` |
| 涉及工作区 / 模块 | `<workspace-a>`、`<module-b>`、… |
| 契约阶段 | `<契约阶段 id，默认 design>` |
| 契约冻结 | 显式用户关口（默认）；若折叠进契约阶段，写清替代确认方式并满足 skill §2.3 |
| 相关项目 skill / 事实源文档 | `.dsh/skills/<skill>/`、`<docs/...>` |
| 构建 / 类型检查 / 自检命令 | `<command 1>`、`<command 2>` |
| 沙箱/权限注意 | `<例如：跑构建前需 full-access，不绕过沙箱>` |

#### 契约识别

契约是一种概念，由模型在契约阶段按“是否定义了方法的入参/返回、跨边界类型或接口约定”识别；
**不维护契约文件清单或落点表**。项目配置只记录工作区/模块、角色专属模块、校验与错误映射约定等事实。

#### 角色与模块边界（只写本项目的事实）

- `<角色 or 场景>` 的专属模块：`<目录/包>`；不得进入 `<共享 API/公共包/对外接口>`。
- 校验机制：`<声明式校验机制与入口>`；错误映射：`<错误码/状态映射位置>`。

## 流程图

```mermaid
flowchart TD
  %% entry: clarify
  clarify["需求澄清<br/>确认需求 + 涉及哪些工作空间"] --> design["技术设计<br/>契约直接落源码"]
  design --> freeze(["契约冻结<br/>用户按 diff 确认"])
  freeze -- "冻结：按基线开赛" --> race{{"契约冻结后并行：测试 + 各实现 lane"}}
  freeze -- "退回设计" --> design
  race --> write-tests["写测试<br/>独立测试 lane"]
  race --> implement-a["实现 A"]
  race --> implement-b["实现 B"]
  write-tests --> cr["CR 评审<br/>子会话：评审 + 用户意见"]
  implement-a --> cr
  implement-b --> cr
  cr -- "完善约束" --> clarify
  cr -- "否：按反馈修订" --> race
  cr -- "是：提交" --> commit["提交"]
```

## 契约冻结记录

每次冻结/重新冻结追加一行；`freeze-base` 是 lane 与测试 lane 的建分支基线。

| 轮次 | 时间 | base ref/sha | 用户裁决（原文/摘要） | 后续同步 |
| --- | --- | --- | --- | --- |
| <1> | <date> | <sha> | <冻结 / 退回及意见> | <通知了哪些 lane、同步到哪个 sha> |

## 阶段说明

### clarify
逐条确认需求，明确本次改动涉及**哪些工作区/模块**；产出需求清单、可判定的验收标准、工作区清单。
需求有歧义先过 `grilling`（设计树 + 轮次前沿、每题带推荐答案、事实自查，只把决策交给用户）；
需要用户拍板的问题由承接该阶段的会话发起 `ask_user_question`（阶段在 guild 委托会话内就问，
主会话不重复问；流程图另有用户关口时按关口节点处理）。不得把未确认的假设写成验收标准。

### design
对每个涉及的工作区做技术设计，并按本 skill §2.1 的范围把**契约直接落为源码**的接口与类型定义
（入参/返回、跨边界类型、错误与模块边界，不含具体实现；不是 Markdown 设计稿），
在 base/<workBranch> 上编译/类型检查通过；不写测试，不把契约留给测试或实现 lane。
契约确定后测试与实现应能针对同一份契约并行、不交叉改代码。核对 skill §2.4 的 CF-1 至 CF-10，
产出检查表证据与候选冻结基线（base sha），
交给用户按可点击 diff 审阅并裁决冻结。用户未确认前不开赛；发现契约缺口就停在设计阶段修。

### write-tests
独立 lane，与各实现 lane 并行，从**冻结基线**建 worktree/分支；只按契约写测试，不读实现、不猜实现；
不修改生产代码/接口/契约，发现契约缺口或接口与测试冲突时停下报告。测试本身的问题由本 lane 修。
提示词写死 worktree 绝对路径，bash 一律 `cd <worktree> && …`。它是 CR 的独立验证基准。

### implement-a
从**冻结基线**建 worktree/分支，只按契约实现；第一轮不写测试、不依赖测试；不修改契约。
发现契约缺口、矛盾或需要新接口时停下报告，不自行补 DTO/接口/schema/错误码/校验规则。
产出 diff + 自测说明（构建 + 项目自检命令）。CR 未通过回边重跑时，按反馈与上一轮测试在原 worktree
修到绿，不改测试。不读其它 lane 的 worktree/分支/实现。

### implement-b
同 implement-a。

### cr
在 CR 子会话内按 skill §6 顺序评审全部 lane：先冻结验收清单，再用模型判断每个 lane 是否新增/改变
契约（不查文件清单；有主会话重新冻结记录才例外），把测试 lane 的测试带进实现 lane 跑（只带测试，不改实现），
做基线审计、共有模式、自述核对与分诊；在**同一个子会话**里把材料发给用户并收人工意见与裁决
（完善约束 / 按反馈修订 / 提交）。每条结论带证据；胜者由用户确认。CR 子会话默认 read-only，
需要写盘/跑构建时在该子会话内请求放权。

### commit
只有用户在 CR 子会话裁决「提交」才进入；胜者与提交由用户确认，AI 不自定胜负。委派 subagent 执行，
主会话只发任务、收回报、核对结果，不自己动 git 提交。将胜者分支、契约改动与测试合入 `<workBranch>`，
提交前确认工作区干净；提交信息带轮次/来源。保留分支，清理已收口 lane 的 worktree 用
`git worktree remove`，**不许 `git branch -D`**。

<!-- bootstrap 之后把本注释与所有 <...> 占位替换为项目实际值。 -->
