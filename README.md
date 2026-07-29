# SketchUp AI 教练

面向当前电脑上的 SketchUp 2024 简体中文版开发的只读学习扩展。扩展直接连接用户自建的 OpenAI-compatible 中转站，不使用 MCP，不依赖 SketchUp 官方 AI 账号。

![SketchUp AI 教练界面](output/playwright/tutor-v2-official-sources.png)

## 首次使用

1. 完全关闭 SketchUp。
2. 双击运行 `install.ps1`；或者在 SketchUp 的“扩展管理器”中安装 `dist\SketchUp-AI-Tutor-0.2.0.rbz`。
3. 启动 SketchUp，选择“扩展程序 > SketchUp AI 教练”。
4. 打开“接口设置”，填写中转站 URL、API Key 和模型名称。
5. 点击“测试连接”；看到连接成功后返回“导师”页面。
6. 如果模型支持图片理解，勾选“识别当前界面”；纯文本模型也能读取当前模型的结构化状态。
7. 在 SketchUp 中打开需要学习或检查的 SKP，再向教练提问。

推荐从这些问题开始：

```text
我现在选择的对象应该做成组还是组件？请按步骤教我。
检查当前模型的组织问题，先告诉我最需要修正的一项。
我正在使用推/拉工具，为什么拉不出预期形状？
根据当前模型给我安排一节 15 分钟的练习。
不要直接给答案，先给我一个提示。
```

“学习路径”页面会根据当前模型问题、选择对象和已完成课程，推荐下一阶段与补强项目。回答下方的来源标签分为：

- `官方帮助`：来自当前电脑安装的 SketchUp 2024 本地中文工具帮助；
- `本地实践`：由本扩展编写的建模与教学建议。

## 已实现功能

- SketchUp 内置 `HtmlDialog` 中文面板；
- 自建中转站 URL、API Key、模型名称和额外请求头；
- 离线读取并检索本机 SketchUp 2024 简体中文工具帮助；
- 当前活动工具 ID 与官方帮助条目直接匹配，并支持中文自然问题检索；
- 回答中显示实际命中的“官方帮助”或“本地实践”来源；
- 完整 SketchUp 窗口截图或仅建模视口截图；
- 读取当前 SKP 的模型范围、单位、实体、组、组件、标记、材质、场景、相机和选区；
- 跟踪插件加载后的工具切换、选择、提交、撤销和重做；
- 检查顶层松散几何、原始边面错误标记、未命名容器和未使用组件定义；
- 附加 TXT、MD、JSON、CSV、LOG、HTML 教学资料；
- 附加 PNG、JPG、JPEG、WEBP 参考图片；
- 入门、基础、进阶、高级四级课程、本地学习进度和动态难度诊断；
- 启发提示、分步指导、完整讲解三种教学方式；
- 插件只读取，不创建、不删除、不修改、不保存模型。

## 接口要求

中转站需要兼容：

```text
POST {base_url}/chat/completions
```

或：

```text
POST {base_url}/v1/chat/completions
```

请求采用 OpenAI Chat Completions 的 `model`、`messages`、`temperature` 和 `stream: false` 字段。

要识别 SketchUp 界面，所选模型必须支持 OpenAI 格式的图片输入：

```json
{
  "type": "image_url",
  "image_url": {
    "url": "data:image/png;base64,...",
    "detail": "high"
  }
}
```

纯文本模型仍能读取结构化 SketchUp 状态并给出建模指导。

## 构建

```powershell
.\validate.ps1
.\build.ps1
```

输出：

```text
dist\SketchUp-AI-Tutor-0.2.0.rbz
```

## 安装

方式一：完全关闭 SketchUp，运行：

```powershell
.\install.ps1
```

方式二：在 SketchUp 中打开“扩展管理器”，点击“安装扩展”，选择生成的 RBZ。

启动后选择：

```text
扩展 > SketchUp AI 教练
```

这是本地未签名扩展。如果加载策略阻止它，推荐选择“批准未识别的扩展”，不建议使用“无限制”模式。

## URL 示例

如果中转站基础地址是：

```text
https://example.com/v1
```

扩展会请求：

```text
https://example.com/v1/chat/completions
```

如果直接填写完整地址：

```text
https://example.com/openai/v1/chat/completions
```

扩展将原样使用。

## 隐私与安全

- API Key 只保留在当前 SketchUp 进程内存，不写入 SKP 或磁盘；
- URL、模型名称、教学设置保存在 `%APPDATA%\SketchUpAITutor\settings.json`；
- 官方工具资料直接读取 SketchUp 安装目录，不复制完整官方资料到插件；
- 截图只在勾选“识别当前界面”并点击发送后生成；
- 完整窗口截图使用 Windows 屏幕复制，如果其他窗口覆盖 SketchUp，可能被一起截入；
- 模型完整路径不会发给 AI，只发送文件名和结构摘要；
- 参考文件只读取用户主动选择的文件，并限制大小；
- 建议先使用可信中转站测试，不要上传包含敏感信息的界面或模型。

## 当前限制

- `HtmlDialog` 是浮动面板，SketchUp Ruby API 不支持将其变成原生可停靠托盘；
- 外部 SKP 不会被后台打开；扩展读取当前已经打开的模型；
- 面方向、构造正确性等问题不能完全依赖自动规则，需要结合截图和用户目标判断；
- 未在修改过的 SketchUp 主程序上承诺与官方发行版完全相同的稳定性。

## 知识来源说明

增强版会通过 `Sketchup.find_support_file` 定位当前安装的：

```text
resources\zh-cn\helpcontent\tool
```

当前电脑的 SketchUp 2024 包含 49 个中文工具帮助页。插件不会声称拥有 SketchUp 官方 AI Assistant 的私有提示词；它只使用本机随软件提供的工具帮助，并将扩展自身编写的建模实践明确标记为“本地实践”。
