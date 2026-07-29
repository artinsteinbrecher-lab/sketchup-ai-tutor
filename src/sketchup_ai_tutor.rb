# frozen_string_literal: true

require "sketchup.rb"
require "extensions.rb"

module LocalSketchupAITutor
  unless file_loaded?(__FILE__)
    extension = SketchupExtension.new(
      "SketchUp AI 教练",
      "sketchup_ai_tutor/main"
    )
    extension.description = "读取当前 SketchUp 模型与界面截图，通过自建 URL + Key AI 接口提供分级建模指导。"
    extension.version = "0.2.0"
    extension.creator = "Local AI Tutor"
    extension.copyright = "2026"

    Sketchup.register_extension(extension, true)
    file_loaded(__FILE__)
  end
end
