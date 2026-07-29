# frozen_string_literal: true

require "json"

result_path = "E:/codex/New project 3/sketchup-ai-tutor/output/sketchup-smoke-result.json"

UI.start_timer(4.0, false) do
  loaded = defined?(LocalSketchupAITutor) &&
    LocalSketchupAITutor.respond_to?(:show_dialog)
  result = {
    "tested_at" => Time.now.to_s,
    "sketchup_version" => Sketchup.version,
    "plugin_loaded" => !!loaded
  }

  begin
    LocalSketchupAITutor.show_dialog if loaded
  rescue StandardError => error
    result["dialog_opened"] = false
    result["dialog_error"] = error.message
  else
    result["dialog_opened"] = !!loaded
  end

  File.write(result_path, JSON.pretty_generate(result), mode: "w:UTF-8")
end
