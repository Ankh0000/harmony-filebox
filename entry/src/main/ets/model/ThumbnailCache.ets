import { image } from '@kit.ImageKit';
import { fileIo } from '@kit.CoreFileKit';

/**
 * 图片缩略图缓存。列表里只解码缩略尺寸而不是原图，缓存有上限，淘汰时主动释放 PixelMap，
 * 否则滚动几屏后解码出来的位图会把内存撑起来。
 */
export class ThumbnailCache {
  private static readonly CAPACITY = 96;
  private readonly cache: Map<string, image.PixelMap> = new Map();
  private readonly loading: Map<string, Promise<image.PixelMap | undefined>> = new Map();

  async load(path: string, size: number): Promise<image.PixelMap | undefined> {
    const key = path + '@' + size.toString();
    const hit = this.cache.get(key);
    if (hit) {
      return hit;
    }
    const pending = this.loading.get(key);
    if (pending) {
      return pending;
    }

    const task = this.decode(path, size, key);
    this.loading.set(key, task);
    try {
      return await task;
    } finally {
      this.loading.delete(key);
    }
  }

  clear(): void {
    this.cache.forEach((pixelMap: image.PixelMap) => {
      pixelMap.release();
    });
    this.cache.clear();
  }

  private async decode(path: string, size: number, key: string): Promise<image.PixelMap | undefined> {
    let file: fileIo.File | undefined = undefined;
    try {
      file = await fileIo.open(path, fileIo.OpenMode.READ_ONLY);
      const source = image.createImageSource(file.fd);
      try {
        const options: image.DecodingOptions = { desiredSize: { width: size, height: size } };
        const pixelMap = source.createPixelMapSync(options);
        this.store(key, pixelMap);
        return pixelMap;
      } finally {
        await source.release();
      }
    } catch (error) {
      // 损坏或不支持的图片直接回退到分类图标，不影响列表可用。
      return undefined;
    } finally {
      if (file) {
        await fileIo.close(file);
      }
    }
  }

  private store(key: string, pixelMap: image.PixelMap): void {
    if (this.cache.size >= ThumbnailCache.CAPACITY) {
      const oldest = this.cache.keys().next();
      if (!oldest.done) {
        const evicted = this.cache.get(oldest.value);
        this.cache.delete(oldest.value);
        if (evicted) {
          evicted.release();
        }
      }
    }
    this.cache.set(key, pixelMap);
  }
}
