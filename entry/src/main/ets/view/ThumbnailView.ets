import { image } from '@kit.ImageKit';
import { ThumbnailCache } from '../model/ThumbnailCache';
import { ACCENT, CONTROL, WARNING } from './Theme';
import { FileIcon } from './FileIcon';

/**
 * 列表左侧的图标位。图片文件显示真实缩略图，其余显示分类符号。
 * 缩略图按需解码，解码失败或非图片时自动回退到符号，不会留空白。
 */
@Component
export struct ThumbnailView {
  @Prop @Watch('reload') path: string = '';
  @Prop @Watch('reload') category: string = '';
  @Prop @Watch('reload') isDirectory: boolean = false;
  @Prop @Watch('reload') version: number = 0;
  @State private pixelMap: image.PixelMap | undefined = undefined;
  cache: ThumbnailCache | undefined = undefined;
  private readonly boxSize: number = 48;
  private readonly decodeSize: number = 96;

  aboutToAppear(): void {
    this.reload();
  }

  reload(): void {
    this.pixelMap = undefined;
    const cache = this.cache;
    if (this.isDirectory || this.category !== '图片' || !cache) {
      return;
    }
    const path = this.path;
    cache.load(path, this.decodeSize).then((result: image.PixelMap | undefined) => {
      // 列表项可能已经滚走或换了文件，路径对不上就丢弃这次结果。
      if (this.path === path) {
        this.pixelMap = result;
      }
    });
  }

  build() {
    Stack() {
      if (this.pixelMap) {
        Image(this.pixelMap)
          .width(this.boxSize - 8)
          .height(this.boxSize - 8)
          .objectFit(ImageFit.Cover)
          .borderRadius(5)
      } else {
        FileIcon({
          iconKey: this.isDirectory ? 'folder' : this.category,
          iconSize: 19,
          tint: this.isDirectory ? WARNING : ACCENT
        })
      }
    }
    .width(this.boxSize)
    .height(this.boxSize - 10)
    .alignContent(Alignment.Center)
    .backgroundColor(CONTROL)
    .borderRadius(7)
    .clip(true)
  }
}
