import { promptAction } from '@kit.ArkUI';
import { apiLevel } from '../common/Compat';
import {
  CategoryUsage,
  LargeFile,
  ReclaimItem,
  StorageAnalyzer,
  StorageReport,
  removeTree
} from '../model/StorageAnalyzer';
import {
  ACCENT,
  BACKGROUND,
  BORDER,
  CATEGORY_COLORS,
  CONTROL,
  DANGER,
  FOREGROUND,
  SECONDARY,
  SURFACE,
  WARNING,
  formatSize
} from './Theme';

/**
 * 存储分析面板。所有数字都来自一次真实扫描：分类占比来自逐文件 lstat 累加，
 * 大文件表用定长插入排序维护，可清理项是扫描时顺带发现的空目录、临时文件和残留分片。
 */
@Component
export struct StoragePanel {
  @Prop @Watch('rescan') roots: string[] = [];
  @Prop @Watch('rescan') revision: number = 0;
  @Prop stagingPrefix: string = '';
  @State private report: StorageReport | undefined = undefined;
  @State private scanning: boolean = false;
  @State private progress: number = 0;
  @State private status: string = '';
  onCleaned: () => void = () => {
  };

  aboutToAppear(): void {
    this.rescan();
  }

  rescan(): void {
    if (this.scanning) {
      return;
    }
    this.scanning = true;
    this.status = '';
    const analyzer = new StorageAnalyzer(this.roots, this.stagingPrefix);
    analyzer.scan().then((report: StorageReport) => {
      this.report = report;
      this.scanning = false;
      // 先把条形宽度归零再动画到目标值，否则列表刷新时看不到生长过程。
      this.progress = 0;
      const grow = (): void => {
        this.progress = 1;
      };
      // getUIContext() 从 API 11 才有，低版本用全局 animateTo（API 7 起）。
      if (apiLevel() >= 11) {
        this.getUIContext().animateTo({ duration: 520, curve: Curve.EaseOut }, grow);
      } else {
        animateTo({ duration: 520, curve: Curve.EaseOut }, grow);
      }
    }).catch(() => {
      this.scanning = false;
      this.status = '扫描失败，请确认目录仍然可访问。';
    });
  }

  private ratio(size: number): number {
    const total = this.report?.totalSize ?? 0;
    return total > 0 ? size / total : 0;
  }

  private async confirmClean(): Promise<void> {
    const report = this.report;
    if (!report || report.reclaimable.length === 0 || this.scanning) {
      return;
    }
    const options: promptAction.ShowDialogOptions = {
      title: '清理可回收项',
      message: '将删除 ' + report.reclaimable.length.toString() + ' 项，预计释放 ' +
        formatSize(report.reclaimableSize) + '。这些是空文件夹、临时文件和残留分片。',
      buttons: [
        { text: '取消', color: '#49616F' },
        { text: '清理', color: DANGER }
      ]
    };
    // getUIContext() 从 API 11 才有，低版本用全局 promptAction（API 9 起）。
    const result = await (apiLevel() >= 11 ?
      this.getUIContext().getPromptAction().showDialog(options) :
      promptAction.showDialog(options));
    if (result.index !== 1) {
      return;
    }

    this.scanning = true;
    let removed = 0;
    let failed = 0;
    for (const item of report.reclaimable) {
      try {
        await removeTree(item.path);
        removed++;
      } catch (error) {
        failed++;
      }
    }
    this.scanning = false;
    this.status = '已清理 ' + removed.toString() + ' 项' +
      (failed > 0 ? '，' + failed.toString() + ' 项无法删除' : '');
    this.onCleaned();
    this.rescan();
  }

  // 注意：@Builder 按值传参时，参数只是调用那一刻的快照，状态变量变了也不会刷新 Builder 内部的 UI。
  // 重新扫描和清理之后 report 会换成新对象，而调用点所在的 if 分支并不会重建，
  // 所以这几个 Builder 一律不收参数，直接读 this.report。
  @Builder
  private summary() {
    Column({ space: 6 }) {
      Text('已用空间').fontSize(12).fontColor(SECONDARY)
      Text(formatSize(this.report?.totalSize ?? 0)).fontSize(30).fontWeight(FontWeight.Bold).fontColor(FOREGROUND)
      Text((this.report?.fileCount ?? 0).toString() + ' 个文件 · ' +
        (this.report?.directoryCount ?? 0).toString() + ' 个文件夹')
        .fontSize(13).fontColor(SECONDARY)
      if (this.report?.truncated) {
        Text('目录较大，仅统计了前 20000 项。').fontSize(12).fontColor(WARNING)
      }
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .padding(14)
    .backgroundColor(SURFACE)
    .borderRadius(10)
  }

  @Builder
  private distribution() {
    Column({ space: 10 }) {
      Text('分类占比').fontSize(14).fontWeight(FontWeight.Medium).fontColor(FOREGROUND)
      Row() {
        ForEach(this.report?.categories ?? [], (item: CategoryUsage) => {
          Row()
            .height(14)
            .width((this.ratio(item.size) * 100 * this.progress).toFixed(2) + '%')
            .backgroundColor(CATEGORY_COLORS[item.category] ?? SECONDARY)
        }, (item: CategoryUsage) => item.category + '-' + item.size.toString() + '-' + item.count.toString())
      }
      .width('100%')
      .height(14)
      .borderRadius(7)
      .backgroundColor(CONTROL)
      .clip(true)

      ForEach(this.report?.categories ?? [], (item: CategoryUsage) => {
        Row({ space: 8 }) {
          Row().width(10).height(10).borderRadius(5)
            .backgroundColor(CATEGORY_COLORS[item.category] ?? SECONDARY)
          Text(item.category).fontSize(13).fontColor(FOREGROUND).width(56)
          Text(item.count.toString() + ' 项').fontSize(12).fontColor(SECONDARY).layoutWeight(1)
          Text(formatSize(item.size)).fontSize(13).fontColor(FOREGROUND)
          Text((this.ratio(item.size) * 100).toFixed(1) + '%')
            .fontSize(12).fontColor(SECONDARY).width(48).textAlign(TextAlign.End)
        }.width('100%')
      }, (item: CategoryUsage) => item.category + '-' + item.size.toString() + '-' + item.count.toString())
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .padding(14)
    .backgroundColor(SURFACE)
    .borderRadius(10)
  }

  @Builder
  private largestFiles() {
    Column({ space: 9 }) {
      Text('占用最大的文件').fontSize(14).fontWeight(FontWeight.Medium).fontColor(FOREGROUND)
      ForEach(this.report?.largest ?? [], (item: LargeFile) => {
        Column({ space: 5 }) {
          Row({ space: 8 }) {
            Text(item.name).fontSize(13).fontColor(FOREGROUND).layoutWeight(1).maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(formatSize(item.size)).fontSize(13).fontColor(FOREGROUND)
          }.width('100%')

          Row() {
            Row()
              .height(5)
              .width((this.ratio(item.size) * 100 * this.progress).toFixed(2) + '%')
              .backgroundColor(CATEGORY_COLORS[item.category] ?? SECONDARY)
              .borderRadius(3)
          }
          .width('100%')
          .height(5)
          .backgroundColor(CONTROL)
          .borderRadius(3)
        }.width('100%')
      }, (item: LargeFile) => item.path + '-' + item.size.toString())
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .padding(14)
    .backgroundColor(SURFACE)
    .borderRadius(10)
  }

  @Builder
  private reclaim() {
    Column({ space: 9 }) {
      Row({ space: 8 }) {
        Column({ space: 3 }) {
          Text('可回收空间').fontSize(14).fontWeight(FontWeight.Medium).fontColor(FOREGROUND)
          Text((this.report?.reclaimable.length ?? 0).toString() + ' 项 · 约 ' +
            formatSize(this.report?.reclaimableSize ?? 0))
            .fontSize(12).fontColor(SECONDARY)
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)

        Button('一键清理')
          .fontSize(13)
          .fontColor(BACKGROUND)
          .backgroundColor(ACCENT)
          .height(36)
          .enabled(!this.scanning && (this.report?.reclaimable.length ?? 0) > 0)
          .onClick(() => {
            this.confirmClean();
          })
      }.width('100%')

      if ((this.report?.reclaimable.length ?? 0) === 0) {
        Text('没有发现可以回收的内容。').fontSize(13).fontColor(SECONDARY)
      } else {
        ForEach(this.report?.reclaimable ?? [], (item: ReclaimItem) => {
          Row({ space: 8 }) {
            Column({ space: 3 }) {
              Text(item.name).fontSize(13).fontColor(FOREGROUND).maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(item.reason).fontSize(11).fontColor(SECONDARY)
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            Text(formatSize(item.size)).fontSize(12).fontColor(SECONDARY)
          }.width('100%')
        }, (item: ReclaimItem) => item.path)
      }
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .padding(14)
    .backgroundColor(SURFACE)
    .borderRadius(10)
  }

  build() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        Text('存储分析').fontSize(18).fontWeight(FontWeight.Medium).fontColor(FOREGROUND).layoutWeight(1)
        Button(this.scanning ? '扫描中' : '重新扫描')
          .fontSize(13).fontColor(FOREGROUND).backgroundColor(CONTROL).height(36)
          .enabled(!this.scanning)
          .onClick(() => this.rescan())
      }.width('100%')

      if (this.status) {
        Text(this.status).fontSize(13).fontColor(ACCENT).width('100%')
      }

      if (this.report) {
        Scroll() {
          Column({ space: 12 }) {
            this.summary()
            if ((this.report?.totalSize ?? 0) > 0) {
              this.distribution()
              this.largestFiles()
            }
            this.reclaim()
          }.width('100%')
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Auto)
        .align(Alignment.Top)
      } else {
        Column({ space: 10 }) {
          LoadingProgress().width(34).height(34).color(ACCENT)
          Text('正在统计文件占用').fontSize(14).fontColor(SECONDARY)
        }
        .justifyContent(FlexAlign.Center)
        .width('100%')
        .layoutWeight(1)
      }
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .height('100%')
  }
}
