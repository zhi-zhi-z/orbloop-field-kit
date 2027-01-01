# orbloop-field-kit

一套 Windows 脚本，替不会自己装 Node.js、也不会敲 npm 的人把 OrbLoop 装到电脑上并启动。仓库里没有 OrbLoop 本体：OrbLoop 是 npm 上的一个程序包，脚本双击时才从 npm 下载安装，之后跑起来的是从 npm 装的那一份。

要求 Windows 10 或 11。第一次双击会自己准备 Node.js：电脑里已经装了 Node 22 或更高版本，就直接用这一个；没有才下一份便携版，不动系统里已有的 Node。OrbLoop 本身是什么、源码在哪：<https://github.com/zhi-zhi-z/orbloop>。

## 先看你属于哪一种人，再决定要不要下载

- 你想在自己的电脑上用 OrbLoop，但不会自己装 Node.js、也敲不了 npm：下载这个包。解压后先看 `解压后先读我.txt`，再双击 `Start-Orbloop.bat`。
- 你已经在自己的命令行里用 npm 装过 OrbLoop：不必用这个包。装法与启动目录见 [orbloop-guide.txt](orbloop-guide.txt) 的“怎么装、在哪里跑”一节。

## 下载：最新版与全部历史版本

- 最新版：[orbloop-trial-setup.zip](https://github.com/zhi-zhi-z/orbloop-field-kit/releases/latest/download/orbloop-trial-setup.zip)
- 全部历史版本：[releases](https://github.com/zhi-zhi-z/orbloop-field-kit/releases)

脚本包只放在 release 里，仓库里不存这个文件。发新版时替换 release 里的 zip，上面这两个地址不变。

下载后解压，双击里面的 `Start-Orbloop.bat` 启动。第一次双击要等几分钟（它正在下载 Node.js 和 OrbLoop）：窗口一直在滚英文和下载地址，就是在干活，这几分钟里不要关掉那个黑窗口，等它打出 `[OK]`。

## 包里一共 5 个文件，都是脚本和说明

包里没有 OrbLoop 程序本身。5 个文件的实名与用途：

- `Start-Orbloop.bat`：双击这个启动。装 Node.js、装 OrbLoop 都靠它。
- `orbloop-trial.ps1`：`Start-Orbloop.bat` 启动后由它干活，不需要你单独打开。
- `解压后先读我.txt`：解压后照着做的 6 步。
- `反馈打包.bat`：出问题时双击它，把环境信息、安装日志、运行记录、会话日志打成一个 zip 放到桌面，窗口最后一行打出完整路径；key 不会被打进去。
- `collect-feedback.ps1`：`反馈打包.bat` 双击后由它干活，不需要你单独打开。

## 三份说明各管一段，按要做的事挑一份

- [read-me-first.txt](read-me-first.txt)：解压之前看。讲包里有什么、按什么顺序解压、第一次双击会弹什么提示。
- [orbloop-guide.txt](orbloop-guide.txt)：装和用。从 npm 怎么装、在哪个目录启动，到第一次打开要填的 key、窗口首屏每一行的意思、`/status` 的六行、怎么退出。两种装法都适用。
- [index.html](index.html)：全部说明合成一页，网址 <https://zhi-zhi-z.github.io/orbloop-field-kit/>。上面两份和包里那 6 步都收在这一页，页面上三颗按钮，点一颗只看对应那段。

## 第一次打开会停在 key 上，这不是坏了

打开窗口之前要填一把 DeepSeek 的 key（`DEEPSEEK_API_KEY`），在 DeepSeek 的平台上申请；不想自己申请，就跟发这个包的人要一把，这个 key 不用充值、不用实名。不填它会一直停在提示上，填过一次就记住。填在哪、怎么填，见 [orbloop-guide.txt](orbloop-guide.txt) 的“第一次打开会卡在 key 上”一节。

## 出错时打一个反馈包，把 zip 发过来

双击 `反馈打包.bat`，它把日志和环境信息打成一个 zip 放在桌面，窗口最后一行打出完整路径；把这个 zip 附到本仓库的 [Issues](https://github.com/zhi-zhi-z/orbloop-field-kit/issues) 里，再写三句：你点了哪个文件、你看到什么、你本来想让它干什么。

还没跑过 `Start-Orbloop.bat`（双击没反应、装到一半断了）的时候没有日志可打，双击 `反馈打包.bat` 只会提示“这台电脑上还没有跑过 Start-Orbloop”。这种情况按下面的情形取证：

- 双击后黑窗口一闪就关：再双击一次 `Start-Orbloop.bat`，让它停在出错那一步，把黑窗口最后几行截图存下来。
- 双击后一个窗口都没有出现：把解压出来的那个文件夹截图存下来。

## 脚本源码在这里，改完按这个方式发版

`kit/` 里是这 5 个文件的源码：`Start-Orbloop.bat`、`orbloop-trial.ps1`、`反馈打包.bat`、`collect-feedback.ps1`、`解压后先读我.txt`。四个脚本与 release 里那份 zip 中的同名文件逐字节相同。改脚本就改这里的文件；发版时把这 5 个文件按原样打成 `orbloop-trial-setup.zip` 传上去，zip 本身不进仓库。

## 许可（MIT）

开源许可见 [LICENSE](LICENSE)。
