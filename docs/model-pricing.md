# 模型价格

只记录**当前 DSH 正在使用的模型**（opencode-go 7 个 + kilo 2 个，共 9 个）。不写未配置的模型。

单位：**USD / 百万 tokens**（输入 / 输出 / 缓存命中读取）；上下文为窗口大小。
采集时间：**2026-11-17**（`hy4-flash` 行于 **2026-12-12** 更新；**2026-12-16** 全表按 opencode-go `/models` 重采，`longcat-2.5-free` 下线、`deepseek-v4.1-flash` 降价）；价格会变，以来源为准。

## opencode-go（`opencode.ai/zen/go/v1`，7 个模型）

> **价格以 [models.dev](https://models.dev) 的 `opencode` 条目为准**（下表"来源"列无特殊说明即此）。

| 模型 | 输入 | 输出 | 缓存读取 | 上下文 | 备注 |
| --- | --- | --- | --- | --- | --- |
| `deepseek-v4.1-flash` | 0.15 | 0.60 | 0.003 | 1M | 2026-12-16 由 0.30/1.20 降至此价；另有 `deepseek-v4.1-flash-fast`（0.30/1.20，高峰时段 2× 加价），未配置 |
| `glm-5.3-flash` | 0.15 | 0.50 | 0.03 | 1M | |
| `qwen3.8-flash` | 0.15 | 0.47 | 0.016 | 1M | 缓存写入 0.20 |
| `mimo-v2.6-flash` | 0.14 | 0.28 | 0.0028 | 1M | |
| `mimo-v2.6-pro` | 0.435 | 0.87 | 0.0036 | 1M | |
| `hy4-flash` | 0.07 | 0.281 | 0.003 | 1M | 原 `hy4-flash-free`（免费）2026-12-12 改名并转为付费；价格取自 opencode-go `/models` |
| `longcat-2.5` | 0.30 | 1.20 | 0.006 | 1M | 原免费档 `longcat-2.5-free` 2026-12-16 已从 `zen/v1` 与 `zen/go/v1` 同时下线，只剩付费版；价格取自 opencode-go `/models` |

> 原「opencode 免费档（`zen/v1`）」一节已删：`longcat-2.5-free` 下线后 DSH 不再配置任何免费档模型。

## kilo（`api.kilo.ai`，2 个模型）

| 模型 | 输入 | 输出 | 缓存读取 | 上下文 | 备注 |
| --- | --- | --- | --- | --- | --- |
| `openrouter/free` | 0 | 0 | 0 | 200K | 免费路由，一般有限速/每日额度 |
| `kilo-auto/free` | 0 | 0 | 0 | 256K | Kilo 自动路由免费档 |

## 计价说明

- **缓存命中**：prompt cache 命中部分按缓存读取价计（通常为输入价的 2%–20%）。
- **输出**：含 reasoning（思考）tokens，按输出价计。
- 免费档通常伴随限速、每日额度。
- 同一模型在不同网关的价格差异可以很大；带 * 的行是厂商直连价，opencode-go 订阅内的实际成本
  可能不同（zen/go 为订阅制端点）。

## 来源

- 模型清单：运行中 DSH 的配置（2026-11-17）
- 价格与上下文：[models.dev](https://models.dev) API 的 `opencode` / `kilo` / `xiaomi` 条目（2026-11-17 抓取）
- `hy4-flash`：opencode-go `GET /models`（2026-12-12 抓取；同日 `hy4-flash-free` 已从网关模型列表移除）
- opencode-go 全部 7 个模型：`GET https://opencode.ai/zen/go/v1/models`（2026-12-16 抓取）；`longcat-2.5-free` 下线亦经 `GET https://opencode.ai/zen/v1/models` 确认（2026-12-16）
