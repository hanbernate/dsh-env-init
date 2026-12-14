---
name: reactor-guidelines
description: Reactor 响应式编程规范（Java / Spring WebFlux）：Mono/Flux 缓存、避免 flatMap、Mono 参数跨层传递、BomEnumModel、调度器与入口/网络边界 offload、流程图驱动 Orchestrator、测试替身默认值等可操作编码细则。示例类名来自 QuantTrade，按项目实际类名对应套用；分层架构见项目自己的架构文档。
---

# Reactor 响应式编程规范

> 来源：移自 QuantTrade 0.4.x 的 `.agents/skills/reactor-guidelines`。文中 `GrindingOrder`、
> `BomEnumModel`、`quant-server` 守卫测试等是 QuantTrade 的类与模块名，用到别的项目时按对应关系
> 替换（参考 guild-server-community 的做法：在本文件末尾追加「项目对应关系」一节），不要直接照抄类名。

## 1. Mono/Flux 返回值须 cache 规范

### 规则
`.cache()` 的作用是避免同一 Mono/Flux 被多次订阅时重复执行；是否添加取决于「重复执行是否被需要」，而不是按读写一刀切：

- **不需要重复执行**（本系统大多数写操作：落库、撮合、状态变更；以及结果稳定的查询）→ 应加 `.cache()`，确保同一实例只执行一次；
- **需要重复执行**（每次订阅都必须重新读当前状态的快照类查询，如回测 `getPendingOrders`）→ 不加 `.cache()`；
- 判断标准是「重复执行会怎样、是否需要」，拿不准时按「不需要重复执行」处理并加 cache；
- `cache()` 按 **Mono/Flux 实例**生效：每次调用新建的实例不会跨调用复用缓存（不会把当日快照冻结到下一个交易日，只有同一实例内多次订阅才复用）。

### 原因
- 同一个 Mono/Flux 可能被多次订阅（如在编排中被多个后续操作使用）
- 未缓存时每次订阅都会重新执行数据库查询或业务逻辑
- `cache()` 将结果缓存到内存，后续订阅直接从缓存获取

### Repository 层 cache 示例
```java
@Repository
public class GrindingOrderRepository extends AbstractBomDao<GrindingOrder> {
    public Mono<GrindingOrder> findById(Mono<Bom> bomPublisher, Mono<Long> idPublisher) {
        Mono<GrindingOrder> result = bomPublisher.zipWith(idPublisher).map(t -> {
            String sql = getSelectSql(t.getT1()) + " WHERE id = ?";
            Optional<GrindingOrder> r = findOne(sql, new Map.Entry[]{...}, rowMapper);
            return r.orElse(null);
        });
        return result.cache();
    }
}
```

### Orchestrator 层 cache 示例
```java
@Component
public class WriteOrderOrchestrator {
    Mono<GrindingOrder> beforeOrder = orderRepo.findById(idPublisher)
        .doOnNext(o -> transitionService.requireTransition(o, target))
        .cache();

    Mono<GrindingOrderLog> savedLog = insertLog(operatorIdPublisher, beforeOrder).cache();

    Mono<Void> action = orderRepo.updateStatus(
        savedLog.map(GrindingOrderLog::getOrderId),
        Mono.just(target.getCode()),
        onError(savedLog));

    Mono<GrindingOrder> afterOrder = orderRepo.findById(action.then(idPublisher)).cache();
}
```

### cache 时机
1. **Repository 方法返回值**：不需要重复执行（大多数写操作、结果稳定的查询）→ 加 `.cache()`；需要每次订阅都读最新状态的快照查询 → 不加
2. **Orchestrator 编排步骤**：被多次使用的 Mono 需 `.cache()`
3. **BomEnumModel.fillModel**：内部已处理，无需额外 cache

## 2. 避免使用 flatMap，优先使用 map/zipWith/then

### 规则
避免在 `Mono` 上直接调用 `.flatMap(fn)`。改用以下替代方案：

| 场景 | ❌ 不推荐 | ✅ 推荐 |
|------|----------|--------|
| 同步转换 | `.flatMap(v -> Mono.just(transform(v)))` | `.map(v -> transform(v))` |
| 组合多个 Mono | `.flatMap(a -> otherMono.map(b -> result))` | `.zipWith(otherMono, (a, b) -> result)` |
| 异步后续操作 | `.flatMap(v -> anotherMono)` | `.then(anotherMono)` |
| 忽略前值 | `.flatMap(v -> mono)` | `.then(mono)` |

### flatMap 例外
- `Mono.flatMapMany` 在需要将 Mono 展开为 Flux 时可以使用
- `Flux.concatMap` 在需要逐个异步转换元素时可作为 `Flux.flatMap` 的替代
- `Flux.flatMap` 仅在明确需要并发展开（不保证顺序）时使用

## 3. 避免 flatMap + Mono.just 拆包再包装

### 规则
当方法参数已经是 `Mono<T>` 类型时，直接传递，不要用 `flatMap` 拆出 `T` 再 `Mono.just()` 包装。

### 示例
```java
// ❌ 不推荐
Mono<Long> strategyId = ...;
models.put("netValues", strategyId.flatMap(id ->
    netValueQueryOrchestrator.query(Mono.just(id), start, end)));

// ✅ 推荐
models.put("netValues", netValueQueryOrchestrator.query(strategyId, start, end));
```

## 4. Context 跨层传递规范

### Repository 层接收 Mono 参数
```java
public Mono<GrindingOrder> findById(Mono<Bom> bomPublisher, Mono<Long> idPublisher) {
    Mono<GrindingOrder> result = bomPublisher.zipWith(idPublisher).map(t -> {
        String sql = getSelectSql(t.getT1()) + " WHERE id = ?";
        Optional<GrindingOrder> r = findOne(sql, new Map.Entry[]{...}, rowMapper);
        return r.orElse(null);
    });
    return result.cache();
}
```

### Orchestrator 层编排
```java
Mono<GrindingOrder> beforeOrder = orderRepo.findById(idPublisher)
    .doOnNext(o -> transitionService.requireTransition(o, target))
    .cache();

Mono<GrindingOrderLog> savedLog = operatorIdPublisher.zipWith(beforeOrder,
    (operatorId, order) -> logService.createLog(order, operatorId));

Mono<Void> action = orderRepo.updateStatus(
    savedLog.map(GrindingOrderLog::getOrderId),
    Mono.just(target.getCode()),
    onError(savedLog));

Mono<GrindingOrder> afterOrder = orderRepo.findById(action.then(idPublisher));
```

## 5. BomEnumModel 响应式规范
```java
// Orchestrator 返回 BomEnumModel，由 Controller 处理响应式转换
public BomEnumModel<OrderModelFieldEnum> oneOrder(Mono<Bom> modelBom, Mono<Long> orderId) {
    BomEnumModel<OrderModelFieldEnum> models = new BomEnumModel<>();
    models.fillModel(OrderModelFieldEnum.ORDER, modelBom, b -> orderRepo.findById(b, orderId));
    models.fillModel(OrderModelFieldEnum.ORDER_LOG, modelBom, b -> orderLogRepo.findByOrderId(b, orderId));
    return models;
}
```

## 6. JsonBomMapper 使用位置（澄清）
`JsonBomMapper` **允许在入口层（Controller）使用**——当前实现的 `QueryController` 正在此处调用 `jsonBomMapper.map(...)`，这是合法且被推荐的方式。docs/quant-agent-architecture.md §3 仅强调 Orchestrator 不承担业务规则，JsonBomMapper 本身属于映射工具，不属于业务规则，因此放在 Controller 入口层不违反分层硬规则。

## 7. 并行与调度器

### 调度器选择
- 统一使用 `Schedulers.boundedElastic()`（JDK 25 虚拟线程下自动使用虚拟线程，CPU/I/O 通用）
- 不使用 `Schedulers.parallel()`（固定线程数 = CPU 核心数，饿死其他工作，不走虚拟线程）
- 纯 CPU 操作（交叉积、列表切分）直接内联调用，不包 `Mono.fromCallable().subscribeOn()`

### 入口 offload 与网络边界 offload（两条硬规则）
WebFlux（Netty）的 event loop 线程极少（生产 1 vCPU → 2 个），而 DAO 是阻塞 `JdbcTemplate`、通知是阻塞
`JavaMailSender`。阻塞调用只要落在 event loop 上，几次并发就能把主服务连同健康检查一起拖死。整条链路靠
两条规则覆盖，**缺一不可**：

1. **入口 offload**：controller handler（以及 cron 入口 `taskScheduler.schedule(...)`）必须让链路
   `subscribeOn(Schedulers.boundedElastic())`。`subscribeOn` 决定的是**订阅发生在哪个线程**，所以只有加在
   「真正被订阅的那个 Mono」上才有效：handler 里自己 `.subscribe(...)` 的异步分支，必须把订阅动作包成
   `Mono.fromRunnable(() -> ...).subscribeOn(boundedElastic).subscribe(...)`，给返回值补 `subscribeOn` 无效。
   定时任务还要注意 `invocation.proceed()` 这类**同步执行的方法体**跑在调度线程上（池子往往只有 2 个线程），
   必须把整个入口转交 `boundedElastic`。
2. **网络边界 offload**：每个 `WebClient` 响应边界（`bodyToMono` / `bodyToFlux` / `exchangeToMono`）之后、
   **解析之前**加 `publishOn(Schedulers.boundedElastic())`。响应回调运行在 `reactor-http-epoll-*` 上，
   `subscribeOn` 管不到它——只有 `publishOn` 能把**下游算子**（JSON 解析、随后的落库）切走。
   - 位置：紧跟 `timeout(...)` / `retryWhen(...)` 之后（超时与重试属于网络边界本身），在 `.map(parse...)` 之前；
   - 链上有 `.cache()` 时，`publishOn` 必须放在 `cache()` **之前**（缓存后的订阅者也应从 boundedElastic 取值）；
   - 一律 `boundedElastic`，禁止用 `Schedulers.parallel()` 做 offload。

守卫测试：`quant-server/.../core/WebStackIsReactiveTest`（两个可执行模块的 handler 逐个检查，仅纯内存的
`HealthController` 白名单）、`quant-server/.../core/NetworkBoundaryOffloadGuardTest`（每个网络边界一处
`publishOn`），以及线程名行为测试（`ProviderOffloadThreadTest`、`AiChatClientTest`、`StockPoolSyncClientTest`）。

### 并行模式
```java
// 组合之间并行（Flux 并发展开）
Flux.fromIterable(combinations)
    .flatMap(combo -> evaluateCombo(combo), concurrency)
    .collectList();

// 单组合内 train+val 并行（Mono.zip）
Mono.zip(trainBacktest, valBacktest);

// 多指标并行计算
Flux.fromIterable(metrics)
    .parallel()
    .runOn(Schedulers.boundedElastic())
    .flatMap(metric -> Mono.just(calculate(metric)))
    .sequential()
    .collectList();
```

### cache 时机补充
被多次订阅的 Mono 必须 `.cache()`：
- 在 `Mono.zip(a, b)` 中被引用 + 在 `models.put()` 中被引用 = 2 次订阅 → 需 cache
- 在 `Flux.flatMap()` 链中被多次使用 → 需 cache
- 在流程图中被多个后续节点依赖 → 需 cache

## 8. 流程图驱动开发

### 核心原则
编写和修改 Orchestrator 时，要先画流程图，然后一个流程图节点对应一个 Mono 或 Flux 变量，按照流程图写代码，使代码和流程图一致。

### 开发流程
1. **先画流程图**：在纸上或白板上绘制 Orchestrator 的执行流程图
2. **节点映射**：每个流程图节点对应一个命名的 Mono 或 Flux 变量
3. **代码实现**：按照流程图顺序编写代码，确保代码结构与流程图一致
4. **验证一致性**：检查代码中的变量顺序和依赖关系是否与流程图匹配

### 示例：流程图到代码的映射
假设流程图为：
```
开始 → 加载数据 → 分割交易日 → 评估所有组合 → 返回结果
```

对应的代码实现：
```java
// 流程图节点1：加载数据
Mono<Map> loadDataResult = loadData(symbols, dateRange).cache();

// 流程图节点2：分割交易日
Mono<List> splitDaysResult = extractTradingDaysResult
    .map(days -> tuneService.splitDays(days, ratio)).cache();

// 流程图节点3：评估所有组合（依赖节点1和节点2）
Mono<List> evaluateAllResult = Mono.zip(loadDataResult, splitDaysResult)
    .flatMap(tuple -> evaluateAll(...)).cache();

// 流程图节点4：返回结果
return evaluateAllResult;
```

### 复杂流程图示例
```
开始 → 验证权限 → 查询订单 → 检查状态 → 更新状态 → 记录日志 → 返回结果
```

对应代码：
```java
// 节点1：验证权限
Mono<Void> validateResult = validatePermission(operatorId).cache();

// 节点2：查询订单（依赖节点1）
Mono<GrindingOrder> orderResult = orderRepo.findById(validateResult.then(idPublisher)).cache();

// 节点3：检查状态（依赖节点2）
Mono<GrindingOrder> checkedOrder = orderResult
    .doOnNext(o -> transitionService.requireTransition(o, target)).cache();

// 节点4：更新状态（依赖节点3）
Mono<Void> updateResult = orderRepo.updateStatus(
    checkedOrder.map(GrindingOrder::getId),
    Mono.just(target.getCode()),
    onError(checkedOrder)).cache();

// 节点5：记录日志（依赖节点2和节点4）
Mono<GrindingOrderLog> logResult = logService.createLog(
    operatorIdPublisher,
    checkedOrder).cache();

// 节点6：返回结果（依赖节点2）
return orderResult;
```

### 流程图验证检查清单
编写完 Orchestrator 后，对照流程图检查：
1. **节点完整性**：流程图中的每个节点是否都有对应的 Mono/Flux 变量
2. **依赖关系**：变量间的依赖关系是否与流程图中的箭头方向一致
3. **命名规范**：变量名是否清晰反映节点的业务含义
4. **缓存策略**：被多个后续节点依赖的 Mono 是否已添加 `.cache()`
5. **顺序一致**：代码中的变量声明顺序是否与流程图的执行顺序一致

## 9. 测试替身与 reactor 默认值

### 规则
Mockito 对返回 `Mono`/`Flux` 的方法，未 stub 时必须返回 `Mono.empty()`/`Flux.empty()`（统一 Answer 或测试基类配置），**不得**返回 `null`；生产代码**不得**为测试替身的 `null` 写 `Mono.defer`/判空绕路。

### 原因
`when(...)` 未 stub 的 Mono 返回值默认是 `null`，订阅即 NPE。若生产代码为此加防御，会把「测试替身缺陷」固化进生产逻辑（例如为绕开 null 把单查询拆成多查询 union），并掩盖真实的可选数据语义。

### 推荐
```java
// 测试基类/工具：reactor 类型默认空流
Answer<Object> reactorDefaults = invocation -> {
    Class<?> type = invocation.getMethod().getReturnType();
    if (Mono.class.isAssignableFrom(type)) return Mono.empty();
    if (Flux.class.isAssignableFrom(type)) return Flux.empty();
    return RETURNS_DEFAULTS.answer(invocation);
};
```
