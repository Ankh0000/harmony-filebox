import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';

/**
 * 最近使用与场景化建议。
 * 建议不靠任何外部服务，只根据「用户实际打开过什么」和「现在几点」算出来：
 * 时段决定优先推荐哪类文件，打开次数决定哪一份最值得先看，长期没碰的常用文件单独提醒。
 */

export interface RecentItem {
  path: string;
  name: string;
  category: string;
  openedAt: number;
  count: number;
}

export interface Suggestion {
  title: string;
  detail: string;
  path: string;
  name: string;
  category: string;
}

export interface Scene {
  label: string;
  preferred: string[];
}

const STORE_NAME = 'filebox_recents';
const KEY = 'items';
const LIMIT = 24;
const IDLE_DAYS = 7;

export function sceneOf(hour: number): Scene {
  if (hour >= 5 && hour < 9) {
    return { label: '清晨', preferred: ['文档', '图片'] };
  }
  if (hour >= 9 && hour < 12) {
    return { label: '上午 · 工作时段', preferred: ['文档'] };
  }
  if (hour >= 12 && hour < 14) {
    return { label: '午间休息', preferred: ['音频', '视频', '图片'] };
  }
  if (hour >= 14 && hour < 18) {
    return { label: '下午 · 工作时段', preferred: ['文档', '压缩包'] };
  }
  if (hour >= 18 && hour < 23) {
    return { label: '晚间', preferred: ['视频', '图片', '音频'] };
  }
  return { label: '深夜', preferred: ['音频', '文档'] };
}

export class RecentStore {
  private store: preferences.Preferences | undefined = undefined;
  private items: RecentItem[] = [];

  initialize(context: common.Context): void {
    this.store = preferences.getPreferencesSync(context, { name: STORE_NAME });
    const raw = this.store.getSync(KEY, '[]') as string;
    try {
      const parsed = JSON.parse(raw) as RecentItem[];
      const valid: RecentItem[] = [];
      for (const item of parsed) {
        if (typeof item.path === 'string' && typeof item.name === 'string' && typeof item.openedAt === 'number') {
          valid.push({
            path: item.path,
            name: item.name,
            category: item.category || '其他',
            openedAt: item.openedAt,
            count: typeof item.count === 'number' ? item.count : 1
          });
        }
      }
      this.items = valid;
    } catch (error) {
      this.items = [];
    }
  }

  list(): RecentItem[] {
    return this.items.slice();
  }

  async record(path: string, name: string, category: string): Promise<void> {
    const now = Date.now();
    const index = this.items.findIndex((item: RecentItem) => item.path === path);
    if (index >= 0) {
      const previous = this.items[index];
      this.items.splice(index, 1);
      this.items.unshift({
        path: path,
        name: name,
        category: category,
        openedAt: now,
        count: previous.count + 1
      });
    } else {
      this.items.unshift({ path: path, name: name, category: category, openedAt: now, count: 1 });
    }
    if (this.items.length > LIMIT) {
      this.items.length = LIMIT;
    }
    await this.persist();
  }

  async forget(path: string): Promise<void> {
    const index = this.items.findIndex((item: RecentItem) => item.path === path);
    if (index < 0) {
      return;
    }
    this.items.splice(index, 1);
    await this.persist();
  }

  /** 按当前时段给出最多三条建议，同一份文件只出现一次。 */
  suggest(hour: number): Suggestion[] {
    const scene = sceneOf(hour);
    const suggestions: Suggestion[] = [];
    const used = new Set<string>();

    const preferred = this.items.find((item: RecentItem) => scene.preferred.includes(item.category));
    if (preferred) {
      used.add(preferred.path);
      suggestions.push({
        title: scene.label + '常看',
        detail: '这个时段你通常会打开' + preferred.category + '文件',
        path: preferred.path,
        name: preferred.name,
        category: preferred.category
      });
    }

    const frequent = this.items.slice().sort((left: RecentItem, right: RecentItem): number => right.count - left.count)
      .find((item: RecentItem) => !used.has(item.path) && item.count > 1);
    if (frequent) {
      used.add(frequent.path);
      suggestions.push({
        title: '打开最多',
        detail: '累计打开 ' + frequent.count.toString() + ' 次',
        path: frequent.path,
        name: frequent.name,
        category: frequent.category
      });
    }

    const idleBefore = Date.now() - IDLE_DAYS * 24 * 60 * 60 * 1000;
    const idle = this.items.find((item: RecentItem) =>
      !used.has(item.path) && item.openedAt < idleBefore && item.count > 1);
    if (idle) {
      used.add(idle.path);
      suggestions.push({
        title: '好久没碰',
        detail: '超过 ' + IDLE_DAYS.toString() + ' 天没有打开',
        path: idle.path,
        name: idle.name,
        category: idle.category
      });
    }

    if (suggestions.length === 0) {
      const latest = this.items[0];
      if (latest) {
        suggestions.push({
          title: '最近打开',
          detail: scene.label + '继续上次的内容',
          path: latest.path,
          name: latest.name,
          category: latest.category
        });
      }
    }
    return suggestions;
  }

  private async persist(): Promise<void> {
    if (!this.store) {
      return;
    }
    this.store.putSync(KEY, JSON.stringify(this.items));
    await this.store.flush();
  }
}
