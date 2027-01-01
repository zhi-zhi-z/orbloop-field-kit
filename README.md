# orbloop-trial

一套 Windows 脚本，把 orbloop 装到你的电脑上并启动它。仓库里没有 orbloop 本体：orbloop 是 npm 上的一个程序包，脚本双击时才从 npm 下载安装，跑起来的也是从 npm 装的那份。

要求 Windows 10 或 11。第一次双击会自己准备 Node.js：电脑里已经有 Node 22 以上的就直接用现成的，没有才下一份便携版，不改动系统里已有的 Node。OrbLoop 本身是什么、源码在哪：<https://github.com/zhi-zhi-z/orbloop>。

## 怎么取

- 最新：[orbloop-trial-setup.zip](https://github.com/zhi-zhi-z/orbloop-trial/releases/latest/download/orbloop-trial-setup.zip)
- 历史版本：[releases](https://github.com/zhi-zhi-z/orbloop-trial/releases)

脚本包只放在 release 里，仓库里不存这个文件。下载后解压，双击里面的“Start-Orbloop”，第一次要等几分钟装 Node.js 和 orbloop，中途别关窗口。

## 包内 5 个文件

都是脚本和说明，没有 orbloop 程序：

- `Start-Orbloop`：双击用的入口，装 Node.js 和 orbloop 都靠它。
- `orbloop-trial`：双击 Start-Orbloop 时自动用它，不用单独动。
- `解压后先读我.txt`：解压后照做的 1 到 6 步。
- `反馈打包`：出问题时双击，默认只把结构摘要（manifest、会话/项目/技能摘要、启动器日志）打成一个 zip 放到桌面（窗口最后一行会打出完整路径）；对话正文与 key 不进包。要连带原文，只能在菜单里显式选 deep-debug，而且会先在本机把要打包的东西列出来给你看。
- `collect-feedback`：双击“反馈打包”后自动用它，不用单独动。

## 三份说明

- [read-me-first.txt](read-me-first.txt)：解压之前看。讲包里有什么、按什么顺序解压、第一次双击会弹什么提示。
- [orbloop-guide.txt](orbloop-guide.txt)：装和用。从 npm 怎么装、在哪个目录启动，到第一次打开要填的 key、窗口首屏每一行的意思、`/status` 的六行、怎么退出。两种装法都适用。
- [index.html](index.html)：全部说明合成一页，网址 <https://zhi-zhi-z.github.io/orbloop-trial/>。上面两份和包里那 6 步的内容都收在这一页，页面上三颗按钮，点一颗只看对应那段。

自己敲 npm 装的，装法和启动目录看 orbloop-guide.txt 的“怎么装、在哪里跑”那一节；用这个脚本包的，从 read-me-first.txt 开始。

## 第一次打开要一把 key

打开窗口之前要填一把 DeepSeek 的 key（`DEEPSEEK_API_KEY`）。最快的办法是直接在微信里问发你这个包的人要一把现成的（30 秒，不用注册、不用充值、不用实名）；想自己申请也行，那要走注册、充值、实名，慢得多。不填就一直停在提示上；填过一次会记住。填在哪、怎么填，见说明。

## 出问题了

双击“反馈打包”，它会把日志和环境信息打成一个 zip 放到桌面，窗口最后一行打出完整路径；打出来的 zip 可以直接贴到本仓库的 [Issues](https://github.com/zhi-zhi-z/orbloop-trial/issues)。

还没跑过 Start-Orbloop（双击没反应、装不上）时没有日志可打，双击它只会提示没有东西可打包。这种情况把整个黑窗口截图留存。

## 换新版本

发新版时替换 release 里的脚本包，下载地址不变。

## 脚本源码

`kit/` 里是脚本包的源码，和 release 里那份 zip 逐字节一致：`Start-Orbloop.bat`、`orbloop-trial.ps1`、`反馈打包.bat`、`collect-feedback.ps1`、`解压后先读我.txt`。改脚本改这里的文件，发版时把这 5 个文件按原样打成 `orbloop-trial-setup.zip` 传上去；zip 本身不进仓库。

## 许可

MIT，见 [LICENSE](LICENSE)。
