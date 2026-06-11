# RigCapture 中文文档入口

RigCapture 是一个面向多 iPhone 4DGS / 动态场景重建实验的原生 iOS
采集 App 和本地后处理工具。当前路线是：

```text
iPhone App 负责稳定采集
Mac / 本地 worker 负责同步校正、抽帧、数据集整理
```

## 推荐阅读顺序

1. [最终系统长什么样](../0.%20最终系统长什么样.md)
2. [多 iPhone 4DGS 采集设计](superpowers/specs/2026-06-04-multi-iphone-4dgs-capture-design.md)
3. [PeerClock 定时同步录制设计](superpowers/specs/2026-06-09-peerclock-scheduled-recording-design.md)
4. [本地 Web 后处理工作台设计](superpowers/specs/2026-06-11-local-web-postprocess-workbench.md)
5. [本地 worker 安装说明](local-worker-install.md)
6. [实时预览与参数显示设计](superpowers/specs/2026-06-04-live-preview-telemetry-design.md)
7. [Hybrid Dashboard UI 设计](superpowers/specs/2026-06-10-hybrid-dashboard-ui-design.md)

## 当前 App 已做到什么

- 后置广角 1920x1080 / 120fps 稳定采集作为当前主 baseline。
- 可记录 `video.mp4`、`audio.m4a`、`frames.jsonl`、`imu.jsonl`、
  `camera_params.jsonl`、`device_capabilities.json`、`session.json`。
- 支持实时预览、手动曝光/ISO/白平衡/对焦/缩放。
- 支持 PeerClock 共享时间轴和定时同步录制。
- 支持录制开始/结束的闪光灯提示。
- 支持导出完整 ZIP，包含原始数据、CSV、`export_manifest.json` 和
  session 内部说明。
- 支持本地 Web 工作台，把多台 iPhone 导出的 session ZIP 处理为配对图片数据集。

## 后处理最重要的规则

多机同步时，不建议直接按 frame index 对齐。应优先使用：

```text
frames.csv -> sync_time_from_start_seconds
```

第一版后处理建议先丢弃开头 `0.2s`：

```python
frames = frames[frames["sync_time_from_start_seconds"] >= 0.2]
```

在 120fps 下，`0.2s` 大约是前 24 帧。按时间丢弃比固定丢弃前 N
帧更稳，因为不同 iPhone 的启动阶段可能略有差异。

## 当前同步能力怎么理解

RigCapture 当前实现的是“共同软件时间轴”，不是硬件级同时曝光：

- PeerClock 让不同 iPhone 的帧可以写到同一个时间坐标里。
- 120fps 真实帧最近邻选择仍有约 `+/-4.17ms` 的半帧量化上限。
- 后续如果要更极致，应继续融合 LED visual timecode、rolling shutter
  亮带、音频 chirp 和 IMU 检查。

## 数据导出结构

每个导出的 ZIP 大致是：

```text
session_xxx.zip
  session_xxx/
    video.mp4
    audio.m4a
    frames.jsonl
    imu.jsonl
    camera_params.jsonl
    depth_frames.jsonl
    device_capabilities.json
    session.json
    export_manifest.json
    frames.csv
    camera_params.csv
    README.md
```

其中 `frames.csv` 和 `camera_params.csv` 是为了方便 Pandas、Matlab、Excel
或后处理脚本快速检查；原始权威数据仍然保留在 JSONL 和 `session.json`
中。

## 本地 Worker

本地 worker 使用用户电脑上的 ffmpeg 处理数据，不把 session ZIP 上传到云端。

```bash
brew install ffmpeg
npx --yes --package github:lintheyoung/rigcapture-local-web rigcapture-local-worker
```

worker 默认监听：

```text
http://127.0.0.1:4317
```

输出默认写到启动命令所在目录：

```text
./rigcapture_outputs/
./.rigcapture-worker/uploads/
```

TanStack 本地 Web 工作台已经独立为 companion repo：

```text
https://github.com/lintheyoung/rigcapture-local-web
```
