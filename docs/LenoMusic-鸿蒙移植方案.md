# LenoMusic 鸿蒙移植方案（ArkTS / ArkUI / HarmonyOS）

> 版本：v0.1（骨架阶段）
> 目标：将原 **LenoMusic**（LenoLang 脚本语言 + SDL3 编写的多音源音乐工具）迁移到鸿蒙系统，
> 以 **ArkTS/ArkUI 重写** 的方式实现，首期打通全功能，并适配手机 + 平板。

---

## 1. 背景与目标

- 源项目：LenoMusic，使用 **LenoLang + SDL3** 编写的多音源音乐客户端（网易、QQ、酷我、酷狗、悦库等）。
- 迁移本质：源项目并非 ArkTS，**“移植”实质是用 ArkTS/ArkUI 全量重写**，而非编译级移植。
- 可复用资产：
  1. 各音源的**接口流程**（搜索 / 详情 / 播放直链 / 歌词）。
  2. 各音源的**加密算法**（网易、QQ、酷我、酷狗等）。
  3. **歌词解析**逻辑（`*_lyric` 模块）。
- 阶段目标（本轮）：搭建**可编译运行**的鸿蒙工程骨架 + 本移植方案文档；
  后续接入真实源码后按 golden 向量逐字节校验。

---

## 2. 目标技术栈与构建环境

| 项 | 版本 / 说明 |
|---|---|
| IDE | DevEco Studio 26.0.1.450 |
| SDK | HarmonyOS 26.0.1（API 26 / platformVersion 26.0.1） |
| 构建 | hvigor 6.26.22 / hvigor-ohos-plugin 6.26.22，`modelVersion 6.0.0` |
| 运行时 | Node.js v24.14.1（DevEco 内置） |
| 语言 | ArkTS（Stage 模型）+ ArkUI 声明式 UI |
| 应用模型 | Stage / UIAbility |

> 说明：新版 SDK 26 中 `compatibleSdkVersion` / `targetSdkVersion` 使用**纯版本号**（如 `26.0.1`），
> 不再使用旧的 `5.0.0(12)` 带 API 括号的写法。

---

## 3. 总体架构与分层

采用 MVP/MVVM 风格分层，业务与 UI 解耦，便于逐模块替换实现：

```
┌─────────────────────────────────────────────┐
│ presentation   pages/ + components/  (ArkUI) │
├─────────────────────────────────────────────┤
│ viewmodel      SearchViewModel ...           │
├─────────────────────────────────────────────┤
│ service        PlayerService / DownloadService│
├─────────────────────────────────────────────┤
│ net            IMusicSource + *Source / HttpClient │
├─────────────────────────────────────────────┤
│ crypto         CryptoUtil / *Crypto / KuwoDes │
├─────────────────────────────────────────────┤
│ model          Song / PlayState / 枚举        │
├─────────────────────────────────────────────┤
│ common         Constants / Logger / LyricParser│
└─────────────────────────────────────────────┘
```

设计原则：
- **面向接口**：所有音源实现统一的 `IMusicSource`，新增音源只需新增一个实现类。
- **统一模型**：各音源差异字段收敛到 `Song`，音源私有字段保存在 `Song.extra`（JSON）透传。
- **UI 可先行**：骨架阶段 UI 使用 mock 数据，网络/加密/播放器逐步接入。

---

## 4. 当前工程结构（骨架）

```
leno/
├── AppScope/
│   ├── app.json5                       # bundleName=com.leno.music
│   └── resources/base/...
├── entry/
│   ├── build-profile.json5
│   ├── hvigorfile.ts
│   ├── oh-package.json5
│   ├── obfuscation-rules.txt
│   └── src/main/
│       ├── module.json5                # 设备类型 phone/tablet/2in1，声明 INTERNET 权限
│       ├── ets/
│       │   ├── entryability/EntryAbility.ets
│       │   ├── entrybackupability/EntryBackupAbility.ets
│       │   ├── pages/Index.ets          # 首页（断点自适应：手机单栏 / 平板双栏）
│       │   ├── components/SongItem.ets
│       │   ├── components/PlayerBar.ets      # 底部迷你播放条
│       │   ├── components/NowPlaying.ets     # 播放详情页（全屏 / 宽屏右栏）
│       │   ├── components/PlaylistPanel.ets  # 播放队列 / 歌单页
│       │   ├── model/Song.ets           # Song + MusicSourceType
│       │   ├── model/PlayState.ets      # 播放状态机
│       │   ├── common/Constants.ets
│       │   ├── common/Logger.ets
│       │   ├── common/LyricParser.ets   # LRC 解析（已实现）
│       │   ├── crypto/CryptoUtil.ets    # AES/RSA/MD5 公共原语骨架
│       │   ├── crypto/NeteaseCrypto.ets
│       │   ├── crypto/QQCrypto.ets
│       │   ├── crypto/KuwoDes.ets       # 非标 DES 变体
│       │   ├── net/MusicSource.ets      # IMusicSource 接口 + 结果类型
│       │   ├── net/HttpClient.ets
│       │   ├── net/NeteaseSource.ets / QqSource.ets / KuwoSource.ets
│       │   │    / KugouSource.ets / YinyuekuSource.ets
│       │   ├── service/PlayerService.ets
│       │   ├── service/DownloadService.ets
│       │   └── viewmodel/SearchViewModel.ets
│       └── resources/base/...
├── build-profile.json5                  # 应用级（SDK、模块、构建模式）
├── hvigorfile.ts
├── oh-package.json5                     # modelVersion 6.0.0
├── hvigor/hvigor-config.json5           # modelVersion 6.0.0
└── docs/LenoMusic-鸿蒙移植方案.md         # 本文件
```

> 骨架中所有业务方法目前为 `TODO` 占位（`throw`），UI 使用 mock 数据可独立运行；
> 逐步替换为真实实现后即可“首期打通全功能”。

---

## 5. 模块映射表（原 .leno → 鸿蒙）

| 原模块（LenoLang） | 鸿蒙目标 | 说明 |
|---|---|---|
| `netease_core` / `netease_crypto` | `net/NeteaseSource` + `crypto/NeteaseCrypto` | 网易搜索/直链/歌词 + weapi/eapi 加密 |
| `qq_core` / `qq_crypto` | `net/QqSource` + `crypto/QQCrypto` | QQ 搜索/直链 + 签名/设备指纹 |
| `kuwo_core` / `kuwo_core/des` | `net/KuwoSource` + `crypto/KuwoDes` | 酷我搜索/直链 + 非标 DES 变体 |
| `kugou_core` | `net/KugouSource` | 酷狗搜索/直链 |
| `yinyueku_core` | `net/YinyuekuSource` | 悦库搜索/直链 |
| `crypto_math` | `crypto/CryptoUtil`（+ 原生 BigInt） | 大数/位运算等数学原语 |
| `player` / `dl_engine` | `service/PlayerService` | 基于 AVPlayer 播放内核 |
| `dl_flow` / `dl_window` | `service/DownloadService` | 下载流程/窗口/队列 |
| `musicdl_gui` / `search_page` | `viewmodel/SearchViewModel` + `pages/Index` | 多源搜索调度与界面 |
| `player_bar` | `components/PlayerBar` | 迷你播放条 |
| `parsing` / `*_lyric` | `common/LyricParser` | LRC 歌词解析（已实现） |
| UI 布局（SDL3） | ArkUI 声明式 + 自适应 | 手机/平板一多适配 |

---

## 6. 加密算法迁移详解（重点）

> 加密是移植中**正确性风险最高**的部分。原则：**先复刻原语，再用源项目 golden 向量逐字节校验**。

### 6.0 实现状态（M1 已完成 ✅）
- 已实现：`crypto/CryptoUtil.ets`（AES-128-CBC / MD5 / Base64 / bigint 模幂）、
  `crypto/NeteaseCrypto.ets`（两轮 AES + 裸 RSA）、`crypto/KuwoDes.ets`（非标 DES 变体）、
  `crypto/QQCrypto.ets`（AES / RSA-PKCS1 / MD5 原语）。
- 金标校验：`verify_golden.js`（Node 独立复刻）9/9 通过；设备/模拟器调用
  `crypto/CryptoSelfTest.run()` 可逐字节复跑（网易 4 项 + 酷我 5 项）。
- 待接线：各 `*Source` 的网络请求与响应解析（M2+）。

### 6.1 能力底座
- 鸿蒙标准算法统一走 **`@kit.CryptoArchitectureKit`（cryptoFramework）**；
- 原项目中的**裸大数 / 逐字节 RSA / 自定义置换**用**原生 `BigInt`** 复刻；
- 十六进制/字节流编解码统一在 `CryptoUtil` 中提供。

### 6.2 各音源要点

| 音源 | 关键算法 | cryptoFramework 方案 |
|---|---|---|
| 网易 | AES-128-CBC×2 + RSA-1024 | `createCipher('AES128|CBC|PKCS7')` 两次；RSA 用 `createCipher('RSA1024|...')` 或 BigInt 复刻 |
| QQ | RSA PKCS#1 v1.5 + AES + MD5 | RSA/AES 走 cryptoFramework；MD5 走 `createMd('MD5')`；设备指纹拼串 MD5 |
| 酷我 | 非标准 DES 变体 | cryptoFramework 不直接支持 → **按 S-box/置换表用 BigInt 手写** |
| 酷狗 | 请求签名 MD5 | `createMd('MD5')` |

### 6.3 校验方法（强制）
1. 从源项目提取每个加密函数的**输入/输出 golden 向量**（含固定 nonce/key 的样例）。
2. 在鸿蒙侧写**单元测试（hypium）** 对 `CryptoUtil` / `*Crypto` / `KuwoDes` 做**逐字节比对**。
3. 全部通过后再接入 `*Source` 的真实请求。

---

## 7. 网络层迁移

- 统一封装 `net/HttpClient`，基于 **`@kit.NetworkKit` 的 `http`**：
  ```ts
  import { http } from '@kit.NetworkKit';
  const req = http.createHttp();
  const resp = await req.request(url, { method: http.RequestMethod.GET, header: headers });
  ```
- `module.json5` 已声明 `ohos.permission.INTERNET`。
- 各 `*Source.search/getPlayInfo/getLyric` 组合 `HttpClient` + 对应 `*Crypto` 完成请求与解析。
- 注意：响应体可能是 JSON/JSONP，需按音源格式做容错解析，统一收敛到 `SearchResult`。

---

## 8. 播放内核迁移（AVPlayer）

- 基于 **`@kit.MediaKit` 的 `media.AVPlayer`**：
  ```ts
  import { media } from '@kit.MediaKit';
  const avPlayer = await media.createAVPlayer();
  avPlayer.on('stateChange', (state) => { /* 驱动 PlayState */ });
  avPlayer.on('timeUpdate', (t) => { /* 更新 positionMs */ });
  ```
- 状态机见 `model/PlayState.ets`（IDLE/PLAYING/PAUSED/STOPPED/COMPLETED）。
- `PlayerService` 负责：解析直链 → prepare → play/pause/seek → release；驱动 UI 的 `PlayerBar` 与歌词滚动。

---

## 9. 歌词解析（已实现）

- `common/LyricParser.parseLrc()` 支持 `[mm:ss.xx]` / `[mm:ss.xxx]`，输出排序后的 `LyricLine[]`。
- 后续接入 `*_lyric` 的差异格式（如逐字 krc/翻译）时，扩展解析分支即可。
- 播放时按 `positionMs` 二分/顺序匹配当前行，驱动歌词高亮与滚动。

---

## 10. UI/UX 与手机 + 平板自适应

- 采用 ArkUI 声明式 UI，`Index` 已实现：音源切换、搜索框、结果列表、迷你播放条。
- 自适应策略（一多）：
  1. 使用**断点（breakpoint）** 区分 sm/md/lg；
  2. 平板/2in1 采用**双栏**（左列表右播放/歌词），手机单栏；
  3. 用 `GridRow`/`GridCol` 或百分比/`layoutWeight` 做弹性布局；
  4. 统一 `deviceTypes: ["phone","tablet","2in1"]`。

---

## 11. 数据与存储

- 轻量配置（音源选择、播放模式）：`@ohos.data.preferences`。
- 歌单/历史：`@ohos.data.relationalStore`（RDB）。
- 运行时状态共享：`AppStorage` / `@Observed`。

---

## 12. 权限与安全

- 已声明 `ohos.permission.INTERNET`；如需保存到公共目录再按需申请文件权限。
- 工程 `code-linter.json5` 已启用安全规则（`@security/no-unsafe-aes` 等），
  加密实现需遵循安全最佳实践，避免硬编码密钥进入仓库。

---

## 13. 分阶段实施计划

| 里程碑 | 内容 | 状态 |
|---|---|---|
| M0 | 工程骨架（可编译运行）+ 移植方案 | ✅ 已完成 |
| M1 | `CryptoUtil` + 网易/QQ/酷我加密实现 + 金标校验（Node 9/9 通过、设备 `CryptoSelfTest`） | ✅ 已完成 |
| M2 | 网易音源全链路（搜索/直链/歌词）打通 | ✅ 已完成 |
| M3 | QQ/酷我/酷狗/悦库 接入（搜索+直链，编译通过） | ✅ 已完成 |
| M4 | AVPlayer 播放 + 下载（端到端已打通）；各源歌词与歌词滚动待完善 | 🟡 部分完成 |
| M5 | 手机/平板自适应 + 播放页/歌单页完整 UI | ✅ 已完成：一多断点（≥840vp 双栏 / 窄屏单栏）、全屏播放详情页 `NowPlaying`、播放队列页 `PlaylistPanel`、宽屏右栏「播放/队列」Tab |
| M6 | 全量联调、性能优化、签名打包 | ⏳ |

---

## 14. 验证策略

- **单元测试**：hypium，重点覆盖加密（逐字节 golden 向量）与 LRC 解析（边界：空行、无标签、一行多标签、毫秒位数）。
- **构建验证**：`hvigorw assembleHap` 必须 `BUILD SUCCESSFUL`。
- **端到端**：真机/模拟器安装 HAP，验证搜索→播放→歌词→下载闭环。

---

## 15. 风险与注意事项

1. **加密正确性**：无 golden 向量不可盲目接入；各音源接口可能变更，需保留可配置性。
2. **版权/合规**：音源接口仅供技术学习，注意使用合规。
3. **弱签名**：当前未配置签名，`assembleHap` 生成 unsigned HAP；真机安装需在 DevEco 配置签名。
4. **接口稳定性**：第三方接口频繁变动，建议抽象 `IMusicSource` 便于替换。

---

## 16. 下一步（接入源码后）

1. 将源项目各 `*_crypto` 的 golden 向量整理为测试用例。
2. 依据源 `.leno` 逐函数重写 `CryptoUtil` 与各 `*Crypto`，跑通单测。
3. 按 `*_core` 的请求流程实现各 `*Source`，联调网络。
4. 接入 `PlayerService`（AVPlayer）与下载，替换 `Index` 的 mock 数据。
5. 完成手机/平板自适应与完整 UI。