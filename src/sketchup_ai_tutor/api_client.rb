# frozen_string_literal: true

require "json"
require "net/http"
require "openssl"
require "uri"

module LocalSketchupAITutor
  module ApiClient
    module_function

    def ask(settings:, api_key:, system_prompt:, question:, context:, history:, images: [])
      validate_settings!(settings)
      uri = endpoint_uri(settings["base_url"])
      request = Net::HTTP::Post.new(uri.request_uri)
      request["Content-Type"] = "application/json"
      request["Accept"] = "application/json"
      request["Authorization"] = "Bearer #{api_key}" unless api_key.to_s.empty?
      apply_extra_headers(request, settings["extra_headers"])

      user_text = <<~TEXT
        用户问题：
        #{question}

        当前 SketchUp 结构化上下文：
        #{JSON.generate(context)}
      TEXT
      valid_images = images.to_a.select { |image| image.is_a?(Hash) && image["base64"] }
      user_content = if valid_images.any?
                       content_parts = [{ "type" => "text", "text" => user_text }]
                       valid_images.each do |image|
                         content_parts << {
                           "type" => "image_url",
                           "image_url" => {
                             "url" => "data:#{image['mime_type']};base64,#{image['base64']}",
                             "detail" => "high"
                           }
                         }
                       end
                       content_parts
                     else
                       user_text
                     end

      messages = [{ "role" => "system", "content" => system_prompt }]
      history.last(10).each do |message|
        role = message["role"].to_s
        next unless %w[user assistant].include?(role)

        messages << { "role" => role, "content" => message["content"].to_s[0, 12_000] }
      end
      messages << { "role" => "user", "content" => user_content }

      request.body = JSON.generate(
        "model" => settings["model"],
        "messages" => messages,
        "temperature" => settings["temperature"].to_f,
        "stream" => false
      )

      timeout = settings["timeout_seconds"].to_i
      response = perform(uri, request, timeout)
      unless response.is_a?(Net::HTTPSuccess)
        detail = response.body.to_s.encode("UTF-8", invalid: :replace, undef: :replace)[0, 700]
        raise "AI 接口返回 HTTP #{response.code}：#{detail}"
      end

      parsed = JSON.parse(response.body)
      content = parsed.dig("choices", 0, "message", "content")
      if content.is_a?(Array)
        content = content.filter_map { |item| item["text"] if item.is_a?(Hash) }.join("\n")
      end
      content = parsed["output_text"] if content.to_s.empty? && parsed["output_text"]
      raise "AI 接口响应中没有找到回答内容。" if content.to_s.strip.empty?

      content.to_s
    rescue JSON::ParserError => error
      raise "AI 接口返回了无法解析的 JSON：#{error.message}"
    rescue SocketError, Errno::ECONNREFUSED, Errno::ETIMEDOUT, Net::OpenTimeout, Net::ReadTimeout => error
      raise "无法连接 AI 中转站：#{error.message}"
    end

    def endpoint_uri(value)
      base = value.to_s.strip.sub(%r{/+\z}, "")
      raise "请填写 AI 中转站 URL。" if base.empty?

      unless base.end_with?("/chat/completions")
        base += base.end_with?("/v1") ? "/chat/completions" : "/v1/chat/completions"
      end
      uri = URI.parse(base)
      raise "AI URL 只支持 http 或 https。" unless %w[http https].include?(uri.scheme)
      raise "AI URL 缺少主机名。" if uri.host.to_s.empty?

      uri
    rescue URI::InvalidURIError => error
      raise "AI URL 格式不正确：#{error.message}"
    end

    def validate_settings!(settings)
      raise "请填写模型名称。" if settings["model"].to_s.strip.empty?

      endpoint_uri(settings["base_url"])
    end

    def apply_extra_headers(request, json)
      text = json.to_s.strip
      return if text.empty? || text == "{}"

      headers = JSON.parse(text)
      raise "额外请求头必须是 JSON 对象。" unless headers.is_a?(Hash)

      protected_names = %w[content-type content-length host]
      headers.each do |name, value|
        next if protected_names.include?(name.to_s.downcase)

        request[name.to_s] = value.to_s
      end
    rescue JSON::ParserError => error
      raise "额外请求头 JSON 无效：#{error.message}"
    end

    def perform(uri, request, timeout)
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = uri.scheme == "https"
      http.verify_mode = OpenSSL::SSL::VERIFY_PEER if http.use_ssl?
      http.open_timeout = [[timeout, 10].max, 300].min
      http.read_timeout = [[timeout, 10].max, 300].min
      http.write_timeout = [[timeout, 10].max, 300].min if http.respond_to?(:write_timeout=)
      http.request(request)
    end
  end
end
