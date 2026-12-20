# 版本变更记录

[English](./CHANGELOG.MD) | [中文](./CHANGELOG_CN.MD)


## v2.0.0 - 2026-12-20

- 新增通过 K230 UART XDFU 对 nRF9151 应用固件执行 application-only 更新。
- 新增 MCUboot 双槽应用更新流程，支持 TEST/CONFIRM 健康确认，未确认时回退。
- 通过 `AT#XDFUSTATUS` 监控更新版本、槽位和确认状态。
- 此配置禁止 modem full FOTA，仅更新 nRF9151 应用，不更新 LTE modem。

## v1.99.3 - 2026-11-25

- 当蜂窝 PDP 上下文未提供 DNS 服务器时，为 modem offload socket 请求增加可配置的
  IPv4 DNS fallback。
- 在 K230 Serial LTE Modem 配置中默认启用 DNS fallback，默认解析服务器为
  `223.5.5.5`。
- 将 Serial LTE Modem 应用版本更新为 `1.99.3`，可在 K230 Modem Information 页面
  确认当前安装的固件版本。
