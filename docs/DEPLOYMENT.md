# 小白安装步骤

安装与绑定教程已合并到 README，旧页面地址继续保留：

- [完整安装与绑定步骤](../README.md#安装和绑定)
- [老用户升级](../README.md#升级)
- [音箱需要先刷机时的说明](../README.md#需刷机才看)

## 第五步绑定自己的小智账号

绑定步骤请看 [README 的安装和绑定部分](../README.md#安装和绑定)。

## 老用户升级

升级步骤请看 [README 的升级部分](../README.md#升级)。

## 音箱唤醒诊断日志

新版启动脚本在音箱持久目录 `/data/open-xiaoai/logs/wake-status.log` 记录启动阶段、唤醒事件是否写入、音频 socket 超时和进程退出。日志轮换上限为 128 KiB，并保留一份旧文件。只记状态，不保存音频或聊天正文。客户端原始输出仍不落盘。

查看最近状态可在音箱 SSH 中运行 `tail -n 40 /data/open-xiaoai/logs/wake-status.log`。出现 `wake_event_written` 表示本地唤醒事件已写入，后续可对照 NAS 日志确认是否抵达服务。
