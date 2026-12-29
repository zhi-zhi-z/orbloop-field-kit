# orbloop-trial

这个仓库放 OrbLoop 在 Windows 上的安装包和三份说明，内容按 Windows 10 或 11 写。OrbLoop 本身是什么、源码在哪，见主仓库 <https://github.com/zhi-zhi-z/orbloop>。

## 下载

- 安装包：[orbloop-trial-setup.zip](https://github.com/zhi-zhi-z/orbloop-trial/releases/latest/download/orbloop-trial-setup.zip)
- 以前发过的版本：[releases](https://github.com/zhi-zhi-z/orbloop-trial/releases)

第一次双击包里的“Start-Orbloop”，它先把 Node.js 和 orbloop 装好，要等几分钟，中途别关窗口。

## 安装包里有什么

包内 5 个文件：

- `Start-Orbloop`：双击用的入口，装 Node.js 和 orbloop 都靠它。
- `orbloop-trial`：双击 Start-Orbloop 时自动用它，不用单独动。
- `解压后先读我.txt`：解压后照做的 1 到 6 步。
- `反馈打包`：出问题时双击，把运行记录 trial.log 打成一份 zip。
- `collect-feedback`：双击“反馈打包”后自动用它，不用单独动。

## 三份说明

- [read-me-first.txt](read-me-first.txt)：解压之前看。讲包里有什么、按什么顺序解压、第一次双击会弹什么提示、包外那份说明去哪拿。
- [orbloop-guide.txt](orbloop-guide.txt)：装和用。从 npm 怎么装、在哪个目录启动，到第一次打开要贴的 key、窗口首屏每一行的意思、`/status` 的六行、怎么退出。双击安装包的和自己敲 npm 装的都适用。
- [index.html](index.html)：网页版说明，网址是 <https://zhi-zhi-z.github.io/orbloop-trial/>。read-me-first.txt、orbloop-guide.txt 和包里那 6 步的全部内容收在一页，页面上三颗按钮，点一颗只看对应那段。

要自己敲 npm 装，看 orbloop-guide.txt 里“怎么装、在哪里跑”那一节；用安装包的，先看 read-me-first.txt。

## 装之前先要到一把 key

第一次打开窗口之前，它会让你贴一把 DeepSeek 的 key。key 不在安装包里，先找发给你这个链接的人要，微信说一句就行。没有 key，装完就卡在这一步。

## 出问题怎么办

先问自己平时用的那个 AI，把报错或截图贴过去。窗口一闪就退、来不及截图的，双击包里的“反馈打包”，把打出来的 zip 发给发你链接的人。AI 也给不出能用的办法，再找同一个人。

## 换新版本

材料更新时替换 release 里的安装包，下载地址不变。