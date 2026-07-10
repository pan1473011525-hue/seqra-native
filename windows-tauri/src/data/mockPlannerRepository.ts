import type { PlannerData, PlannerRepository } from "../types";

const plannerData: PlannerData = {
  modules: ["内容生产", "客户交付", "运营管理", "效率工具", "其他"],
  tasks: [
    {
      id: "a4c3e2d2-5a8a-41f1-a40a-001",
      title: "门店展厅竖版视频制作",
      module: "内容生产",
      owner: "我",
      start: "2026-06-22",
      end: "2026-06-22",
      order: 10,
      priority: "高",
      status: "推进中",
      noteColor: "wheat",
      note: "将小马可两个横屏视频合并剪辑，优先处理开场节奏。",
    },
    {
      id: "a4c3e2d2-5a8a-41f1-a40a-002",
      title: "剪辑制作小马可魔性短视频",
      module: "内容生产",
      owner: "我",
      start: "2026-06-22",
      end: "2026-06-26",
      order: 20,
      priority: "中",
      status: "推进中",
      noteColor: "wheat",
      note: "第一期疯狂打字已经录制好了，今天对齐节奏点。",
    },
    {
      id: "a4c3e2d2-5a8a-41f1-a40a-003",
      title: "剪辑研发系列视频切片一",
      module: "内容生产",
      owner: "我",
      start: "2026-06-22",
      end: "2026-06-26",
      order: 30,
      priority: "中",
      status: "规划中",
      noteColor: "sage",
      note: "",
    },
    {
      id: "a4c3e2d2-5a8a-41f1-a40a-004",
      title: "官号认证信息更新",
      module: "运营管理",
      owner: "我",
      start: "2026-06-22",
      end: "2026-06-24",
      order: 40,
      priority: "中",
      status: "推进中",
      noteColor: "paper",
      note: "下午找白桦操作，已提交修改信息。",
    },
    {
      id: "a4c3e2d2-5a8a-41f1-a40a-005",
      title: "剪辑水花青年班录课视频",
      module: "内容生产",
      owner: "我",
      start: "2026-06-22",
      end: "2026-06-26",
      order: 50,
      priority: "低",
      status: "待开始",
      noteColor: "peach",
      note: "部分课程录音缺失，需要找任杰补齐素材。",
    },
    {
      id: "a4c3e2d2-5a8a-41f1-a40a-006",
      title: "优化尹婷的微光系列脚本",
      module: "内容生产",
      owner: "我",
      start: "2026-06-22",
      end: "2026-06-26",
      order: 60,
      priority: "低",
      status: "规划中",
      noteColor: "sky",
      note: "",
    },
    {
      id: "a4c3e2d2-5a8a-41f1-a40a-007",
      title: "整理个人数据导出流程",
      module: "效率工具",
      owner: "我",
      start: "2026-06-25",
      end: "2026-06-28",
      order: 70,
      priority: "中",
      status: "待开始",
      noteColor: "lavender",
      note: "后续接入 SQLite 后优先保留 JSON 导入导出兼容。",
    },
  ],
};

export const mockPlannerRepository: PlannerRepository = {
  async loadPlannerData() {
    return plannerData;
  },
  async savePlannerData() {
    // Mock seed repository is read-only; the local repository owns persistence.
  },
  async loadDailyPlacements() {
    return [];
  },
  async addDailyPlacement(date, taskId) {
    const timestamp = new Date().toISOString();
    return {
      id: `${date}:${taskId}`,
      taskId,
      date,
      sortOrder: 10,
      createdAt: timestamp,
      updatedAt: timestamp,
      deletedAt: null,
    };
  },
  async removeDailyPlacement() {
    // Mock seed repository is read-only.
  },
  async reorderDailyPlacements() {
    // Mock seed repository is read-only.
  },
  async replaceDailyPlacementsFromSync() {
    // Mock seed repository is read-only.
  },
  async upsertDailyPlacements() {
    // Mock seed repository is read-only.
  },
  async loadTaskCanvasItems() {
    return [];
  },
  async addTaskCanvasTextItem(taskId, textContent, x, y) {
    const timestamp = new Date().toISOString();
    return {
      id: `canvas:text:${taskId}`,
      taskId,
      itemType: "text",
      textContent,
      imagePath: null,
      x,
      y,
      width: 260,
      height: 120,
      zIndex: 10,
      rotation: 0,
      textFontSize: 17,
      textColor: "#1F1F1F",
      textBold: false,
      textItalic: false,
      textAlignment: "left",
      groupId: null,
      createdAt: timestamp,
      updatedAt: timestamp,
      deletedAt: null,
    };
  },
  async addTaskCanvasImageItem(taskId, imagePath, x, y) {
    const timestamp = new Date().toISOString();
    return {
      id: `canvas:image:${taskId}`,
      taskId,
      itemType: "image",
      textContent: null,
      imagePath,
      x,
      y,
      width: 280,
      height: 180,
      zIndex: 10,
      rotation: 0,
      textFontSize: 17,
      textColor: "#1F1F1F",
      textBold: false,
      textItalic: false,
      textAlignment: "left",
      groupId: null,
      createdAt: timestamp,
      updatedAt: timestamp,
      deletedAt: null,
    };
  },
  async updateTaskCanvasItem(item) {
    return item;
  },
  async deleteTaskCanvasItem() {
    // Mock seed repository is read-only.
  },
  async importCanvasImage(sourcePath) {
    return sourcePath;
  },
};
