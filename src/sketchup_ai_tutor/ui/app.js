(function () {
  "use strict";

  const state = {
    settings: {},
    curriculum: null,
    knowledge: null,
    learningProfile: null,
    context: null,
    reference: { attached: false },
    busy: false,
    toastTimer: null
  };

  const el = {};

  function $(id) {
    return document.getElementById(id);
  }

  function bindElements() {
    [
      "connectionBadge", "conversation", "question", "guidanceMode",
      "includeScreenshot", "sendQuestion", "refreshContext", "healthRefresh",
      "chooseReference", "resetHistory", "referenceChip", "referenceName",
      "clearReference", "knowledgeStrip", "knowledgeText", "modelSummary",
      "healthIssues", "contextJson", "progressText", "learningStage",
      "learningDiagnosis", "curriculumCards", "baseUrl",
      "apiKey", "modelName", "projectType", "screenshotScope",
      "timeoutSeconds", "temperature", "extraHeaders", "saveSettings",
      "testConnection", "clearKey", "keyHint", "statusText", "versionText",
      "toast"
    ].forEach((id) => {
      el[id] = $(id);
    });
  }

  function bindEvents() {
    document.querySelectorAll(".tab").forEach((button) => {
      button.addEventListener("click", () => openTab(button.dataset.tab));
    });
    el.sendQuestion.addEventListener("click", sendQuestion);
    el.question.addEventListener("keydown", (event) => {
      if (event.key === "Enter" && event.ctrlKey) {
        event.preventDefault();
        sendQuestion();
      }
    });
    el.refreshContext.addEventListener("click", refreshContext);
    el.healthRefresh.addEventListener("click", refreshContext);
    el.chooseReference.addEventListener("click", () => callSketchup("choose_reference"));
    el.clearReference.addEventListener("click", () => callSketchup("clear_reference"));
    el.resetHistory.addEventListener("click", () => callSketchup("reset_history"));
    el.saveSettings.addEventListener("click", saveSettings);
    el.testConnection.addEventListener("click", testConnection);
    el.clearKey.addEventListener("click", () => callSketchup("clear_key"));
    el.learningStage.addEventListener("change", () => {
      state.settings.learning_stage = el.learningStage.value;
      renderCurriculum();
    });
    el.guidanceMode.addEventListener("change", () => {
      state.settings.guidance_mode = el.guidanceMode.value;
    });
    el.includeScreenshot.addEventListener("change", () => {
      state.settings.include_screenshot = el.includeScreenshot.checked;
    });
  }

  function openTab(name) {
    document.querySelectorAll(".tab").forEach((button) => {
      button.classList.toggle("active", button.dataset.tab === name);
    });
    document.querySelectorAll(".panel").forEach((panel) => {
      panel.classList.toggle("active", panel.id === `tab-${name}`);
    });
  }

  function callSketchup(method, payload) {
    if (!window.sketchup || typeof window.sketchup[method] !== "function") {
      showToast("此页面需要在 SketchUp 内运行。");
      return;
    }
    if (payload === undefined) {
      window.sketchup[method]();
    } else {
      window.sketchup[method](JSON.stringify(payload));
    }
  }

  function collectSettings() {
    const settings = {
      base_url: el.baseUrl.value.trim(),
      model: el.modelName.value.trim(),
      extra_headers: el.extraHeaders.value.trim() || "{}",
      timeout_seconds: Number(el.timeoutSeconds.value || 90),
      temperature: Number(el.temperature.value || 0.2),
      include_screenshot: el.includeScreenshot.checked,
      screenshot_scope: el.screenshotScope.value,
      guidance_mode: el.guidanceMode.value,
      learning_stage: el.learningStage.value,
      project_type: el.projectType.value
    };
    if (el.apiKey.value.length > 0) {
      settings.api_key = el.apiKey.value;
    }
    return settings;
  }

  function applySettings(settings) {
    state.settings = Object.assign({}, state.settings, settings || {});
    el.baseUrl.value = state.settings.base_url || "";
    el.modelName.value = state.settings.model || "";
    el.extraHeaders.value = state.settings.extra_headers || "{}";
    el.timeoutSeconds.value = state.settings.timeout_seconds || 90;
    el.temperature.value = state.settings.temperature ?? 0.2;
    el.includeScreenshot.checked = state.settings.include_screenshot !== false;
    el.screenshotScope.value = state.settings.screenshot_scope || "window";
    el.guidanceMode.value = state.settings.guidance_mode || "guided";
    el.learningStage.value = state.settings.learning_stage || "beginner";
    el.projectType.value = state.settings.project_type || "general";
    el.apiKey.value = "";
    if (state.settings.api_key_present) {
      el.apiKey.placeholder = "当前会话已设置；留空保持不变";
      el.keyHint.textContent = "Key 已存在于当前 SketchUp 会话内存中，不会写入 SKP 或磁盘。";
    } else {
      el.apiKey.placeholder = "仅保留在当前 SketchUp 会话";
      el.keyHint.textContent = "Key 不会写入 SKP，也不会明文保存到磁盘。";
    }
    updateConnectionBadge();
  }

  function updateConnectionBadge() {
    const ready = Boolean(el.baseUrl.value.trim() && el.modelName.value.trim());
    el.connectionBadge.textContent = ready ? "接口已配置" : "未配置";
    el.connectionBadge.classList.toggle("ready", ready);
    el.connectionBadge.classList.toggle("muted", !ready);
  }

  function saveSettings() {
    setStatus("正在保存设置…");
    callSketchup("save_settings", collectSettings());
  }

  function testConnection() {
    if (!el.baseUrl.value.trim() || !el.modelName.value.trim()) {
      showToast("请先填写中转站 URL 和模型名称。");
      openTab("settings");
      return;
    }
    callSketchup("test_connection", collectSettings());
  }

  function sendQuestion() {
    const question = el.question.value.trim();
    if (!question) {
      showToast("请先输入问题。");
      return;
    }
    if (!el.baseUrl.value.trim() || !el.modelName.value.trim()) {
      showToast("请先配置中转站 URL 和模型名称。");
      openTab("settings");
      return;
    }
    appendMessage("user", "你", question);
    el.question.value = "";
    callSketchup("ask", {
      question,
      settings: collectSettings()
    });
  }

  function refreshContext() {
    setStatus("正在读取当前模型…");
    callSketchup("refresh_context");
  }

  function appendMessage(type, author, content, sources) {
    const article = document.createElement("article");
    article.className = `message ${type}`;
    const heading = document.createElement("div");
    heading.className = "message-author";
    heading.textContent = author;
    const body = document.createElement("div");
    body.className = "message-body";
    body.innerHTML = renderSimpleMarkdown(content);
    article.appendChild(heading);
    article.appendChild(body);
    if (Array.isArray(sources) && sources.length > 0) {
      const sourceList = document.createElement("div");
      sourceList.className = "message-sources";
      sources.forEach((source) => {
        const official = source.source_type === "official_local";
        const chip = document.createElement(official && source.article_url ? "button" : "span");
        chip.className = `source-chip ${official ? "official" : "local"}`;
        chip.textContent = `${official ? "官方帮助" : "本地实践"} · ${source.title || ""}`;
        if (official && source.article_url) {
          chip.type = "button";
          chip.title = (source.match_reasons || []).join("；");
          chip.addEventListener("click", () => callSketchup("open_source", source.article_url));
        }
        sourceList.appendChild(chip);
      });
      article.appendChild(sourceList);
    }
    el.conversation.appendChild(article);
    el.conversation.scrollTop = el.conversation.scrollHeight;
  }

  function renderSimpleMarkdown(value) {
    const escaped = escapeHtml(String(value || ""));
    const lines = escaped.split(/\r?\n/);
    let inList = false;
    let result = "";
    lines.forEach((line) => {
      const bullet = line.match(/^\s*[-*]\s+(.+)$/);
      const numbered = line.match(/^\s*\d+[.)]\s+(.+)$/);
      if (bullet || numbered) {
        if (!inList) {
          result += "<ul>";
          inList = true;
        }
        result += `<li>${inlineMarkdown((bullet || numbered)[1])}</li>`;
        return;
      }
      if (inList) {
        result += "</ul>";
        inList = false;
      }
      if (/^###\s+/.test(line)) {
        result += `<h3>${inlineMarkdown(line.replace(/^###\s+/, ""))}</h3>`;
      } else if (/^##?\s+/.test(line)) {
        result += `<h3>${inlineMarkdown(line.replace(/^##?\s+/, ""))}</h3>`;
      } else if (line.trim() === "") {
        result += "<br>";
      } else {
        result += `<div>${inlineMarkdown(line)}</div>`;
      }
    });
    if (inList) {
      result += "</ul>";
    }
    return result;
  }

  function inlineMarkdown(value) {
    return value
      .replace(/\*\*([^*]+)\*\*/g, "<strong>$1</strong>")
      .replace(/`([^`]+)`/g, "<code>$1</code>");
  }

  function escapeHtml(value) {
    return value
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;")
      .replace(/'/g, "&#039;");
  }

  function renderContext(context) {
    state.context = context;
    el.contextJson.textContent = JSON.stringify(context, null, 2);
    const model = context.model || {};
    const counts = model.entity_counts || {};
    const dimensions = model.bounds || {};
    const metrics = [
      ["模型", model.title || "未命名"],
      ["选中对象", String(context.selection?.count ?? 0)],
      ["边 / 面", `${counts.Edge || 0} / ${counts.Face || 0}`],
      ["组 / 组件", `${counts.Group || 0} / ${counts.ComponentInstance || 0}`],
      ["模型范围", dimensions.width ? `${dimensions.width} × ${dimensions.depth} × ${dimensions.height}` : "空模型"],
      ["当前工具", context.active_tool?.name || "未知"]
    ];
    if (context.knowledge_status) {
      renderKnowledge(context.knowledge_status);
    }
    if (context.learning_profile) {
      renderLearningProfile(context.learning_profile);
    }
    el.modelSummary.innerHTML = "";
    metrics.forEach(([label, value]) => {
      const card = document.createElement("div");
      card.className = "metric";
      card.innerHTML = `<div class="metric-label">${escapeHtml(label)}</div><div class="metric-value">${escapeHtml(value)}</div>`;
      el.modelSummary.appendChild(card);
    });

    const issues = context.model_checks?.issues || [];
    el.healthIssues.innerHTML = "";
    issues.forEach((issue) => {
      const card = document.createElement("div");
      card.className = `issue ${issue.severity || "info"}`;
      card.innerHTML = `<div class="issue-title">${escapeHtml(issue.title || "")}</div><div class="issue-detail">${escapeHtml(issue.detail || "")}</div>`;
      el.healthIssues.appendChild(card);
    });
    if (issues.length === 0) {
      el.healthIssues.innerHTML = '<div class="empty-state">没有返回检查结果。</div>';
    }
    setStatus("已读取当前模型和选区。");
  }

  function renderKnowledge(knowledge) {
    state.knowledge = knowledge || {};
    const available = Boolean(state.knowledge.available);
    el.knowledgeStrip.classList.toggle("ready", available);
    el.knowledgeStrip.classList.toggle("error", !available);
    el.knowledgeText.textContent = available
      ? `离线官方资料已就绪：${state.knowledge.official_document_count || 0} 个工具条目＋${state.knowledge.curated_guide_count || 0} 个实践指南`
      : "未找到本机 SketchUp 中文帮助资料；回答将只使用模型状态和基础教学规则。";
  }

  function renderLearningProfile(profile) {
    state.learningProfile = profile || null;
    if (!state.learningProfile) {
      return;
    }
    const needs = state.learningProfile.detected_learning_needs || [];
    const nextLesson = state.learningProfile.next_lesson;
    const fragments = [
      `当前完成度：${state.learningProfile.stage_completion || "0/0"}`,
      `建议阶段：${state.learningProfile.recommended_stage_name || "未判断"}`
    ];
    if (nextLesson?.title) {
      fragments.push(`下一课：${nextLesson.title}`);
    }
    if (needs.length > 0) {
      fragments.push(`优先补强：${needs.join("；")}`);
    }
    el.learningDiagnosis.textContent = fragments.join("。");
  }

  function renderReference(reference) {
    state.reference = reference || { attached: false };
    const attached = Boolean(state.reference.attached);
    el.referenceChip.classList.toggle("hidden", !attached);
    if (attached) {
      const kind = state.reference.kind === "image" ? "图片" : "文本";
      el.referenceName.textContent = `${kind}参考：${state.reference.name}`;
    }
  }

  function renderCurriculum() {
    if (!state.curriculum) {
      return;
    }
    const stageKey = el.learningStage.value || "beginner";
    const stage = state.curriculum.stages?.[stageKey];
    if (!stage) {
      return;
    }
    const completed = new Set(state.curriculum.progress?.completed_lessons || []);
    el.progressText.textContent = `已完成 ${state.curriculum.completed_count || 0} / ${state.curriculum.lesson_count || 0} 课；${stage.goal}`;
    el.curriculumCards.innerHTML = "";
    stage.lessons.forEach((lesson) => {
      const label = document.createElement("label");
      label.className = `lesson ${completed.has(lesson.id) ? "completed" : ""}`;
      const checkbox = document.createElement("input");
      checkbox.type = "checkbox";
      checkbox.checked = completed.has(lesson.id);
      checkbox.addEventListener("change", () => {
        callSketchup("mark_lesson", {
          lesson_id: lesson.id,
          completed: checkbox.checked
        });
      });
      const content = document.createElement("div");
      content.innerHTML = `<div class="lesson-title">${escapeHtml(lesson.title)}</div><div class="lesson-task">${escapeHtml(lesson.task)}</div>`;
      label.appendChild(checkbox);
      label.appendChild(content);
      el.curriculumCards.appendChild(label);
    });
  }

  function setBusy(busy, message) {
    state.busy = Boolean(busy);
    [
      el.sendQuestion, el.refreshContext, el.healthRefresh, el.chooseReference,
      el.saveSettings, el.testConnection
    ].forEach((button) => {
      button.disabled = state.busy;
    });
    setStatus(message || (busy ? "处理中…" : "就绪"));
  }

  function setStatus(message) {
    el.statusText.textContent = message || "就绪";
  }

  function showToast(message) {
    el.toast.textContent = message;
    el.toast.classList.remove("hidden");
    clearTimeout(state.toastTimer);
    state.toastTimer = setTimeout(() => el.toast.classList.add("hidden"), 3200);
  }

  function receive(raw) {
    let message;
    try {
      message = typeof raw === "string" ? JSON.parse(raw) : raw;
    } catch (error) {
      showToast(`无法解析插件消息：${error.message}`);
      return;
    }
    const payload = message.payload || {};
    switch (message.event) {
      case "initial_state":
        el.versionText.textContent = `v${payload.version || ""}`;
        applySettings(payload.settings || {});
        state.curriculum = payload.curriculum;
        renderKnowledge(payload.knowledge);
        renderCurriculum();
        renderReference(payload.reference);
        if (payload.context) {
          renderContext(payload.context);
        }
        setStatus("AI 教练已就绪。");
        break;
      case "settings_saved":
        applySettings(payload.settings || {});
        showToast("设置已保存；Key 仅保留在当前会话。");
        setStatus("设置已保存。");
        break;
      case "key_cleared":
        state.settings.api_key_present = false;
        applySettings(state.settings);
        showToast(payload.message || "Key 已清除。");
        break;
      case "connection_tested":
        showToast(payload.message || "连接成功。");
        appendMessage("assistant", "连接测试", payload.message || "连接成功。");
        break;
      case "context":
        renderContext(payload);
        openTab("health");
        break;
      case "reference":
        renderReference(payload);
        showToast(payload.attached ? "参考文件已添加。" : "参考文件已移除。");
        break;
      case "curriculum":
        state.curriculum = payload;
        renderCurriculum();
        break;
      case "answer":
        appendMessage("assistant", "AI 教练", payload.answer || "", payload.sources || []);
        renderLearningProfile(payload.learning_profile);
        setStatus(payload.used_screenshot ? "回答完成，已结合界面截图。" : "回答完成，已读取模型状态。");
        break;
      case "history_reset":
        el.conversation.innerHTML = "";
        appendMessage("assistant", "AI 教练", payload.message || "对话历史已清除。");
        break;
      case "busy":
        setBusy(payload.busy, payload.message);
        break;
      case "status":
        setStatus(payload.message);
        break;
      case "error":
        appendMessage("error", "错误", payload.message || "发生未知错误。");
        showToast(payload.message || "发生错误。");
        break;
      default:
        break;
    }
  }

  function initialize() {
    bindElements();
    bindEvents();
    window.SketchupTutor = { receive };
    callSketchup("ready");
  }

  document.addEventListener("DOMContentLoaded", initialize);
})();
