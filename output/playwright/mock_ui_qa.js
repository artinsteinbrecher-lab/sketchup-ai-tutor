async (page) => {
  await page.evaluate(() => {
    window.SketchupTutor.receive(JSON.stringify({
      event: "initial_state",
      payload: {
        version: "0.2.0",
        settings: {
          base_url: "https://relay.example/v1",
          model: "vision-model",
          extra_headers: "{}",
          timeout_seconds: 90,
          temperature: 0.2,
          include_screenshot: true,
          screenshot_scope: "window",
          guidance_mode: "guided",
          learning_stage: "beginner",
          project_type: "landscape",
          api_key_present: true
        },
        curriculum: null,
        knowledge: {
          available: true,
          official_document_count: 49,
          curated_guide_count: 8
        },
        reference: { attached: false }
      }
    }));

    window.SketchupTutor.receive(JSON.stringify({
      event: "answer",
      payload: {
        answer: "当前活动工具是推/拉工具。先确认边线形成了闭合且共面的平面，再把鼠标移到该平面上进行推拉。\n\n1. 按 Esc 退出未完成操作。\n2. 用选择工具点击目标区域，确认能选中一个面。\n3. 再使用推/拉工具并输入精确高度。",
        used_screenshot: true,
        sources: [
          {
            title: "推/拉工具",
            source_type: "official_local",
            article_url: "https://help.sketchup.com/en/article/3000086",
            match_reasons: ["当前活动工具", "关键词：推拉"]
          },
          {
            title: "精确输入与推断控制",
            source_type: "local_best_practice",
            article_url: null,
            match_reasons: ["实践主题：精确、尺寸"]
          }
        ],
        learning_profile: {
          stage_completion: "1/4",
          recommended_stage_name: "入门：认识界面",
          next_lesson: { title: "环绕、平移与缩放" },
          detected_learning_needs: ["先练习组与组件，解决顶层散乱几何"]
        }
      }
    }));
  });
}
