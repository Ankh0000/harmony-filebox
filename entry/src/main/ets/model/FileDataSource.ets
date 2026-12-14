import { LibraryEntry } from './FileLibrary';

/**
 * LazyForEach 数据源。列表条目按需创建，避免一次性把整个目录的组件树建出来。
 * 之前的实现用 ForEach 全量渲染，每个条目还要同步 lstat，大目录下会明显卡顿。
 */
export class FileDataSource implements IDataSource {
  private listeners: DataChangeListener[] = [];
  private items: LibraryEntry[] = [];

  totalCount(): number {
    return this.items.length;
  }

  getData(index: number): LibraryEntry {
    return this.items[index];
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (this.listeners.indexOf(listener) < 0) {
      this.listeners.push(listener);
    }
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const index = this.listeners.indexOf(listener);
    if (index >= 0) {
      this.listeners.splice(index, 1);
    }
  }

  reset(items: LibraryEntry[]): void {
    this.items = items;
    this.listeners.forEach((listener: DataChangeListener) => {
      listener.onDataReloaded();
    });
  }
}
