# frozen_string_literal: true

module LocalSketchupAITutor
  module ActivityTracker
    MAX_EVENTS = 40

    class ToolsObserver < Sketchup::ToolsObserver
      def onActiveToolChanged(_tools, tool_name, tool_id)
        ActivityTracker.record("tool_changed", "#{tool_name} (#{tool_id})")
      end
    end

    class SelectionObserver < Sketchup::SelectionObserver
      def onSelectionBulkChange(selection)
        ActivityTracker.record("selection_changed", "选中 #{selection.length} 个对象")
      end

      def onSelectionCleared(_selection)
        ActivityTracker.record("selection_cleared", "已清除选择")
      end

      def onSelectedAdded(selection, entity)
        ActivityTracker.record("selection_added", "#{entity.typename}；当前 #{selection.length} 个")
      end

      def onSelectedRemoved(selection, entity)
        ActivityTracker.record("selection_removed", "#{entity.typename}；当前 #{selection.length} 个")
      end
    end

    class ModelObserver < Sketchup::ModelObserver
      def onTransactionCommit(_model)
        ActivityTracker.record("operation_commit", "完成一次模型操作")
      end

      def onTransactionUndo(_model)
        ActivityTracker.record("undo", "撤销")
      end

      def onTransactionRedo(_model)
        ActivityTracker.record("redo", "重做")
      end
    end

    class AppObserver < Sketchup::AppObserver
      def onNewModel(model)
        ActivityTracker.attach_to_model(model)
      end

      def onOpenModel(model)
        ActivityTracker.attach_to_model(model)
      end

      def onActivateModel(model)
        ActivityTracker.attach_to_model(model)
      end
    end

    module_function

    def start
      return if @started

      @events = []
      @tools_observer = ToolsObserver.new
      @selection_observer = SelectionObserver.new
      @model_observer = ModelObserver.new
      @app_observer = AppObserver.new
      Sketchup.add_observer(@app_observer)
      attach_to_model(Sketchup.active_model)
      @started = true
      record("tutor_loaded", "AI 教练已加载")
    end

    def attach_to_model(model)
      return unless model
      return if @attached_model.equal?(model)

      detach_current
      model.tools.add_observer(@tools_observer)
      model.selection.add_observer(@selection_observer)
      model.add_observer(@model_observer)
      @attached_model = model
      record("model_activated", model.title.to_s.empty? ? "未命名模型" : model.title.to_s)
    rescue StandardError => error
      record("observer_warning", error.message)
    end

    def detach_current
      return unless @attached_model

      @attached_model.tools.remove_observer(@tools_observer)
      @attached_model.selection.remove_observer(@selection_observer)
      @attached_model.remove_observer(@model_observer)
    rescue StandardError
      nil
    ensure
      @attached_model = nil
    end

    def record(type, detail)
      @events ||= []
      @events << {
        "time" => Time.now.strftime("%H:%M:%S"),
        "type" => type,
        "detail" => detail.to_s[0, 240]
      }
      @events.shift while @events.length > MAX_EVENTS
    end

    def recent(limit = 15)
      (@events || []).last(limit)
    end
  end
end
