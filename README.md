# orbloop-trial

这个仓库放一套 Windows 脚本，作用是替不会自己装的人把 orbloop 装上，另有三份说明，内容按 Windows 10 或 11 写。这里没有 orbloop 本体：orbloop 是 npm 上的一个程序包，脚本双击时才从 npm 下载安装；跑起来的也是从 npm 装的那份，不是仓库里的脚本。OrbLoop 本身是什么、源码在哪：<https://github.com/zhi-zhi-z/orbloop>。

## 安装包（zip 里是安装脚本，不是 orbloop 本体）

- 最新：[orbloop-trial-setup.zip](https://github.com/zhi-zhi-z/orbloop-trial/releases/latest/download/orbloop-trial-setup.zip)
- 历史版本：[releases](https://github.com/zhi-zhi-z/orbloop-trial/releases)

安装包只放在 release 里，仓库里不存这个文件。第一次双击包里的“Start-Orbloop”，它先把 Node.js 和 orbloop 装好，要等几分钟，中途别关窗口。

包内 5 个文件，都是脚本和说明，没有 orbloop 程序：

- `Start-Orbloop`：双击用的入口，装 Node.js 和 orbloop 都靠它。
- `orbloop-trial`：双击 Start-Orbloop 时自动用它，不用单独动。
- `解压后先读我.txt`：解压后照做的 1 到 6 步。
- `反馈打包`：出问题时双击，把环境信息、安装日志、运行记录、会话日志打成一个 zip 放到桌面（窗口最后一行会打出完整路径）；key 不会装进去。
- `collect-feedback`：双击“反馈打包”后自动用它，不用单独动。

## 三份说明

- [read-me-first.txt](read-me-first.txt)：解压之前看。讲包里有什么、按什么顺序解压、第一次双击会弹什么提示。
- [orbloop-guide.txt](orbloop-guide.txt)：装和用。从 npm 怎么装、在哪个目录启动，到第一次打开要填的 key、窗口首屏每一行的意思、`/status` 的六行、怎么退出。两种装法都适用。
- [index.html](index.html)：全部说明合成一页（网页版），网址 <https://zhi-zhi-z.github.io/orbloop-trial/>。read-me-first.txt、orbloop-guide.txt 和包里那 6 步的内容收在一页，页面上三颗按钮，点一颗只看对应那段。

自己敲 npm 装的，装法和启动目录在 orbloop-guide.txt 的“怎么装、在哪里跑”那一节；用安装包的，从 read-me-first.txt 开始。

## 第一次打开要一把 key

打开窗口之前会要求填一把 DeepSeek 的 key（`DEEPSEEK_API_KEY`）。不填就一直停在提示上；填过一次会记住。填在哪、怎么填，见说明。

## 反馈打包什么时候打不出东西

这台电脑上还没跑过 Start-Orbloop（双击没反应、装不上）时，没有日志可打，双击“反馈打包”它会直接提示没有东西可打包。这种情况自己把整个黑窗口截图留存。

## 换新版本

材料更新时替换 release 里的安装包，下载地址不变。