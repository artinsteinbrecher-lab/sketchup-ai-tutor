# frozen_string_literal: true

require "cgi"
require "set"

module LocalSketchupAITutor
  module KnowledgeService
    MAX_DOCUMENT_CHARS = 2_400
    DEFAULT_LIMIT = 5

    TOOL_ALIASES = {
      "900" => %w[照片点 匹配照片],
      "10508" => %w[环绕 观察 轨道 旋转视角],
      "10509" => %w[缩放 放大 缩小 滚轮],
      "10520" => %w[漫游 行走 第一人称],
      "10523" => %w[平移 移动画面 手掌],
      "10525" => %w[绕轴观察 绕轴旋转],
      "10526" => %w[缩放窗口 框选放大],
      "21019" => %w[橡皮擦 删除 擦除 柔化 平滑],
      "21020" => %w[画线 直线 铅笔 闭合 共面 锁轴 推断],
      "21022" => %w[选择 选中 框选 取消选择],
      "21024" => %w[卷尺 测量 辅助线 参考线 缩放模型],
      "21027" => %w[套索 圈选],
      "21028" => %w[标记 图层 标签 tag layer],
      "21029" => %w[翻转 镜像 对称],
      "21031" => %w[手绘 自由曲线],
      "21041" => %w[推拉 推/拉 拉伸 挤出 厚度 开洞],
      "21048" => %w[移动 复制 阵列 等距复制 自动折叠],
      "21057" => %w[量角器 角度 辅助线 坡度],
      "21065" => %w[两点圆弧 圆弧],
      "21069" => %w[圆弧 弧线],
      "21070" => %w[扇形 饼形],
      "21071" => ["三点圆弧", "3点圆弧", "圆弧"],
      "21074" => %w[材质 颜色 油漆桶 采样 贴材质],
      "21094" => %w[矩形 长方形 方形],
      "21095" => %w[多边形 六边形],
      "21096" => %w[圆 圆形 分段],
      "21100" => %w[偏移 轮廓 内缩 外扩],
      "21126" => %w[轴线 坐标轴 原点 红轴 绿轴 蓝轴],
      "21129" => %w[旋转 角度 旋转复制 环形阵列],
      "21169" => %w[定位相机 相机高度 视点],
      "21236" => %w[调整比例 比例 尺寸校准],
      "21337" => %w[剖切面 剖面 截面],
      "21405" => %w[文字 注释 标注],
      "21410" => %w[尺寸 标注 尺寸线],
      "21494" => %w[视野 视角 焦距 透视],
      "21515" => %w[定位纹理 贴图 纹理位置 纹理缩放],
      "21525" => %w[路径跟随 跟随路径 放样 扫掠],
      "21940" => ["3D文字", "三维文字"],
      "23006" => %w[照片匹配 匹配照片],
      "24198" => %w[实体外壳 外壳],
      "24200" => %w[相交 实体相交],
      "24201" => %w[联合 实体联合 布尔并集],
      "24202" => %w[去除 实体减法 布尔差集],
      "24203" => %w[剪辑 修剪 实体修剪],
      "24204" => %w[拆分 实体拆分],
      "24223" => %w[旋转矩形 角度矩形]
    }.freeze

    CURATED_GUIDES = [
      {
        "id" => "guide_groups_components",
        "title" => "组与组件的选择原则",
        "keywords" => %w[组 组件 粘连 重复 构件 编辑 联动],
        "content" => "独立对象应先成组，防止原始边面与周围几何粘连；需要重复并联动修改的对象应做成组件。进入容器编辑后再修改内部边面。组件轴点、名称和插入点会影响替换、统计与复用。",
        "source_type" => "local_best_practice"
      },
      {
        "id" => "guide_tags",
        "title" => "未标记与标记规范",
        "keywords" => %w[标记 图层 标签 layer tag 未标记 隐藏 显示],
        "content" => "原始边和面应保持在“未标记/Untagged”，仅给组、组件等容器分配标记。标记主要控制可见性，不应代替组与组件隔离几何。复杂模型应配合大纲和标记文件夹管理。",
        "source_type" => "local_best_practice"
      },
      {
        "id" => "guide_face_orientation",
        "title" => "面方向与封闭实体检查",
        "keywords" => %w[反面 白面 蓝面 面方向 实体 封闭 空洞 裸边],
        "content" => "面正反方向会影响材质、渲染和实体判断。先切换单色样式检查反面，再使用“反转平面”或“统一平面方向”。封闭实体要求每条边恰好连接两个面，并避免内部多余面。",
        "source_type" => "local_best_practice"
      },
      {
        "id" => "guide_precision",
        "title" => "精确输入与推断控制",
        "keywords" => %w[精确 尺寸 测量框 数值 单位 锁轴 推断 对不齐],
        "content" => "执行画线、移动、推拉或旋转后可直接键入数值，不必先点击测量框。使用 Shift 锁定当前推断，使用方向键锁定红、绿、蓝轴。精确建模时应同时验证单位、吸附长度与参考点。",
        "source_type" => "local_best_practice"
      },
      {
        "id" => "guide_large_models",
        "title" => "大型模型性能管理",
        "keywords" => %w[卡顿 性能 很慢 面数 大模型 植物 组件 代理 清理],
        "content" => "优先减少高面数组件和重复材质，重复对象使用组件；编辑时关闭不需要的标记与阴影，使用简化代理替代高精度植物或家具。交付副本前清理未使用组件、材质和样式。",
        "source_type" => "local_best_practice"
      },
      {
        "id" => "guide_landscape",
        "title" => "园林景观建模顺序",
        "keywords" => %w[园林 景观 场地 地形 园路 绿地 建筑 水体 植物 等高线],
        "content" => "园林项目建议依次完成单位与坐标校核、底图分组锁定、场地边界、地形、道路与铺装、建筑和构筑物、水体、植物代理、材质与场景。道路边界应先保证闭合共面，再生成面并处理高程。",
        "source_type" => "local_best_practice"
      },
      {
        "id" => "guide_cad_import",
        "title" => "CAD 底图导入检查",
        "keywords" => %w[CAD DWG 导入 底图 比例 单位 原点 图层 线稿],
        "content" => "导入 CAD 后先检查单位与一条已知尺寸，再清理无关图层和远离原点的对象。把底图整体成组、命名并锁定，不要直接在散乱 CAD 线段上建立最终模型。闭合边界可在独立组内重新描绘。",
        "source_type" => "local_best_practice"
      },
      {
        "id" => "guide_scenes_delivery",
        "title" => "场景与交付检查",
        "keywords" => %w[场景 样式 剖面 出图 导出 动画 交付],
        "content" => "场景应明确保存相机、标记可见性、样式、剖切面与阴影状态。交付前逐个更新和检查场景，确认没有意外隐藏对象、活动剖面错误或相机跳变，并在副本中清理未使用资源。",
        "source_type" => "local_best_practice"
      }
    ].freeze

    STOP_GRAMS = Set.new(%w[
      怎么 如何 什么 为什么 可以 能够 不能 无法 当前 这个 那个 我的 模型
      工具 操作 一下 帮我 请问 相关 进行 使用 时候 需要
    ]).freeze

    module_function

    def status
      docs = official_documents
      {
        "available" => !docs.empty?,
        "official_document_count" => docs.length,
        "curated_guide_count" => CURATED_GUIDES.length,
        "locale" => Sketchup.get_locale,
        "source_name" => "SketchUp 2024 内置简体中文工具帮助",
        "root" => help_root ? help_root.tr("\\", "/") : nil
      }
    end

    def retrieve(question:, context:, limit: DEFAULT_LIMIT)
      query = normalize(question)
      active_tool_id = context.dig("active_tool", "id").to_s
      issue_text = context.dig("model_checks", "issues").to_a.map { |issue| issue["title"] }.join(" ")
      selection_text = context.dig("selection", "type_counts").to_h.keys.join(" ")
      expanded_query = "#{query} #{normalize(issue_text)} #{normalize(selection_text)}"
      grams = query_grams(query)

      official_scored = official_documents.map do |document|
        score, reasons = score_official(document, query, expanded_query, grams, active_tool_id)
        [score, reasons, document]
      end
      official_scored.select! { |score, _reasons, _document| score > 0 }
      official_scored.sort_by! { |score, _reasons, _document| -score }

      curated_scored = CURATED_GUIDES.map do |guide|
        score, reasons = score_curated(guide, expanded_query)
        [score, reasons, guide]
      end
      curated_scored.select! { |score, _reasons, _guide| score > 0 }
      curated_scored.sort_by! { |score, _reasons, _guide| -score }

      selected = []
      official_scored.first([limit, 4].min).each { |entry| selected << build_hit(*entry) }
      remaining = limit - selected.length
      curated_scored.first([remaining, 2].min).each { |entry| selected << build_hit(*entry) } if remaining > 0
      selected.sort_by! { |hit| -hit["score"] }

      {
        "status" => status,
        "hits" => selected,
        "query" => question.to_s[0, 500]
      }
    end

    def prompt_payload(result)
      {
        "source_policy" => "official_local 表示 SketchUp 2024 本机官方中文工具帮助；local_best_practice 表示本扩展编写的实践建议。",
        "hits" => result.fetch("hits", []).map do |hit|
          {
            "id" => hit["id"],
            "title" => hit["title"],
            "source_type" => hit["source_type"],
            "article_url" => hit["article_url"],
            "match_reasons" => hit["match_reasons"],
            "content" => hit["content"].to_s[0, MAX_DOCUMENT_CHARS]
          }
        end
      }
    end

    def public_hits(result)
      result.fetch("hits", []).map do |hit|
        {
          "id" => hit["id"],
          "title" => hit["title"],
          "source_type" => hit["source_type"],
          "article_url" => hit["article_url"],
          "match_reasons" => hit["match_reasons"]
        }
      end
    end

    def official_documents
      return @official_documents if @official_documents

      root = help_root
      @official_documents = []
      return @official_documents unless root && File.directory?(root)

      pattern = File.join(root, "tool", "*", "index.html")
      @official_documents = Dir.glob(pattern).filter_map { |path| parse_help_file(path) }
      @official_documents.sort_by! { |document| document["tool_id"].to_i }
      @official_documents
    end

    def help_root
      return @help_root if defined?(@help_root)

      candidates = []
      locale = Sketchup.get_locale.to_s
      ["resources/#{locale}/helpcontent/tool/21020/", "resources/zh-cn/helpcontent/tool/21020/",
       "resources/en-US/helpcontent/tool/21020/"].each do |directory|
        found = Sketchup.find_support_file("index.html", directory)
        next unless found && File.file?(found)

        candidates << File.dirname(File.dirname(File.dirname(found)))
      rescue StandardError
        next
      end

      begin
        resource_path = Sketchup.get_resource_path("helpcontent")
        candidates << File.join(resource_path, "helpcontent") if resource_path
      rescue StandardError
        nil
      end

      @help_root = candidates.find do |candidate|
        File.file?(File.join(candidate, "tool", "21020", "index.html"))
      end
    end

    def parse_help_file(path)
      html = File.read(path, encoding: "UTF-8")
      title = html[/<title>\s*(.*?)\s*<\/title>/mi, 1].to_s
      title = clean_inline_html(title)
      return nil if title.empty?

      article_id = html[/modifyAnchor\([^,]+,\s*"(\d+)"\s*\)/, 1]
      tool_id = File.basename(File.dirname(path))
      text = html_to_text(html)
      {
        "id" => "official_tool_#{tool_id}",
        "tool_id" => tool_id,
        "title" => title,
        "content" => text,
        "article_id" => article_id,
        "article_url" => article_id ? "https://help.sketchup.com/en/article/#{article_id}" : nil,
        "source_type" => "official_local"
      }
    rescue SystemCallError, EncodingError
      nil
    end

    def html_to_text(html)
      value = html.dup
      value.gsub!(%r{<script\b.*?</script>}mi, " ")
      value.gsub!(%r{<style\b.*?</style>}mi, " ")
      value.gsub!(%r{<img\b[^>]*>}mi, " ")
      value.gsub!(%r{<(?:p|div|ul|ol|li|br|h1|h2|h3)\b[^>]*>}mi, "\n")
      value.gsub!(%r{</(?:p|div|ul|ol|li|h1|h2|h3)>}mi, "\n")
      value.gsub!(%r{<[^>]+>}m, " ")
      value = CGI.unescapeHTML(value)
      value.gsub!(/\r/, "")
      value.gsub!(/[ \t\u00A0]+/, " ")
      value.gsub!(/\n\s*\n+/, "\n")
      value.strip
    end

    def clean_inline_html(value)
      CGI.unescapeHTML(value.to_s.gsub(%r{<[^>]+>}, " ")).gsub(/\s+/, " ").strip
    end

    def score_official(document, query, expanded_query, grams, active_tool_id)
      score = 0.0
      reasons = []
      tool_id = document["tool_id"]
      title = normalize(document["title"])
      content = normalize(document["content"])
      title_core = title.gsub("工具", "").gsub("/", "")

      if tool_id == active_tool_id
        score += 22
        reasons << "当前活动工具"
      end
      unless title_core.empty?
        if query.include?(title_core)
          score += 90
          reasons << "问题直接提到#{document['title']}"
        elsif expanded_query.include?(title_core)
          score += 35
          reasons << "当前状态关联#{document['title']}"
        end
      end

      aliases = TOOL_ALIASES.fetch(tool_id, [])
      matched_aliases = aliases.select { |term| query.include?(normalize(term)) }
      if matched_aliases.any?
        score += 72 + ([matched_aliases.length, 3].min * 8)
        reasons << "关键词：#{matched_aliases.first(3).join('、')}"
      end

      gram_score = 0.0
      grams.each do |gram|
        if title.include?(gram)
          gram_score += 6
        elsif content.include?(gram)
          gram_score += 0.7
        end
      end
      gram_score = [gram_score, 22].min
      if gram_score >= 3
        score += gram_score
        reasons << "正文语义匹配"
      end
      [score.round(2), reasons.uniq]
    end

    def score_curated(guide, expanded_query)
      matches = guide["keywords"].select { |keyword| expanded_query.include?(normalize(keyword)) }
      return [0, []] if matches.empty?

      score = 28 + ([matches.length, 5].min * 9)
      [score, ["实践主题：#{matches.first(4).join('、')}"]]
    end

    def build_hit(score, reasons, document)
      document.merge(
        "score" => score,
        "match_reasons" => reasons
      )
    end

    def query_grams(query)
      compact = query.gsub(/[^\p{Han}A-Za-z0-9]+/u, "")
      grams = Set.new
      (2..4).each do |length|
        next if compact.length < length

        0.upto(compact.length - length) do |index|
          gram = compact[index, length]
          grams << gram unless STOP_GRAMS.include?(gram)
        end
      end
      grams.to_a.first(160)
    end

    def normalize(value)
      value.to_s.downcase
           .encode("UTF-8", invalid: :replace, undef: :replace)
           .gsub(/[[:space:]\p{Punct}，。！？；：“”‘’（）【】《》、]+/u, "")
    rescue StandardError
      ""
    end
  end
end
