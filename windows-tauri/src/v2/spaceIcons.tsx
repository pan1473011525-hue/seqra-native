import { BookOpen, Briefcase, Calendar, ClipboardList, Code, Compass, Database, FileText, Flag, Folder, Heart, Image, Lightbulb, Map, PenTool, Rocket, Star, Target, Users, Zap } from "lucide-react";
import type { LucideIcon } from "lucide-react";

/** Space icons — the Windows equivalent of the macOS 20-symbol picker. */
export const spaceIcons: { id: string; label: string; icon: LucideIcon }[] = [
  { id: "folder", label: "文件夹", icon: Folder },
  { id: "briefcase", label: "公文包", icon: Briefcase },
  { id: "book", label: "书本", icon: BookOpen },
  { id: "calendar", label: "日历", icon: Calendar },
  { id: "checklist", label: "清单", icon: ClipboardList },
  { id: "code", label: "代码", icon: Code },
  { id: "compass", label: "指南针", icon: Compass },
  { id: "database", label: "数据库", icon: Database },
  { id: "file", label: "文档", icon: FileText },
  { id: "flag", label: "旗帜", icon: Flag },
  { id: "heart", label: "爱心", icon: Heart },
  { id: "image", label: "图片", icon: Image },
  { id: "bulb", label: "灵感", icon: Lightbulb },
  { id: "map", label: "地图", icon: Map },
  { id: "pen", label: "画笔", icon: PenTool },
  { id: "rocket", label: "火箭", icon: Rocket },
  { id: "star", label: "星标", icon: Star },
  { id: "target", label: "目标", icon: Target },
  { id: "users", label: "团队", icon: Users },
  { id: "zap", label: "闪电", icon: Zap },
];

export function SpaceIcon({ id, size = 13 }: { id?: string | null; size?: number }) {
  const entry = spaceIcons.find(item => item.id === id);
  const Icon = entry?.icon ?? Folder;
  return <Icon size={size} />;
}
