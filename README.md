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
- `反馈打包`：要留证据时双击，把环境信息、安装日志、运行记录、会话日志打成一个 zip 放桌面；key 不会装进去。
- `collect-feedback`：双击“反馈打包”后自动用它，不用单独动。

## 三份说明

- [read-me-first.txt](read-me-first.txt)：解压之前看。讲包里有什么、按什么顺序解压、第一次双击会弹什么提示、包外那份说明去哪拿。
- [orbloop-guide.txt](orbloop-guide.txt)：装和用。从 npm 怎么装、在哪个目录启动，到第一次打开要贴的 key、窗口首屏每一行的意思、`/status` 的六行、怎么退出。双击安装包的和自己敲 npm 装的都适用。
- [index.html](index.html)：网页版说明，网址是 <https://zhi-zhi-z.github.io/orbloop-trial/>。read-me-first.txt、orbloop-guide.txt 和包里那 6 步的全部内容收在一页，页面上三颗按钮，点一颗只看对应那段。

要自己敲 npm 装，看 orbloop-guide.txt 里“怎么装、在哪里跑”那一节；用安装包的，先看 read-me-first.txt。

## 装之前先要到一把 key

第一次打开窗口之前，它会让你贴一把 DeepSeek 的 key。key 不在安装包里，先找发给你这个链接的人要，微信说一句就行。没有 key，装完就卡在这一步。

## 出问题怎么办

先问自己平时用的那个 AI，把报错或截图贴过去。AI 也给不出能用的办法，再找发你链接的人。

要留证据时用它，分两种情况：

- 跑起来过，后来出问题（闪退、报错、行为不对）：双击“反馈打包”，桌面会多出一个 orbloop反馈-日期时间.zip，把这个 zip 发出去，附三句：你点了什么、你看到什么、你本来想干什么。发之前自己先看一眼，里面有对话日志，不想给的内容先删掉。
- 这台电脑上根本没跑起来过（双击 Start-Orbloop 没反应、装不上）：没有日志可打，双击“反馈打包”它会直接告诉你没东西可打包。这种情况照它的提示，把整个黑窗口截图发过去，说明点了哪个文件、看到什么。

## 换新版本

材料更新时替换 release 里的安装包，下载地址不变。