/** 全局配色。集中在一处，改主题时不用到各个面板里翻。 */
export const BACKGROUND = '#111820';
export const SURFACE = '#19242D';
export const CONTROL = '#263642';
export const BORDER = '#324654';
export const FOREGROUND = '#F0F5F7';
export const SECONDARY = '#ACBCC8';
export const ACCENT = '#B7E9D1';
export const WARNING = '#F3DAA7';
export const DANGER = '#A13343';

/** 分类对应的图表颜色，存储分析里按类别上色。 */
export const CATEGORY_COLORS: Record<string, string> = {
  '图片': '#7FD1C1',
  '视频': '#8FB4F5',
  '音频': '#C9A7F0',
  '文档': '#F3DAA7',
  '压缩包': '#F0A48B',
  '其他': '#9BAAB5'
};

export function formatSize(size: number): string {
  if (size >= 1024 * 1024 * 1024) {
    return (size / (1024 * 1024 * 1024)).toFixed(1) + ' GB';
  }
  if (size >= 1024 * 1024) {
    return (size / (1024 * 1024)).toFixed(1) + ' MB';
  }
  if (size >= 1024) {
    return (size / 1024).toFixed(1) + ' KB';
  }
  return size.toString() + ' B';
}

export function formatTime(timestamp: number): string {
  if (timestamp <= 0) {
    return '未知时间';
  }
  const date = new Date(timestamp);
  const month = (date.getMonth() + 1).toString().padStart(2, '0');
  const day = date.getDate().toString().padStart(2, '0');
  const hour = date.getHours().toString().padStart(2, '0');
  const minute = date.getMinutes().toString().padStart(2, '0');
  return month + '-' + day + ' ' + hour + ':' + minute;
}

export function iconOf(category: string, isDirectory: boolean): Resource {
  if (isDirectory) {
    return $r('sys.symbol.folder_fill');
  }
  switch (category) {
    case '图片': return $r('sys.symbol.picture_fill');
    case '文档': return $r('sys.symbol.doc_text_fill');
    case '音频': return $r('sys.symbol.music_fill');
    case '视频': return $r('sys.symbol.video_fill');
    case '压缩包': return $r('sys.symbol.archivebox_fill');
    default: return $r('sys.symbol.doc');
  }
}
