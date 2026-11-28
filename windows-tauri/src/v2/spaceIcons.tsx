import { BookOpen, Braces, Briefcase, Building2, Calendar, Camera, ChartBar, ClipboardList, Code, Compass, Database, FileText, Flag, Folder, Hammer, Heart, House, Image, Lightbulb, Map, Megaphone, Palette, PencilLine, PenTool, PersonStanding, Rocket, Star, Target, Users, Video, Wrench, Zap } from "lucide-react";
import type { LucideIcon } from "lucide-react";

/** Persist the same identifiers and order as Mac's SpaceCreateSheet.presetIcons. */
export const spaceIcons: { id: string; label: string; icon: LucideIcon }[] = [
  { id: "folder", label: "文件夹", icon: Folder },
  { id: "briefcase", label: "公文包", icon: Briefcase },
  { id: "building.2", label: "建筑", icon: Building2 },
  { id: "person.2", label: "团队", icon: Users },
  { id: "megaphone", label: "宣传", icon: Megaphone },
  { id: "camera", label: "相机", icon: Camera },
  { id: "video", label: "视频", icon: Video },
  { id: "photo", label: "图片", icon: Image },
  { id: "pencil.and.scribble", label: "写作", icon: PencilLine },
  { id: "paintpalette", label: "调色板", icon: Palette },
  { id: "hammer", label: "制作", icon: Hammer },
  { id: "curlybraces", label: "代码", icon: Braces },
  { id: "wrench.and.screwdriver", label: "工具", icon: Wrench },
  { id: "target", label: "目标", icon: Target },
  { id: "calendar", label: "日历", icon: Calendar },
  { id: "chart.bar", label: "图表", icon: ChartBar },
  { id: "house", label: "家庭", icon: House },
  { id: "heart", label: "爱心", icon: Heart },
  { id: "book", label: "书本", icon: BookOpen },
  { id: "figure.run", label: "个人", icon: PersonStanding },
];

// Existing Windows spaces keep their appearance when opened after the picker update.
const legacyIcons: Record<string, LucideIcon> = {
  checklist: ClipboardList, code: Code, compass: Compass, database: Database,
  file: FileText, flag: Flag, image: Image, bulb: Lightbulb, map: Map,
  pen: PenTool, rocket: Rocket, star: Star, users: Users, zap: Zap,
};

export function SpaceIcon({ id, size = 13 }: { id?: string | null; size?: number }) {
  const Icon = spaceIcons.find(item => item.id === id)?.icon ?? (id ? legacyIcons[id] : undefined) ?? Folder;
  return <Icon size={size} aria-hidden="true" />;
}
