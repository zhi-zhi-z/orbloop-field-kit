# orbloop-field-kit

这个仓库是**渠道层**，不属于产品代码：只做 Windows 打包、启动器、现场采集与说明；产品行为问题一律回主仓 [zhi-zhi-z/orbloop](https://github.com/zhi-zhi-z/orbloop) 开 issue，不在渠道层打补丁。

与主仓的唯一契约是**版本号、数据目录、环境变量、命令行参数**这四样，其余可自由改。

发布节奏跟主仓走：主仓出 tag，渠道层才打包；渠道层不定义产品行为。

---

orbloop 是一个跑在终端里的 AI agent，产品本体是 npm 上的包。这个仓库里没有 orbloop 本体，只有替不会装 Node、不会敲 npm 的人把它装好、启动起来，并在出问题时把现场收回来的 Windows 脚本和说明。要求 Windows 10 或 11。第一次双击会自己准备 Node.js：电脑里已经有 Node 22 以上的就直接用现成的，没有才下一份便携版，不改动系统里已有的 Node。

## 怎么取

- 最新：[orbloop-trial-setup.zip](https://github.com/zhi-zhi-z/orbloop-field-kit/releases/latest/download/orbloop-trial-setup.zip)（资产名是改名前的旧名，链接始终指向 latest；改名不动已发的 release）
- 历史版本：[releases](https://github.com/zhi-zhi-z/orbloop-field-kit/releases)

zip 只放在 release 里，仓库里不存这个文件。下载后解压，双击里面的 `Start-Orbloop`，第一次要等几分钟装 Node.js 和 orbloop，中途别关窗口。

## 包内 5 个文件

都是脚本和说明，没有 orbloop 程序：

- `Start-Orbloop.bat`：双击用的入口；装 Node.js 和 orbloop 都靠它。
- `launcher.ps1`：入口实际调起的启动器，准备 Node、装 orbloop、要 key、再启动 orbloop 本体。已发的 zip（v2）里这个文件还叫旧名 `orbloop-trial.ps1`，是同一角色在改名前的版本——内容与现在 `kit/` 这份不同，差的那些改动见下面「脚本源码」。
- `解压后先读我.txt`：解压后照做的 1 到 6 步。
- `反馈打包.bat`：出问题时双击，默认把结构摘要和日志打成一个 zip 放到桌面（窗口最后一行打出完整路径）；`.env` 和 key 不收。
- `collect-feedback.ps1`：上一步双击后自动调起的采集脚本，默认只收结构摘要（不含对话正文、`.env`、key）；范围怎么定的，见主仓 #89 的 D5。

## 三份说明

投递时按收件人看到的顺序编号，仓库里用固定文件名，两边是同一份内容：

| 仓库里的名字 | 发出去时看到的文件名 | 讲什么 |
|---|---|---|
| [read-me-first.txt](read-me-first.txt) | `3-压缩包里是什么、怎么解压.txt` | 解压之前看：包里有什么、按什么顺序解压、第一次双击会弹什么提示 |
| [orbloop-guide.txt](orbloop-guide.txt) | `2-说明—所有人通用.txt` | 装和用：npm 装法、启动目录、key、首屏每一行、`/status`、退出、报错怎么读 |
| [index.html](index.html) | `1-全部txt一页读完-好读版.html` | 全部说明合成一页（同一个文件就是 Pages 站点） |

说明页网址：<https://zhi-zhi-z.github.io/orbloop-field-kit/>（仓库改名后 Pages 域名跟着变，旧域名不再跳转）。

两边的说法有出入时，以发出去的那两份 txt 和包里那份为准。

## 第一次打开要一把 key

打开窗口之前要填一把 DeepSeek 的 key（`DEEPSEEK_API_KEY`），在 DeepSeek 平台上申请：<https://platform.deepseek.com/api_keys>。申请条件、余额与实名要求以那个页面写的为准。不填就一直停在提示上；填过一次会记住。粘错会当场说明原因并要求重贴，不会写进 `.env`。填在哪、怎么填，见说明。

## 出问题了

**产品行为问题**（它做错了、答案不对、工具/权限不对）：去主仓 [zhi-zhi-z/orbloop/issues](https://github.com/zhi-zhi-z/orbloop/issues) 开 issue，带上 `transcript` 相关信息和你能复现的步骤——渠道层改不了产品行为。

**打包、启动器、说明文字问题**（装不上、闪退、路径说法不对、采集没收到东西）：在本仓库 [Issues](https://github.com/zhi-zhi-z/orbloop-field-kit/issues) 开一条。

现场证据怎么留：双击 `反馈打包`，它默认把结构摘要和日志打成一个 zip 放到桌面，窗口最后一行打出完整路径；默认包里没有对话正文、没有 `.env`、没有 key。需要连原文一起给时，先选 3 在本机预览，确认后再选 4 打包。

还没跑过 `Start-Orbloop`（双击没反应、装不上）时没有日志可打，这时把整个黑窗口截图留存。

反馈入口就是上面两个 Issues 列表，长期有效，不依赖某一次活动、也不指向个人联系方式。

---

以上是用包的人要看的全部。以下三节给要改这个仓库的人（改脚本、改说明、发版），只是用包的人看到这里就够了。

## 脚本源码

`kit/` 里是包内 5 个文件的可评审副本，按字节入库（`.gitattributes` 是 `* -text`，不转换换行）：

- 基准：`kit/` 是当前源，release 里那份 zip 是上一次打包的产物（`v2`）。`kit/` 里已经有标识符改名、采集口径收窄、两个 `.bat` 统一 CRLF 这些改动，它们要随下次打包才进 zip；别拿 `kit/` 跟已发的 zip 逐字节比。
- 改脚本改这里的文件；发版时把这 5 个文件原样打成 zip 上传，zip 本身不进仓库。
- 日志按运行时间命名，每次双击各一份：`launcher-*.log`（启动器）、`install-*.log`（npm 安装输出）、`run-*.log`（orbloop 本体的 stdout/stderr）、`view-*.log`（查版本那一次命令），每类只保留最近 20 份。

## 与主仓的契约

只认这四样，其余（文件名、日志名、窗口标题、提示文案、采集范围）在渠道层自由改：

| 契约 | 具体是 |
|---|---|
| 版本号 | 装的是 npm 上 `orbloop` 的最新版；主仓出 tag 之后才打包 |
| 数据目录 | `.orbloop` 目录布局，以及 `ORBLOOP_DATA_HOME` 指向的 data home |
| 环境变量 | `ORBLOOP_DATA_HOME` 等产品读取的变量名 |
| 命令行参数 | `orbloop` 本体的参数（`/exit`、`/quit`、`/status`、`continue` 这些） |

启动器自己的开关（`ORBFIELD_HOME`、`ORBFIELD_WORKSPACE`、`ORBFIELD_FEEDBACK_DIR`、`ORBFIELD_NO_BROWSER`、`ORBFIELD_NO_PAUSE`、`ORBFIELD_FORCE_PORTABLE`、`ORBFIELD_NODE_URL`、`ORBFIELD_NPM_REGISTRY`）不属于上面的契约，想改就改。

## 换新版本

已经装好的人不用管文件名和版本号：双击 `Start-Orbloop`，每次都会顺手装一遍 npm 上的最新版，要联网，等几秒到几十秒；自己敲 npm 装的，重跑 `npm i -g orbloop`。

分发侧：主仓出 tag 之后，替换 release 里的 zip，下载地址不变。

## 许可

MIT，见 [LICENSE](LICENSE)。
