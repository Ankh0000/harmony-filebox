import { fileIo } from '@kit.CoreFileKit';
import { classify } from './FileLibrary';

/**
 * 存储分析：把文件库和已授权目录的真实占用情况算出来，供界面画图和给清理建议。
 * 统计完全基于 lstat 的实测结果，不做任何估算，这样清理建议里的数字可以直接对应到文件。
 */

export interface CategoryUsage {
  category: string;
  size: number;
  count: number;
}

export interface LargeFile {
  path: string;
  name: string;
  size: number;
  category: string;
  modified: number;
}

export interface ReclaimItem {
  path: string;
  name: string;
  size: number;
  reason: string;
  isDirectory: boolean;
}

/**
 * 递归删除一个文件或目录。
 *
 * fileIo.rmdir 只能删空目录，而残留分片目录里本来就装着复制到一半的文件，
 * 不递归就会清理失败，下次扫描还会把它原样列出来。
 * 用 lstat 判断类型：遇到符号链接只删链接本身，不会跟着它走到目录外面去。
 */
export async function removeTree(path: string): Promise<void> {
  const stat = await fileIo.lstat(path);
  if (!stat.isDirectory()) {
    await fileIo.unlink(path);
    return;
  }
  const names = await fileIo.listFile(path);
  for (const name of names) {
    await removeTree(path + '/' + name);
  }
  await fileIo.rmdir(path);
}

export interface StorageReport {
  totalSize: number;
  fileCount: number;
  directoryCount: number;
  categories: CategoryUsage[];
  largest: LargeFile[];
  reclaimable: ReclaimItem[];
  reclaimableSize: number;
  truncated: boolean;
  scannedAt: number;
}

/** 单次扫描的硬上限。超过后停止遍历并标记 truncated，避免在超大目录上卡死界面。 */
const MAX_ENTRIES = 20000;
const MAX_DEPTH = 16;
const LARGEST_LIMIT = 10;
const RECLAIM_LIMIT = 30;
/** 判定「临时文件」的扩展名。这些文件删掉不会丢用户数据。 */
const TEMPORARY_EXTENSIONS: string[] = ['tmp', 'part', 'bak', 'crdownload', 'download', 'swp'];
const CATEGORY_ORDER: string[] = ['图片', '视频', '音频', '文档', '压缩包', '其他'];

export class StorageAnalyzer {
  private readonly roots: string[];
  private readonly stagingPrefix: string;

  constructor(roots: string[], stagingPrefix: string) {
    this.roots = roots;
    this.stagingPrefix = stagingPrefix;
  }

  async scan(): Promise<StorageReport> {
    const usage = new Map<string, CategoryUsage>();
    for (const category of CATEGORY_ORDER) {
      usage.set(category, { category: category, size: 0, count: 0 });
    }

    const largest: LargeFile[] = [];
    const reclaimable: ReclaimItem[] = [];
    let totalSize = 0;
    let fileCount = 0;
    let directoryCount = 0;
    let visited = 0;
    let truncated = false;

    for (const root of this.roots) {
      if (truncated) {
        break;
      }
      if (!(await this.exists(root))) {
        continue;
      }

      const queue: string[] = [root];
      const depths: number[] = [0];
      while (queue.length > 0) {
        const directory = queue.shift() as string;
        const depth = depths.shift() as number;
        let names: string[] = [];
        try {
          names = await fileIo.listFile(directory);
        } catch (error) {
          continue;
        }

        // 根目录本身不算空目录，只有用户自己建的子目录才提示清理。
        if (depth > 0 && names.length === 0 && reclaimable.length < RECLAIM_LIMIT) {
          reclaimable.push({
            path: directory,
            name: directory.substring(directory.lastIndexOf('/') + 1),
            size: 0,
            reason: '空文件夹',
            isDirectory: true
          });
        }

        for (const name of names) {
          if (visited >= MAX_ENTRIES) {
            truncated = true;
            break;
          }
          const path = directory + '/' + name;
          let stat: fileIo.Stat;
          try {
            stat = await fileIo.lstat(path);
          } catch (error) {
            continue;
          }
          if (stat.isSymbolicLink()) {
            continue;
          }
          visited++;

          const isStaging = name.startsWith(this.stagingPrefix);
          if (stat.isDirectory()) {
            directoryCount++;
            if (isStaging && reclaimable.length < RECLAIM_LIMIT) {
              reclaimable.push({
                path: path,
                name: name,
                size: await this.measure(path, 0),
                reason: '未完成的复制或移动留下的临时分片',
                isDirectory: true
              });
              continue;
            }
            if (depth < MAX_DEPTH) {
              queue.push(path);
              depths.push(depth + 1);
            }
            continue;
          }
          if (!stat.isFile()) {
            continue;
          }

          fileCount++;
          totalSize += stat.size;
          const category = classify(name);
          const bucket = usage.get(category);
          if (bucket) {
            bucket.size += stat.size;
            bucket.count++;
          }

          this.offerLargest(largest, {
            path: path,
            name: name,
            size: stat.size,
            category: category,
            modified: stat.mtime
          });

          // 残留分片既可能是目录也可能是单个文件：复制/移动中断时会留下带 STAGING_PREFIX 的半截文件，
          // 只判目录会漏掉它，清理对话框里说的「残留分片」也就成了空话。
          if (reclaimable.length < RECLAIM_LIMIT && (isStaging || this.isTemporary(name))) {
            reclaimable.push({
              path: path,
              name: name,
              size: stat.size,
              reason: isStaging ? '未完成的复制或移动留下的临时分片' : '临时文件',
              isDirectory: false
            });
          }
        }
        if (truncated) {
          break;
        }
      }
    }

    const categories: CategoryUsage[] = [];
    for (const category of CATEGORY_ORDER) {
      const bucket = usage.get(category);
      if (bucket && bucket.count > 0) {
        categories.push(bucket);
      }
    }
    categories.sort((left: CategoryUsage, right: CategoryUsage): number => right.size - left.size);

    let reclaimableSize = 0;
    for (const item of reclaimable) {
      reclaimableSize += item.size;
    }

    return {
      totalSize: totalSize,
      fileCount: fileCount,
      directoryCount: directoryCount,
      categories: categories,
      largest: largest,
      reclaimable: reclaimable,
      reclaimableSize: reclaimableSize,
      truncated: truncated,
      scannedAt: Date.now()
    };
  }

  /** 递归求目录体积，带条目上限，防止在异常目录上无限递归。 */
  private async measure(path: string, depth: number): Promise<number> {
    if (depth > MAX_DEPTH) {
      return 0;
    }
    let total = 0;
    let names: string[] = [];
    try {
      names = await fileIo.listFile(path);
    } catch (error) {
      return 0;
    }
    for (const name of names) {
      const child = path + '/' + name;
      try {
        const stat = await fileIo.lstat(child);
        if (stat.isSymbolicLink()) {
          continue;
        }
        if (stat.isDirectory()) {
          total += await this.measure(child, depth + 1);
        } else if (stat.isFile()) {
          total += stat.size;
        }
      } catch (error) {
        continue;
      }
    }
    return total;
  }

  /** 维护一个定长的最大文件表，避免把全部文件都留在内存里排序。 */
  private offerLargest(list: LargeFile[], candidate: LargeFile): void {
    if (list.length < LARGEST_LIMIT) {
      list.push(candidate);
      list.sort((left: LargeFile, right: LargeFile): number => right.size - left.size);
      return;
    }
    if (candidate.size <= list[list.length - 1].size) {
      return;
    }
    list[list.length - 1] = candidate;
    list.sort((left: LargeFile, right: LargeFile): number => right.size - left.size);
  }

  private isTemporary(name: string): boolean {
    const dot = name.lastIndexOf('.');
    if (dot < 1) {
      return false;
    }
    return TEMPORARY_EXTENSIONS.includes(name.substring(dot + 1).toLowerCase());
  }

  private async exists(path: string): Promise<boolean> {
    try {
      return await fileIo.access(path);
    } catch (error) {
      return false;
    }
  }
}
