# frozen_string_literal: true

require "sketchup.rb"
require "json"
require "thread"
require "time"
require "uri"

require_relative "settings_store"
require_relative "curriculum"
require_relative "knowledge_service"
require_relative "activity_tracker"
require_relative "context_service"
require_relative "capture_service"
require_relative "api_client"

module LocalSketchupAITutor
  PLUGIN_NAME = "SketchUp AI 教练"
  VERSION = "0.2.0"
  TEXT_EXTENSIONS = %w[.txt .md .json .csv .log .html .htm].freeze
  IMAGE_EXTENSIONS = %w[.png .jpg .jpeg .webp].freeze

  module_function

  def show_dialog
    if @dialog&.visible?
      @dialog.bring_to_front
      return
    end

    @dialog = UI::HtmlDialog.new(
      dialog_title: PLUGIN_NAME,
      preferences_key: "local.sketchup.ai_tutor.v1",
      scrollable: false,
      resizable: true,
      width: 470,
      height: 760,
      min_width: 390,
      min_height: 580,
      max_width: 900,
      max_height: 1_200,
      style: UI::HtmlDialog::STYLE_DIALOG
    )
    @dialog.set_file(File.join(__dir__, "ui", "index.html"))
    install_callbacks(@dialog)
    @dialog.set_on_closed { @dialog = nil }
    @dialog.show
  end

  def install_callbacks(dialog)
    dialog.add_action_callback("ready") do |_context|
      send_initial_state
    end

    dialog.add_action_callback("refresh_context") do |_context|
      current_context = ContextService.collect(true)
      current_context["learning_profile"] = Curriculum.learning_profile(SettingsStore.load, current_context)
      current_context["knowledge_status"] = KnowledgeService.status
      send_event("context", current_context)
    rescue StandardError => error
      send_error(error)
    end

    dialog.add_action_callback("save_settings") do |_context, raw|
      values = parse_payload(raw)
      values.delete("api_key") if values["api_key"].to_s.empty? && !SettingsStore.api_key.empty?
      saved = SettingsStore.save(values)
      send_event("settings_saved", "settings" => saved)
    rescue StandardError => error
      send_error(error)
    end

    dialog.add_action_callback("clear_key") do |_context|
      SettingsStore.clear_key
      send_event("key_cleared", "message" => "当前 SketchUp 会话中的 Key 已清除。")
    rescue StandardError => error
      send_error(error)
    end

    dialog.add_action_callback("test_connection") do |_context, raw|
      values = parse_payload(raw)
      values.delete("api_key") if values["api_key"].to_s.empty? && !SettingsStore.api_key.empty?
      settings = SettingsStore.save(values)
      start_job("正在测试中转站连接…") do
        answer = ApiClient.ask(
          settings: settings,
          api_key: SettingsStore.api_key,
          system_prompt: "你正在执行接口连通性测试。只回复：连接成功。",
          question: "请回复“连接成功”。",
          context: { "test" => true, "sketchup_version" => Sketchup.version },
          history: [],
          images: []
        )
        {
          "event" => "connection_tested",
          "payload" => { "message" => answer.to_s[0, 200] }
        }
      end
    rescue StandardError => error
      send_error(error)
    end

    dialog.add_action_callback("ask") do |_context, raw|
      ask_ai(parse_payload(raw))
    rescue StandardError => error
      send_error(error)
    end

    dialog.add_action_callback("choose_reference") do |_context|
      choose_reference
    rescue StandardError => error
      send_error(error)
    end

    dialog.add_action_callback("clear_reference") do |_context|
      @reference = nil
      send_event("reference", reference_public_state)
    end

    dialog.add_action_callback("open_source") do |_context, url|
      uri = URI.parse(url.to_s)
      if uri.scheme == "https" && uri.host == "help.sketchup.com"
        UI.openURL(uri.to_s)
      else
        raise "只允许打开 SketchUp 官方帮助链接。"
      end
    rescue StandardError => error
      send_error(error)
    end

    dialog.add_action_callback("mark_lesson") do |_context, raw|
      payload = parse_payload(raw)
      state = Curriculum.mark_complete(payload["lesson_id"].to_s, payload["completed"] == true)
      send_event("curriculum", state)
    rescue StandardError => error
      send_error(error)
    end

    dialog.add_action_callback("reset_history") do |_context|
      @history = []
      send_event("history_reset", "message" => "对话历史已清除。")
    end
  end

  def send_initial_state
    ensure_runtime
    send_event(
      "initial_state",
      "version" => VERSION,
      "settings" => SettingsStore.load,
      "curriculum" => Curriculum.public_state,
      "knowledge" => KnowledgeService.status,
      "reference" => reference_public_state,
      "context" => ContextService.collect(false)
    )
  rescue StandardError => error
    send_error(error)
  end

  def ask_ai(payload)
    raise "上一项 AI 请求尚未结束。" if @worker&.alive?

    question = payload["question"].to_s.strip
    raise "请输入需要指导的问题。" if question.empty?

    settings_values = payload["settings"].is_a?(Hash) ? payload["settings"] : {}
    settings_values.delete("api_key") if settings_values["api_key"].to_s.empty? && !SettingsStore.api_key.empty?
    settings = SettingsStore.save(settings_values)
    context = ContextService.collect(true)
    learning_profile = Curriculum.learning_profile(settings, context)
    knowledge_result = KnowledgeService.retrieve(
      question: question,
      context: context
    )
    context["learning_profile"] = learning_profile
    context["official_knowledge"] = KnowledgeService.prompt_payload(knowledge_result)
    context["knowledge_status"] = knowledge_result["status"]
    attach_reference_context(context)

    images = []
    if settings["include_screenshot"]
      send_event("status", "message" => "正在读取 SketchUp 界面与模型状态…")
      images << CaptureService.capture(settings["screenshot_scope"])
    end
    images << @reference["image"] if @reference && @reference["kind"] == "image"

    history = (@history || []).dup
    system_prompt = Curriculum.system_prompt(settings, learning_profile)
    public_sources = KnowledgeService.public_hits(knowledge_result)
    start_job("正在请求 AI 教练…") do
      answer = ApiClient.ask(
        settings: settings,
        api_key: SettingsStore.api_key,
        system_prompt: system_prompt,
        question: question,
        context: context,
        history: history,
        images: images
      )
      {
        "event" => "answer",
        "payload" => {
          "question" => question,
          "answer" => answer,
          "used_screenshot" => settings["include_screenshot"],
          "reference_name" => @reference && @reference["name"],
          "sources" => public_sources,
          "learning_profile" => learning_profile
        }
      }
    end
  end

  def start_job(message, &block)
    raise "上一项 AI 请求尚未结束。" if @worker&.alive?

    ensure_runtime
    send_event("busy", "busy" => true, "message" => message)
    @worker = Thread.new do
      result = block.call
      @result_queue << result
    rescue StandardError => error
      @result_queue << {
        "event" => "error",
        "payload" => { "message" => error.message.to_s[0, 1_200] }
      }
    end
  end

  def ensure_runtime
    @history ||= []
    @result_queue ||= Queue.new
    return if @poll_timer

    @poll_timer = UI.start_timer(0.2, true) { drain_result_queue }
  end

  def drain_result_queue
    return unless @result_queue

    until @result_queue.empty?
      result = @result_queue.pop(true)
      if result["event"] == "answer"
        @history ||= []
        @history << { "role" => "user", "content" => result.dig("payload", "question").to_s }
        @history << { "role" => "assistant", "content" => result.dig("payload", "answer").to_s }
        @history = @history.last(12)
      end
      send_event(result["event"], result["payload"])
      send_event("busy", "busy" => false, "message" => "就绪")
    rescue ThreadError
      break
    end
  rescue StandardError
    nil
  end

  def choose_reference
    path = UI.openpanel(
      "选择教学参考文件",
      "",
      ""
    )
    return unless path

    extension = File.extname(path).downcase
    if TEXT_EXTENSIONS.include?(extension)
      size = File.size(path)
      raise "文本参考文件不能超过 2 MB。" if size > 2 * 1024 * 1024

      content = File.binread(path).encode("UTF-8", invalid: :replace, undef: :replace)
      @reference = {
        "kind" => "text",
        "name" => File.basename(path),
        "content" => content[0, 40_000],
        "truncated" => content.length > 40_000
      }
    elsif IMAGE_EXTENSIONS.include?(extension)
      size = File.size(path)
      raise "参考图片不能超过 10 MB。" if size > 10 * 1024 * 1024

      mime_type = extension == ".png" ? "image/png" : (extension == ".webp" ? "image/webp" : "image/jpeg")
      @reference = {
        "kind" => "image",
        "name" => File.basename(path),
        "image" => {
          "mime_type" => mime_type,
          "scope" => "reference",
          "base64" => Base64.strict_encode64(File.binread(path))
        }
      }
    else
      raise "仅支持 TXT、MD、JSON、CSV、LOG、HTML、PNG、JPG、JPEG、WEBP。"
    end
    send_event("reference", reference_public_state)
  end

  def attach_reference_context(context)
    return unless @reference

    context["reference_file"] = {
      "name" => @reference["name"],
      "kind" => @reference["kind"]
    }
    if @reference["kind"] == "text"
      context["reference_file"]["content"] = @reference["content"]
      context["reference_file"]["truncated"] = @reference["truncated"]
    else
      context["reference_file"]["note"] = "参考图片已作为第二张图片附加。"
    end
  end

  def reference_public_state
    return { "attached" => false } unless @reference

    {
      "attached" => true,
      "name" => @reference["name"],
      "kind" => @reference["kind"],
      "truncated" => @reference["truncated"] == true
    }
  end

  def parse_payload(raw)
    return raw if raw.is_a?(Hash)

    parsed = JSON.parse(raw.to_s)
    raise "请求数据格式不正确。" unless parsed.is_a?(Hash)

    parsed
  rescue JSON::ParserError => error
    raise "请求数据不是有效 JSON：#{error.message}"
  end

  def send_error(error)
    send_event("error", "message" => error.message.to_s[0, 1_200])
    send_event("busy", "busy" => false, "message" => "发生错误")
  end

  def send_event(event, payload = {})
    return unless @dialog&.visible?

    message = JSON.generate("event" => event, "payload" => payload)
    @dialog.execute_script("window.SketchupTutor.receive(#{JSON.generate(message)});")
  rescue StandardError
    nil
  end

  unless file_loaded?(__FILE__)
    ActivityTracker.start
    command = UI::Command.new(PLUGIN_NAME) { show_dialog }
    command.tooltip = "打开 SketchUp AI 建模教练"
    command.status_bar_text = "读取当前模型与界面，提供分级建模指导。"
    UI.menu("Extensions").add_item(command)
    file_loaded(__FILE__)
  end
end
