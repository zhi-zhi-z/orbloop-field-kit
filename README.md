# orbloop-trial

这个仓库放 OrbLoop 在 Windows 上的安装包和说明，发给别人的那几份文件都从这里取，内容按 Windows 10 或 11 写。

OrbLoop 本身是什么、源码在哪：见主仓库 <https://github.com/zhi-zhi-z/orbloop>。

## 怎么开始

- 要自己敲 npm 装：看 [orbloop-guide.txt](orbloop-guide.txt) 里“怎么装、在哪里跑”那一节。
- 要用安装包：下载 orbloop-trial-setup.zip，解压之前看 [read-me-first.txt](read-me-first.txt)，解压后照包里“解压后先读我.txt”的 1 到 6 步做。
- 想先看全貌：打开[网页版说明](https://zhi-zhi-z.github.io/orbloop-trial/)，页面上有三颗按钮，点一颗就只看对应内容。

## 下载

- 安装包（Windows 10 或 11）：[orbloop-trial-setup.zip](https://github.com/zhi-zhi-z/orbloop-trial/releases/latest/download/orbloop-trial-setup.zip)
- 以前发过的版本：[releases](https://github.com/zhi-zhi-z/orbloop-trial/releases)

第一次双击包里的“Start-Orbloop”，它自己准备 Node.js 运行环境、装好 orbloop；电脑里已经有 Node 22 以上的就直接用现成的，没有才下一份便携版。这一步要等几分钟，中途别关窗口。

## 装之前先要到一把 key

第一次打开窗口之前，它会让你贴一把 DeepSeek 的 key。key 不在安装包里，先找发给你这个链接的人要，微信说一句就行。没有 key，装完就卡在这一步。

## 仓库里有什么

| 文件 | 作用 |
| --- | --- |
| `index.html` | 网页版说明的全部内容，也是网页版说明那个网址的首页 |
| `orbloop-guide.txt` | 通用说明：双击安装包的和自己敲 npm 装的都适用 |
| `read-me-first.txt` | 解压安装包之前先看：包里有什么、怎么解压 |
| `orbloop-trial-setup.zip` | 安装包本体，放在 release 里，仓库里没有这个文件 |

说明按 orbloop v1.25.14 写，说明文件的更新日期是 2026-12-29。

## 出问题怎么办

先问自己平时用的那个 AI，把报错或截图贴过去。窗口一闪就退、来不及截图的，双击包里的“反馈打包”，运行记录 trial.log 会一起打进一个 zip，把打出来的 zip 发给发你链接的人。AI 也给不出能用的办法，再找同一个人。

## 换新版本

材料更新时替换 release 里的安装包，下载地址不变。