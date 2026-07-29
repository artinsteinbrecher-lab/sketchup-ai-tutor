# frozen_string_literal: true

require "json"
require "fileutils"

module LocalSketchupAITutor
  module SettingsStore
    DEFAULTS = {
      "base_url" => "",
      "model" => "",
      "extra_headers" => "{}",
      "timeout_seconds" => 90,
      "temperature" => 0.2,
      "include_screenshot" => true,
      "screenshot_scope" => "window",
      "guidance_mode" => "guided",
      "learning_stage" => "beginner",
      "project_type" => "general"
    }.freeze

    module_function

    def settings_directory
      appdata = ENV["APPDATA"]
      appdata = Dir.home if appdata.nil? || appdata.empty?
      File.join(appdata, "SketchUpAITutor")
    end

    def settings_path
      File.join(settings_directory, "settings.json")
    end

    def load
      saved = {}
      if File.file?(settings_path)
        parsed = JSON.parse(File.read(settings_path, encoding: "UTF-8"))
        saved = parsed if parsed.is_a?(Hash)
      end
      DEFAULTS.merge(saved).merge("api_key_present" => !api_key.to_s.empty?)
    rescue JSON::ParserError, SystemCallError
      DEFAULTS.merge("api_key_present" => !api_key.to_s.empty?)
    end

    def save(values)
      FileUtils.mkdir_p(settings_directory)
      safe = DEFAULTS.merge(
        "base_url" => values["base_url"].to_s.strip,
        "model" => values["model"].to_s.strip,
        "extra_headers" => values["extra_headers"].to_s.strip,
        "timeout_seconds" => clamp_integer(values["timeout_seconds"], 10, 300, 90),
        "temperature" => clamp_float(values["temperature"], 0.0, 2.0, 0.2),
        "include_screenshot" => values["include_screenshot"] == true,
        "screenshot_scope" => allowed(values["screenshot_scope"], %w[window viewport], "window"),
        "guidance_mode" => allowed(values["guidance_mode"], %w[hint guided complete], "guided"),
        "learning_stage" => allowed(values["learning_stage"], %w[beginner foundation intermediate advanced], "beginner"),
        "project_type" => allowed(
          values["project_type"],
          %w[general landscape architecture interior furniture],
          "general"
        )
      )
      File.write(settings_path, JSON.pretty_generate(safe), mode: "w:UTF-8")
      self.api_key = values["api_key"].to_s unless values["api_key"].nil?
      safe.merge("api_key_present" => !api_key.to_s.empty?)
    end

    # The key deliberately stays in memory only. It is never written to SKP or disk.
    def api_key
      @api_key ||= ""
    end

    def api_key=(value)
      @api_key = value.to_s
    end

    def clear_key
      @api_key = ""
    end

    def clamp_integer(value, min, max, fallback)
      number = Integer(value)
      [[number, min].max, max].min
    rescue ArgumentError, TypeError
      fallback
    end

    def clamp_float(value, min, max, fallback)
      number = Float(value)
      [[number, min].max, max].min
    rescue ArgumentError, TypeError
      fallback
    end

    def allowed(value, choices, fallback)
      string = value.to_s
      choices.include?(string) ? string : fallback
    end
  end
end
