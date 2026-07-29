# frozen_string_literal: true

require "base64"
require "fileutils"
require "open3"
require "tmpdir"

module LocalSketchupAITutor
  module CaptureService
    module_function

    def capture(scope)
      scope == "viewport" ? capture_viewport : capture_window
    end

    def capture_viewport
      path = temporary_png_path("viewport")
      options = {
        filename: path,
        width: 1_400,
        height: 900,
        antialias: true,
        compression: 0.85,
        transparent: false
      }
      success = Sketchup.active_model.active_view.write_image(options)
      raise "无法截取当前建模视口。" unless success && File.file?(path)

      encode_png(path, "viewport")
    ensure
      File.delete(path) if path && File.file?(path)
    end

    def capture_window
      path = temporary_png_path("window")
      script = File.join(__dir__, "scripts", "capture_window.ps1")
      raise "缺少窗口截图脚本。" unless File.file?(script)

      stdout, stderr, status = Open3.capture3(
        "powershell.exe",
        "-NoProfile",
        "-ExecutionPolicy",
        "Bypass",
        "-File",
        script,
        "-ProcessId",
        Process.pid.to_s,
        "-OutputPath",
        path,
        "-MaxWidth",
        "1600"
      )
      unless status.success? && File.file?(path)
        detail = stderr.to_s.strip
        detail = stdout.to_s.strip if detail.empty?
        raise "无法截取 SketchUp 窗口：#{detail[0, 300]}"
      end

      encode_png(path, "window")
    ensure
      File.delete(path) if path && File.file?(path)
    end

    def encode_png(path, scope)
      bytes = File.binread(path)
      raise "截图文件过大。" if bytes.bytesize > 12 * 1024 * 1024

      {
        "mime_type" => "image/png",
        "scope" => scope,
        "bytes" => bytes.bytesize,
        "base64" => Base64.strict_encode64(bytes)
      }
    end

    def temporary_png_path(label)
      File.join(
        Dir.tmpdir,
        "sketchup_ai_tutor_#{label}_#{Process.pid}_#{(Time.now.to_f * 1000).to_i}.png"
      )
    end
  end
end
