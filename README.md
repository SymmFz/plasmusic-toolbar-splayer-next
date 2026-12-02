# PlasMusic Toolbar (SPlayer Lyrics)

基于 [ccatterina/plasmusic-toolbar](https://github.com/ccatterina/plasmusic-toolbar) 的 KDE Plasma 6 媒体控制栏 Fork，保留原有的 MPRIS2 播放控制与面板/弹窗自定义选项，并加入 [SPlayer-Next](https://github.com/SPlayer-Dev/SPlayer-Next) 同步歌词支持。

插件使用独立 ID `plasmusic-toolbar-splayer-lyrics`，可与原版共存，不会覆盖原有配置。

## 新增功能

- **面板歌词**：在面板显示单/双行同步歌词、译文与逐字高亮，无歌词或切到其他播放器时自动回退歌名与歌手。
- **完整视图歌词**：弹窗与桌面小部件支持滚动歌词、译文、逐字高亮和点击跳进度，右上角可切回封面。
- **直连本地 API**：读取 SPlayer-Next 外部 HTTP API（默认 `127.0.0.1:14558`），可在 **SPlayer Lyrics** 设置页配置并测试连接。

## 使用前提

- KDE Plasma `6.0.4` 或更高版本
- 在 SPlayer-Next 中开启：**设置 → 服务 → 外部 API → 允许外部控制**

## 安装与卸载

### 使用脚本

安装或更新（系统若安装了 `gettext`，会自动编译翻译文件）：

```sh
git clone https://github.com/SymmFz/plasmusic-toolbar-splayer-next.git
cd plasmusic-toolbar-splayer-next
bash scripts/install.sh
```

卸载：

```sh
bash scripts/uninstall.sh
```

如果更新后 Plasma 仍加载旧版 QML 缓存，可重启 Plasma 桌面：

```sh
systemctl --user restart plasma-plasmashell.service
```

### 手动安装

```sh
# 安装
kpackagetool6 --type Plasma/Applet -i ./src

# 更新
kpackagetool6 --type Plasma/Applet -u ./src

# 卸载
kpackagetool6 --type Plasma/Applet -r plasmusic-toolbar-splayer-lyrics
```

## 开发与翻译

- 对比上游改动：`bash scripts/upstream-diff.sh`
- 编译翻译：`bash bin/i18n compile`（详见 [TRANSLATIONS.md](TRANSLATIONS.md)）
- 调试与开发说明见 [CONTRIBUTING.md](CONTRIBUTING.md)

## 开源协议

沿用上游项目的 [GPL-3.0](LICENSE) 协议。
