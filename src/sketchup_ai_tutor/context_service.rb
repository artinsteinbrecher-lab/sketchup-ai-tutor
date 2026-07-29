# frozen_string_literal: true

require "time"

module LocalSketchupAITutor
  module ContextService
    ENTITY_LIMIT = 8_000
    MAX_SELECTION_DETAILS = 30
    MAX_DEPTH = 8

    UNIT_NAMES = {
      0 => "英寸",
      1 => "英尺",
      2 => "毫米",
      3 => "厘米",
      4 => "米",
      5 => "码"
    }.freeze

    module_function

    def collect(include_details = true)
      model = Sketchup.active_model
      tools = model.tools
      counts, scan = scan_entities(model.entities)
      selection = model.selection

      context = {
        "captured_at" => Time.now.iso8601,
        "application" => {
          "name" => "SketchUp",
          "version" => Sketchup.version,
          "version_number" => Sketchup.version_number,
          "locale" => Sketchup.get_locale,
          "platform" => Sketchup.platform.to_s
        },
        "model" => model_summary(model, counts),
        "active_tool" => {
          "name" => safe_call { tools.active_tool_name },
          "id" => safe_call { tools.active_tool_id }
        },
        "selection" => {
          "count" => selection.length,
          "type_counts" => type_counts(selection.to_a),
          "items" => include_details ? selection.to_a.first(MAX_SELECTION_DETAILS).map { |entity| entity_summary(entity) } : []
        },
        "camera" => camera_summary(model.active_view.camera),
        "recent_actions" => ActivityTracker.recent,
        "model_checks" => build_checks(model, scan)
      }

      if include_details
        context["tags"] = model.layers.to_a.map do |layer|
          {
            "name" => safe_text(layer.display_name),
            "visible" => layer.visible?,
            "folder" => safe_call { layer.folder&.name }
          }
        end
        context["materials"] = model.materials.to_a.first(100).map do |material|
          {
            "name" => safe_text(material.display_name),
            "color" => safe_call { material.color.to_s },
            "has_texture" => !material.texture.nil?
          }
        end
        context["scenes"] = model.pages.to_a.first(100).map do |page|
          { "name" => safe_text(page.name), "selected" => page.equal?(model.pages.selected_page) }
        end
      end

      context
    end

    def model_summary(model, counts)
      units = model.options["UnitsOptions"]
      path = model.path.to_s
      {
        "title" => safe_text(model.title.to_s.empty? ? "未命名模型" : model.title),
        "file_name" => path.empty? ? nil : File.basename(path),
        "modified" => model.modified?,
        "active_edit_depth" => model.active_path ? model.active_path.length : 0,
        "units" => {
          "length_unit" => UNIT_NAMES.fetch(units["LengthUnit"], units["LengthUnit"].to_s),
          "length_format" => units["LengthFormat"],
          "precision" => units["LengthPrecision"],
          "snap_enabled" => units["EnableLengthSnapping"],
          "snap_length" => safe_call { Sketchup.format_length(units["SnapLength"]) }
        },
        "bounds" => bounds_summary(model.bounds),
        "entity_counts" => counts,
        "definition_count" => model.definitions.length,
        "material_count" => model.materials.length,
        "tag_count" => model.layers.length,
        "scene_count" => model.pages.length
      }
    end

    def scan_entities(root_entities)
      counts = Hash.new(0)
      scan = {
        "scanned" => 0,
        "truncated" => false,
        "top_level_loose_edges" => 0,
        "top_level_loose_faces" => 0,
        "raw_geometry_on_non_default_tag" => 0,
        "hidden_entities" => 0,
        "unnamed_groups" => 0,
        "unnamed_components" => 0
      }

      stack = root_entities.to_a.reverse.map { |entity| [entity, 0, true] }
      until stack.empty?
        entity, depth, top_level = stack.pop
        scan["scanned"] += 1
        if scan["scanned"] > ENTITY_LIMIT
          scan["truncated"] = true
          break
        end

        typename = entity.typename.to_s
        counts[typename] += 1
        scan["hidden_entities"] += 1 if safe_call(false) { entity.hidden? }

        if entity.is_a?(Sketchup::Edge) || entity.is_a?(Sketchup::Face)
          scan["top_level_loose_edges"] += 1 if top_level && entity.is_a?(Sketchup::Edge)
          scan["top_level_loose_faces"] += 1 if top_level && entity.is_a?(Sketchup::Face)
          layer_name = safe_call("") { entity.layer.name }
          unless layer_name == "Layer0" || layer_name == "Untagged" || layer_name.empty?
            scan["raw_geometry_on_non_default_tag"] += 1
          end
        elsif entity.is_a?(Sketchup::Group)
          scan["unnamed_groups"] += 1 if entity.name.to_s.strip.empty?
          if depth < MAX_DEPTH
            entity.entities.to_a.reverse_each { |child| stack << [child, depth + 1, false] }
          end
        elsif entity.is_a?(Sketchup::ComponentInstance)
          scan["unnamed_components"] += 1 if entity.name.to_s.strip.empty? && entity.definition.name.to_s.strip.empty?
          if depth < MAX_DEPTH
            entity.definition.entities.to_a.reverse_each { |child| stack << [child, depth + 1, false] }
          end
        end
      end

      [counts.sort.to_h, scan]
    end

    def build_checks(model, scan)
      issues = []
      if scan["top_level_loose_edges"] > 0 || scan["top_level_loose_faces"] > 0
        issues << {
          "severity" => "warning",
          "code" => "loose_top_level_geometry",
          "title" => "顶层存在未成组几何",
          "detail" => "检测到 #{scan['top_level_loose_edges']} 条边、#{scan['top_level_loose_faces']} 个面直接位于模型顶层，容易相互粘连。"
        }
      end
      if scan["raw_geometry_on_non_default_tag"] > 0
        issues << {
          "severity" => "warning",
          "code" => "raw_geometry_tagged",
          "title" => "原始边面使用了非默认标记",
          "detail" => "检测到 #{scan['raw_geometry_on_non_default_tag']} 个边或面不在“未标记/Untagged”上。建议只给组和组件分配标记。"
        }
      end
      if scan["unnamed_groups"] + scan["unnamed_components"] > 5
        issues << {
          "severity" => "info",
          "code" => "unnamed_containers",
          "title" => "较多组或组件没有名称",
          "detail" => "检测到 #{scan['unnamed_groups']} 个未命名组、#{scan['unnamed_components']} 个未命名组件实例。复杂项目建议建立命名规则。"
        }
      end
      unused_definitions = model.definitions.to_a.count do |definition|
        !safe_call(false) { definition.group? } &&
          !safe_call(false) { definition.image? } &&
          definition.instances.empty?
      end
      if unused_definitions > 0
        issues << {
          "severity" => "info",
          "code" => "unused_definitions",
          "title" => "存在未使用的组件定义",
          "detail" => "检测到 #{unused_definitions} 个未使用组件定义；交付前可考虑清理未使用项。"
        }
      end
      if scan["truncated"]
        issues << {
          "severity" => "info",
          "code" => "scan_truncated",
          "title" => "大型模型采用抽样检查",
          "detail" => "实体超过 #{ENTITY_LIMIT} 个，本次结构检查已截断，以避免阻塞 SketchUp。"
        }
      end
      issues << {
        "severity" => "ok",
        "code" => "basic_checks_ok",
        "title" => "基础结构检查未发现明显问题",
        "detail" => "仍需结合视图检查面方向、尺寸、构造关系和视觉表达。"
      } if issues.empty?

      {
        "issues" => issues,
        "metrics" => scan
      }
    end

    def entity_summary(entity)
      summary = {
        "type" => entity.typename.to_s,
        "persistent_id" => safe_call { entity.persistent_id },
        "name" => safe_text(safe_call("") { entity.name }),
        "tag" => safe_text(safe_call("") { entity.layer.display_name }),
        "hidden" => safe_call(false) { entity.hidden? },
        "locked" => safe_call(false) { entity.locked? },
        "material" => safe_text(safe_call("") { entity.material&.display_name }),
        "bounds" => safe_call { bounds_summary(entity.bounds) }
      }

      case entity
      when Sketchup::Edge
        summary["length"] = safe_call { Sketchup.format_length(entity.length) }
        summary["soft"] = entity.soft?
        summary["smooth"] = entity.smooth?
      when Sketchup::Face
        summary["area"] = safe_call { format_area(entity.area) }
        summary["front_material"] = safe_text(safe_call("") { entity.material&.display_name })
        summary["back_material"] = safe_text(safe_call("") { entity.back_material&.display_name })
        summary["edge_count"] = entity.edges.length
      when Sketchup::Group
        summary["entity_count"] = entity.entities.length
        summary["manifold"] = safe_call { entity.manifold? }
      when Sketchup::ComponentInstance
        summary["definition"] = safe_text(entity.definition.name)
        summary["instance_count"] = entity.definition.instances.length
        summary["entity_count"] = entity.definition.entities.length
        summary["manifold"] = safe_call { entity.manifold? }
      end
      summary
    end

    def camera_summary(camera)
      {
        "perspective" => camera.perspective?,
        "two_point_perspective" => safe_call(false) { camera.is_2d? },
        "eye" => point_summary(camera.eye),
        "target" => point_summary(camera.target),
        "direction" => vector_summary(camera.direction),
        "field_of_view" => safe_call { camera.fov }
      }
    end

    def bounds_summary(bounds)
      return nil unless bounds && bounds.valid?

      {
        "width" => Sketchup.format_length(bounds.width),
        "depth" => Sketchup.format_length(bounds.depth),
        "height" => Sketchup.format_length(bounds.height),
        "center" => point_summary(bounds.center)
      }
    end

    def point_summary(point)
      {
        "x" => Sketchup.format_length(point.x),
        "y" => Sketchup.format_length(point.y),
        "z" => Sketchup.format_length(point.z)
      }
    end

    def vector_summary(vector)
      { "x" => vector.x.round(5), "y" => vector.y.round(5), "z" => vector.z.round(5) }
    end

    def type_counts(entities)
      result = Hash.new(0)
      entities.each { |entity| result[entity.typename.to_s] += 1 }
      result.sort.to_h
    end

    def format_area(square_inches)
      square_meters = square_inches.to_f * 0.00064516
      "#{square_meters.round(4)} m²"
    end

    def safe_text(value)
      value.to_s.encode("UTF-8", invalid: :replace, undef: :replace).strip[0, 300]
    rescue StandardError
      ""
    end

    def safe_call(fallback = nil)
      yield
    rescue StandardError
      fallback
    end
  end
end
