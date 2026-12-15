import { apiLevel } from '../common/Compat';
import { iconImageOf, iconSymbolOf } from './Theme';

/**
 * 文件类型图标。
 *
 * SymbolGlyph 组件和 sys.symbol.* 资源从 API 11 才有。工程的兼容版本降到 OpenHarmony 4.0（API 10）后，
 * 低版本设备改用打包进应用的 PNG 图标（tools\make-icons.ps1 生成），高版本仍用系统符号，两边外观一致。
 * 分支在首次渲染时选定，之后只更新图标内容，不会重新选分支。
 */
@Component
export struct FileIcon {
  /** 图标键：分类名（图片、文档、音频、视频、压缩包、其他）、folder、search、refresh。 */
  @Prop iconKey: string = '其他';
  @Prop iconSize: number = 18;
  @Prop tint: ResourceColor = '#B7E9D1';

  // API 版本在一次运行中不会变，用普通成员即可。
  private useSymbol: boolean = apiLevel() >= 11;

  build() {
    if (this.useSymbol) {
      SymbolGlyph(iconSymbolOf(this.iconKey))
        .fontSize(this.iconSize)
        .fontColor([this.tint])
    } else {
      Image(iconImageOf(this.iconKey))
        .width(this.iconSize)
        .height(this.iconSize)
        .fillColor(this.tint)
    }
  }
}
