

# BOC-Rate-Monitor

[English Version](README_EN.md)

中行外汇盯盘神器：把中国银行实时汇率直接放在 macOS 菜单栏里。  
你抬头就能看到 `币种 + 卖出价 + 涨跌箭头`，不用反复开网页、刷手机。

## 核心亮点

- **菜单栏实时盯盘**：实时显示卖出价和趋势（↑ / ↓ / →）
- **多币种一键切换**：AUD / USD / EUR / GBP / JPY / HKD / CAD / NZD
- **智能提醒**：支持“跌破阈值”与“涨破阈值”提醒
- **主界面走势图**：7日折线 + 回归趋势线，直观看波动方向
- **导出分析**：一键导出 7 日 CSV 与 PNG 趋势图
- **开机自启**：Launch at Login 开关

## 适用场景

- 留学生交学费前盯汇率
- 海外转账前等更优价格
- 需要长期观察中行报价波动的人

## 我的环境（已验证）

- **系统**：macOS 26.4（Darwin 25.4.0）
- **芯片**：Apple Silicon（arm64）

## 下载与安装

从 GitHub Releases 下载 `.dmg`，拖入 `Applications` 后运行（需 macOS 13.0 及以上）。

### 无 Apple Developer 账号签名时（手动放行）

1. 首次打开请右键（或 Control 点击）`BOC-Rate-Monitor.app` -> `打开` -> 再次 `打开`
2. 若被拦截，前往：`系统设置 -> 隐私与安全性`，点击 `仍要打开`
3. 启动后在应用内点 `Request Notification Permission` 打开通知权限

高级用户可使用命令：

```bash
xattr -dr com.apple.quarantine "/Applications/BOC-Rate-Monitor.app"
open "/Applications/BOC-Rate-Monitor.app"
```

## 功能截图

- 菜单栏：实时汇率 + 趋势箭头
- 下拉菜单：监控参数、提醒、导出
- Dashboard：7日走势图 + 回归线

## 开源说明

- 许可证：MIT
- 欢迎 Star / Issue / PR
